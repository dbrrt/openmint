//! Path patterns: `.mintignore` files and `--files` arguments.
const std = @import("std");
const util = @import("util.zig");

/// `*` and `?` stay inside one path segment; `**` crosses them.
pub fn match(pattern: []const u8, path: []const u8) bool {
    if (pattern.len == 0) return path.len == 0;
    if (util.starts(pattern, "**")) {
        const rest = std.mem.trimStart(u8, pattern, "*");
        if (util.starts(rest, "/") and match(rest[1..], path)) return true;
        var i: usize = 0;
        while (i <= path.len) : (i += 1) if (match(rest, path[i..])) return true;
        return false;
    }
    if (pattern[0] == '*') {
        var i: usize = 0;
        while (true) : (i += 1) {
            if (match(pattern[1..], path[i..])) return true;
            if (i == path.len or path[i] == '/') return false;
        }
    }
    if (path.len == 0) return false;
    if (pattern[0] != path[0] and !(pattern[0] == '?' and path[0] != '/')) return false;
    return match(pattern[1..], path[1..]);
}

/// Whether a `--files` argument selects `path`: a pattern, the path itself, or
/// a folder above it.
pub fn selects(pattern: []const u8, path: []const u8) bool {
    var p = pattern;
    if (util.starts(p, "./")) p = p[2..];
    p = std.mem.trim(u8, p, "/");
    if (match(p, path)) return true;
    return util.starts(path, p) and path.len > p.len and path[p.len] == '/';
}

/// The rules of an ignore file, in gitignore syntax. The last match wins.
pub const Ignore = struct {
    text: []const u8 = "",

    /// Applied before the author's rules, which can take them back with `!`.
    const standard =
        \\.git/
        \\.github/
        \\.claude/
        \\.agents/
        \\.idea/
        \\.vscode/
        \\.cursor/
        \\.mintlify/
        \\node_modules/
        \\README.md
        \\LICENSE.md
        \\CHANGELOG.md
        \\CONTRIBUTING.md
    ;

    /// The rules of a docs folder: the standard ones and its `.mintignore`.
    pub fn load(io: std.Io, arena: std.mem.Allocator, root: []const u8) !Ignore {
        const path = try util.join(arena, &.{ root, ".mintignore" });
        const own = util.readAll(io, arena, path) catch return .{ .text = standard };
        return .{ .text = try std.mem.concat(arena, u8, &.{ standard, "\n", own }) };
    }

    pub fn ignores(self: Ignore, path: []const u8) bool {
        var ignored = false;
        var lines = std.mem.tokenizeAny(u8, self.text, "\r\n");
        while (lines.next()) |raw| {
            var line = std.mem.trim(u8, raw, " \t");
            if (line.len == 0 or line[0] == '#') continue;
            const negated = line[0] == '!';
            if (negated) line = line[1..];
            if (rule(line, path)) ignored = !negated;
        }
        return ignored;
    }

    fn rule(line: []const u8, path: []const u8) bool {
        const folder = util.ends(line, "/");
        const body = std.mem.trimEnd(u8, line, "/");
        // A slash anywhere but the end ties the pattern to the root.
        const anchored = std.mem.findScalar(u8, body, '/') != null;
        const pattern = std.mem.trimStart(u8, body, "/");
        // Matching any folder above the path ignores the path as well.
        var end: usize = 0;
        while (end < path.len) {
            end = std.mem.findScalarPos(u8, path, end + 1, '/') orelse path.len;
            if (folder and end == path.len) return false;
            const prefix = path[0..end];
            const target = if (anchored) prefix else std.fs.path.basename(prefix);
            if (match(pattern, target)) return true;
        }
        return false;
    }
};

test "patterns" {
    const t = std.testing;
    try t.expect(match("guides/*.mdx", "guides/a.mdx"));
    try t.expect(!match("guides/*.mdx", "guides/b/a.mdx"));
    try t.expect(match("**/*.mdx", "guides/b/a.mdx"));
    try t.expect(match("**/*.mdx", "a.mdx"));
    try t.expect(match("a?.md", "ab.md"));
    try t.expect(selects("guides", "guides/b/a.mdx"));
    try t.expect(selects("./index.mdx", "index.mdx"));
    try t.expect(!selects("guide", "guides/a.mdx"));
}

test "ignore files" {
    const t = std.testing;
    const ignore: Ignore = .{ .text = "# drafts\ndrafts/\n*.tmp.mdx\n/private.mdx\n!keep.tmp.mdx\n" };
    try t.expect(ignore.ignores("drafts/a.mdx"));
    try t.expect(ignore.ignores("guides/drafts/a.mdx"));
    try t.expect(ignore.ignores("x/a.tmp.mdx"));
    try t.expect(!ignore.ignores("x/keep.tmp.mdx"));
    try t.expect(ignore.ignores("private.mdx"));
    try t.expect(!ignore.ignores("x/private.mdx"));
    try t.expect(!ignore.ignores("drafts"));
}
