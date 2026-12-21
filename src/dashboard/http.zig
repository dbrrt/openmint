const std = @import("std");
const util = @import("../util.zig");

pub const Method = enum { get, post, other };

pub const Incoming = struct {
    method: Method,
    path: []const u8,
    query: []const u8,
    cookie: []const u8,
    origin: ?[]const u8,
    referer: ?[]const u8,
    host: []const u8,
    body: []const u8,
    client_ip: []const u8,
    hub_signature: []const u8 = "",
    gitlab_token: []const u8 = "",
    openmint_token: []const u8 = "",
};

pub const Header = struct {
    name: []const u8,
    value: []const u8,
};

pub const Outgoing = struct {
    status: std.http.Status,
    content_type: []const u8,
    body: []const u8,
    headers: []const Header,
};

pub fn cookieValue(cookie_header: []const u8, name: []const u8) ?[]const u8 {
    var it = std.mem.splitScalar(u8, cookie_header, ';');
    while (it.next()) |part| {
        const trimmed = std.mem.trim(u8, part, " \t");
        const eq = std.mem.indexOfScalar(u8, trimmed, '=') orelse continue;
        if (std.mem.eql(u8, trimmed[0..eq], name)) return trimmed[eq + 1 ..];
    }
    return null;
}

pub fn formValue(arena: std.mem.Allocator, body: []const u8, name: []const u8) !?[]const u8 {
    var it = std.mem.splitScalar(u8, body, '&');
    while (it.next()) |pair| {
        const eq = std.mem.indexOfScalar(u8, pair, '=') orelse continue;
        const key = try percentDecode(arena, pair[0..eq]);
        if (!std.mem.eql(u8, key, name)) continue;
        return try percentDecode(arena, pair[eq + 1 ..]);
    }
    return null;
}

pub fn queryValue(arena: std.mem.Allocator, query: []const u8, name: []const u8) !?[]const u8 {
    return formValue(arena, query, name);
}

pub fn percentDecode(arena: std.mem.Allocator, input: []const u8) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    while (i < input.len) {
        if (input[i] == '+') {
            try out.append(arena, ' ');
            i += 1;
        } else if (input[i] == '%' and i + 2 < input.len) {
            const hi = hexVal(input[i + 1]) orelse {
                try out.append(arena, input[i]);
                i += 1;
                continue;
            };
            const lo = hexVal(input[i + 2]) orelse {
                try out.append(arena, input[i]);
                i += 1;
                continue;
            };
            try out.append(arena, (hi << 4) | lo);
            i += 3;
        } else {
            try out.append(arena, input[i]);
            i += 1;
        }
    }
    return out.toOwnedSlice(arena);
}

fn hexVal(c: u8) ?u8 {
    return switch (c) {
        '0'...'9' => c - '0',
        'a'...'f' => c - 'a' + 10,
        'A'...'F' => c - 'A' + 10,
        else => null,
    };
}

pub fn originAllowed(origin: ?[]const u8, referer: ?[]const u8, host: []const u8) bool {
    if (origin) |value| return hostMatches(value, host);
    if (referer) |value| return hostMatches(value, host);
    return true;
}

fn hostMatches(url: []const u8, host: []const u8) bool {
    const trimmed = std.mem.trim(u8, url, " \t");
    const rest = if (std.mem.startsWith(u8, trimmed, "https://"))
        trimmed["https://".len..]
    else if (std.mem.startsWith(u8, trimmed, "http://"))
        trimmed["http://".len..]
    else
        return false;
    const end = std.mem.indexOfAny(u8, rest, "/?#") orelse rest.len;
    return std.ascii.eqlIgnoreCase(rest[0..end], host);
}

pub fn safeNext(path: []const u8) []const u8 {
    if (path.len == 0 or path[0] != '/') return "/publishes";
    if (path.len > 1 and path[1] == '/') return "/publishes";
    if (std.mem.indexOfScalar(u8, path, '\\') != null) return "/publishes";
    return path;
}

pub fn splitTarget(target: []const u8) struct { path: []const u8, query: []const u8 } {
    if (std.mem.indexOfScalar(u8, target, '?')) |q| {
        return .{ .path = target[0..q], .query = target[q + 1 ..] };
    }
    return .{ .path = target, .query = "" };
}

pub fn sessionCookie(arena: std.mem.Allocator, token: []const u8, secure: bool, clear: bool) ![]const u8 {
    if (clear) {
        return if (secure)
            "omsid=; HttpOnly; SameSite=Lax; Path=/; Max-Age=0; Secure"
        else
            "omsid=; HttpOnly; SameSite=Lax; Path=/; Max-Age=0";
    }
    return std.fmt.allocPrint(arena, "omsid={s}; HttpOnly; SameSite=Lax; Path=/; Max-Age=1209600{s}", .{
        token,
        if (secure) "; Secure" else "",
    });
}

pub fn csrfCookie(arena: std.mem.Allocator, token: []const u8, secure: bool) ![]const u8 {
    return std.fmt.allocPrint(arena, "omcsrf={s}; HttpOnly; SameSite=Lax; Path=/; Max-Age=3600{s}", .{
        token,
        if (secure) "; Secure" else "",
    });
}

pub fn sidebarCookie(arena: std.mem.Allocator, state: []const u8) ![]const u8 {
    return std.fmt.allocPrint(arena, "omsb={s}; SameSite=Lax; Path=/; Max-Age=31536000", .{state});
}

pub fn html(arena: std.mem.Allocator, status: std.http.Status, body: []const u8, extra: []const Header) !Outgoing {
    _ = arena;
    return .{
        .status = status,
        .content_type = "text/html; charset=utf-8",
        .body = body,
        .headers = extra,
    };
}

pub fn redirect(arena: std.mem.Allocator, location: []const u8, extra: []const Header) !Outgoing {
    const headers = try arena.alloc(Header, extra.len + 1);
    headers[0] = .{ .name = "location", .value = location };
    @memcpy(headers[1..], extra);
    return .{
        .status = .see_other,
        .content_type = "text/plain; charset=utf-8",
        .body = "",
        .headers = headers,
    };
}

pub fn appendEscaped(buf: *std.ArrayList(u8), arena: std.mem.Allocator, s: []const u8) !void {
    try util.appendEscaped(buf, arena, s);
}

test "cookie and form parsing" {
    const gpa = std.testing.allocator;
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqualStrings("abc", cookieValue("omsid=abc; omsb=collapsed", "omsid").?);
    try std.testing.expectEqualStrings("Ada Lovelace", (try formValue(a, "name=Ada+Lovelace&email=ada%40example.com", "name")).?);
    try std.testing.expectEqualStrings("ada@example.com", (try formValue(a, "name=Ada+Lovelace&email=ada%40example.com", "email")).?);
}

test "origin check and safe next path" {
    try std.testing.expect(originAllowed("http://127.0.0.1:4100", null, "127.0.0.1:4100"));
    try std.testing.expect(!originAllowed("http://evil.example", null, "127.0.0.1:4100"));
    try std.testing.expectEqualStrings("/settings/account", safeNext("/settings/account"));
    try std.testing.expectEqualStrings("/publishes", safeNext("https://evil.example"));
    try std.testing.expectEqualStrings("/publishes", safeNext("//evil.example"));
}
