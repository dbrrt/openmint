const std = @import("std");
const auth = @import("auth.zig");
const projects = @import("projects.zig");

pub fn secretMatches(secret: []const u8, body: []const u8, hub_signature: []const u8, gitlab_token: []const u8, openmint_token: []const u8) bool {
    if (secret.len < 32) return false;
    if (gitlab_token.len != 0) return auth.tokensEqual(secret, gitlab_token);
    if (openmint_token.len != 0) return auth.tokensEqual(secret, openmint_token);
    if (!std.mem.startsWith(u8, hub_signature, "sha256=")) return false;
    var mac: [32]u8 = undefined;
    std.crypto.auth.hmac.sha2.HmacSha256.create(&mac, body, secret);
    var hex: [64]u8 = undefined;
    const digits = "0123456789abcdef";
    for (mac, 0..) |b, i| {
        hex[i * 2] = digits[b >> 4];
        hex[i * 2 + 1] = digits[b & 0x0f];
    }
    return auth.tokensEqual(hex[0..], hub_signature["sha256=".len..]);
}

pub fn pushBranch(arena: std.mem.Allocator, body: []const u8) !?[]const u8 {
    const root = std.json.parseFromSliceLeaky(std.json.Value, arena, body, .{}) catch return null;
    const ref = switch (root) {
        .object => |o| o.get("ref") orelse return null,
        else => return null,
    };
    if (ref != .string) return null;
    const value = ref.string;
    if (std.mem.startsWith(u8, value, "refs/heads/")) return value["refs/heads/".len..];
    return value;
}

pub fn shouldDeploy(project: projects.Project, branch: []const u8) bool {
    return std.mem.eql(u8, project.branch, branch);
}

test "github signature and branch parsing" {
    const secret = "abcdefghijklmnopqrstuvwxyz123456";
    const body = "{\"ref\":\"refs/heads/main\"}";
    var mac: [32]u8 = undefined;
    std.crypto.auth.hmac.sha2.HmacSha256.create(&mac, body, secret);
    var hex: [64]u8 = undefined;
    const digits = "0123456789abcdef";
    for (mac, 0..) |b, i| {
        hex[i * 2] = digits[b >> 4];
        hex[i * 2 + 1] = digits[b & 0x0f];
    }
    var sig_buf: [71]u8 = undefined;
    const sig = try std.fmt.bufPrint(&sig_buf, "sha256={s}", .{hex});
    try std.testing.expect(secretMatches(secret, body, sig, "", ""));
    try std.testing.expect(!secretMatches(secret, body, "sha256=00", "", ""));
    try std.testing.expect(secretMatches(secret, body, "", secret, ""));
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    try std.testing.expectEqualStrings("main", (try pushBranch(arena.allocator(), body)).?);
}
