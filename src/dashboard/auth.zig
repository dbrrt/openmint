const std = @import("std");
const store_mod = @import("store.zig");

pub const password_min = 8;
pub const password_max = 256;
pub const email_max = 254;
pub const name_max = 100;
pub const email_fail_limit = 5;
pub const address_fail_limit = 20;
pub const limit_window_secs: i64 = 15 * 60;

pub const HashParams = std.crypto.pwhash.argon2.Params;

pub const production_params: HashParams = std.crypto.pwhash.argon2.Params.owasp_2id;
pub const test_params: HashParams = .{ .t = 1, .m = 8, .p = 1 };

pub fn hashPassword(io: std.Io, gpa: std.mem.Allocator, password: []const u8, params: HashParams) ![]u8 {
    var buf: [256]u8 = undefined;
    const hashed = try std.crypto.pwhash.argon2.strHash(password, .{
        .allocator = gpa,
        .params = params,
        .mode = .argon2id,
    }, &buf, io);
    return gpa.dupe(u8, hashed);
}

pub fn verifyPassword(io: std.Io, gpa: std.mem.Allocator, encoded: []const u8, password: []const u8) bool {
    std.crypto.pwhash.argon2.strVerify(encoded, password, .{ .allocator = gpa }, io) catch return false;
    return true;
}

pub fn hashToken(token: []const u8) [64]u8 {
    var digest: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(token, &digest, .{});
    var out: [64]u8 = undefined;
    const hex = "0123456789abcdef";
    for (digest, 0..) |b, i| {
        out[i * 2] = hex[b >> 4];
        out[i * 2 + 1] = hex[b & 0x0f];
    }
    return out;
}

pub fn csrfForSession(secret: []const u8, session_token: []const u8) [64]u8 {
    var mac: [32]u8 = undefined;
    std.crypto.auth.hmac.sha2.HmacSha256.create(&mac, session_token, secret);
    var out: [64]u8 = undefined;
    const hex = "0123456789abcdef";
    for (mac, 0..) |b, i| {
        out[i * 2] = hex[b >> 4];
        out[i * 2 + 1] = hex[b & 0x0f];
    }
    return out;
}

pub fn tokensEqual(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    var diff: u8 = 0;
    for (a, b) |x, y| diff |= x ^ y;
    return diff == 0;
}

pub fn validEmail(email: []const u8) bool {
    if (email.len == 0 or email.len > email_max) return false;
    const at = std.mem.indexOfScalar(u8, email, '@') orelse return false;
    if (at == 0 or at + 1 >= email.len) return false;
    if (std.mem.indexOfScalar(u8, email[at + 1 ..], '@') != null) return false;
    if (std.mem.indexOfScalar(u8, email, ' ') != null) return false;
    const domain = email[at + 1 ..];
    return std.mem.indexOfScalar(u8, domain, '.') != null;
}

pub fn validName(name: []const u8) bool {
    return name.len >= 1 and name.len <= name_max;
}

pub fn validPassword(password: []const u8) bool {
    return password.len >= password_min and password.len <= password_max;
}

const Bucket = struct {
    count: u32,
    window_start: i64,
    blocked_until: i64,
};

pub const RateLimiter = struct {
    gpa: std.mem.Allocator,
    emails: std.StringHashMap(Bucket),
    addresses: std.StringHashMap(Bucket),

    pub fn init(gpa: std.mem.Allocator) RateLimiter {
        return .{
            .gpa = gpa,
            .emails = std.StringHashMap(Bucket).init(gpa),
            .addresses = std.StringHashMap(Bucket).init(gpa),
        };
    }

    pub fn deinit(self: *RateLimiter) void {
        freeKeys(&self.emails, self.gpa);
        freeKeys(&self.addresses, self.gpa);
        self.emails.deinit();
        self.addresses.deinit();
    }

    pub fn blocked(self: *RateLimiter, email: []const u8, address: []const u8, now_secs: i64) bool {
        return isBlocked(&self.emails, email, now_secs) or isBlocked(&self.addresses, address, now_secs);
    }

    pub fn fail(self: *RateLimiter, email: []const u8, address: []const u8, now_secs: i64) !void {
        try bump(&self.emails, self.gpa, email, email_fail_limit, now_secs);
        try bump(&self.addresses, self.gpa, address, address_fail_limit, now_secs);
    }

    pub fn succeed(self: *RateLimiter, email: []const u8) void {
        if (self.emails.fetchRemove(email)) |entry| self.gpa.free(entry.key);
    }
};

fn isBlocked(map: *std.StringHashMap(Bucket), key: []const u8, now_secs: i64) bool {
    const bucket = map.get(key) orelse return false;
    return bucket.blocked_until > now_secs;
}

fn bump(map: *std.StringHashMap(Bucket), gpa: std.mem.Allocator, key: []const u8, limit: u32, now_secs: i64) !void {
    if (map.getPtr(key)) |bucket| {
        if (now_secs - bucket.window_start >= limit_window_secs) {
            bucket.* = .{ .count = 1, .window_start = now_secs, .blocked_until = 0 };
            return;
        }
        bucket.count += 1;
        if (bucket.count >= limit) bucket.blocked_until = now_secs + limit_window_secs;
        return;
    }
    const owned = try gpa.dupe(u8, key);
    try map.put(owned, .{ .count = 1, .window_start = now_secs, .blocked_until = 0 });
}

fn freeKeys(map: *std.StringHashMap(Bucket), gpa: std.mem.Allocator) void {
    var it = map.keyIterator();
    while (it.next()) |key| gpa.free(key.*);
}

test "password hash verifies and rejects the wrong password" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    const hashed = try hashPassword(io, gpa, "correct horse", test_params);
    defer gpa.free(hashed);
    try std.testing.expect(std.mem.startsWith(u8, hashed, "$argon2id$"));
    try std.testing.expect(verifyPassword(io, gpa, hashed, "correct horse"));
    try std.testing.expect(!verifyPassword(io, gpa, hashed, "wrong horse"));
}

test "session token hash is stable hex" {
    const a = hashToken("token-a");
    const b = hashToken("token-a");
    const c = hashToken("token-b");
    try std.testing.expectEqualSlices(u8, &a, &b);
    try std.testing.expect(!std.mem.eql(u8, &a, &c));
}

test "rate limiter blocks the sixth failure for one email" {
    const gpa = std.testing.allocator;
    var limiter = RateLimiter.init(gpa);
    defer limiter.deinit();
    var i: u32 = 0;
    while (i < email_fail_limit) : (i += 1) {
        try std.testing.expect(!limiter.blocked("ada@example.com", "127.0.0.1", 100));
        try limiter.fail("ada@example.com", "127.0.0.1", 100);
    }
    try std.testing.expect(limiter.blocked("ada@example.com", "10.0.0.2", 100));
}

test "email and password rules" {
    try std.testing.expect(validEmail("ada@example.com"));
    try std.testing.expect(!validEmail("not-an-email"));
    try std.testing.expect(validPassword("12345678"));
    try std.testing.expect(!validPassword("short"));
    _ = store_mod.format_version;
}
