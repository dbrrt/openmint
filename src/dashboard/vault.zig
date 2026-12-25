//! Encrypts the tokens and webhook secrets in `projects.json`. They have to be
//! readable again, so they cannot be hashed. The key is in a file of its own,
//! so a copy of `projects.json` alone gives nothing away.
const std = @import("std");
const store_mod = @import("store.zig");

const Cipher = std.crypto.aead.chacha_poly.XChaCha20Poly1305;
const base64 = std.base64.url_safe_no_pad;
const mark = "sealed:v1:";
const overhead = Cipher.nonce_length + Cipher.tag_length;

pub const key_name = "key";

pub const Vault = struct {
    /// Null until there is a first secret to keep.
    key: ?[Cipher.key_length]u8 = null,

    pub fn open(io: std.Io, dir: std.Io.Dir) !Vault {
        var buf: [Cipher.key_length + 1]u8 = undefined;
        const bytes = dir.readFile(io, key_name, &buf) catch |err| switch (err) {
            error.FileNotFound => return .{},
            else => return err,
        };
        if (bytes.len != Cipher.key_length) return error.SecretsUnreadable;
        return .{ .key = bytes[0..Cipher.key_length].* };
    }

    pub fn isSealed(text: []const u8) bool {
        return std.mem.startsWith(u8, text, mark);
    }

    /// An empty text stays empty.
    pub fn seal(self: *Vault, io: std.Io, dir: std.Io.Dir, arena: std.mem.Allocator, text: []const u8) ![]const u8 {
        if (text.len == 0) return "";
        if (self.key == null) {
            var fresh: [Cipher.key_length]u8 = undefined;
            store_mod.fillRandom(io, &fresh);
            try store_mod.atomicWrite(io, dir, key_name, &fresh);
            self.key = fresh;
        }
        const raw = try arena.alloc(u8, overhead + text.len);
        const nonce = raw[0..Cipher.nonce_length];
        store_mod.fillRandom(io, nonce);
        Cipher.encrypt(raw[overhead..], raw[Cipher.nonce_length..overhead], text, "", nonce.*, self.key.?);
        const out = try arena.alloc(u8, mark.len + base64.Encoder.calcSize(raw.len));
        @memcpy(out[0..mark.len], mark);
        _ = base64.Encoder.encode(out[mark.len..], raw);
        return out;
    }

    /// A text that was stored before secrets were sealed comes back as it is.
    pub fn unseal(self: *const Vault, arena: std.mem.Allocator, stored: []const u8) ![]const u8 {
        if (!isSealed(stored)) return stored;
        const key = self.key orelse return error.SecretsUnreadable;
        const coded = stored[mark.len..];
        const size = base64.Decoder.calcSizeForSlice(coded) catch return error.SecretsUnreadable;
        if (size < overhead) return error.SecretsUnreadable;
        const raw = try arena.alloc(u8, size);
        base64.Decoder.decode(raw, coded) catch return error.SecretsUnreadable;
        const text = try arena.alloc(u8, size - overhead);
        Cipher.decrypt(text, raw[overhead..], raw[Cipher.nonce_length..overhead].*, "", raw[0..Cipher.nonce_length].*, key) catch return error.SecretsUnreadable;
        return text;
    }
};

test "secrets come back only with their key" {
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    var vault = try Vault.open(io, tmp.dir);
    const sealed = try vault.seal(io, tmp.dir, arena, "ghp_example");
    try std.testing.expect(Vault.isSealed(sealed));
    try std.testing.expect(std.mem.find(u8, sealed, "ghp_example") == null);
    try std.testing.expect(!std.mem.eql(u8, sealed, try vault.seal(io, tmp.dir, arena, "ghp_example")));
    try std.testing.expectEqualStrings("", try vault.seal(io, tmp.dir, arena, ""));

    const again = try Vault.open(io, tmp.dir);
    try std.testing.expectEqualStrings("ghp_example", try again.unseal(arena, sealed));
    try std.testing.expectEqualStrings("plain", try again.unseal(arena, "plain"));
    if (@hasDecl(std.Io.File.Permissions, "toMode")) {
        const stat = try tmp.dir.statFile(io, key_name, .{});
        try std.testing.expectEqual(0, stat.permissions.toMode() & 0o077);
    }

    const other: Vault = .{ .key = @splat(7) };
    try std.testing.expectError(error.SecretsUnreadable, other.unseal(arena, sealed));
    try std.testing.expectError(error.SecretsUnreadable, (Vault{}).unseal(arena, sealed));
}
