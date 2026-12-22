//! `$ref` file splitting for docs.json.
//!
//! Any object may carry a `$ref` key naming a relative `.json` file inside the
//! project. The object is replaced by the file's content before validation.
//! Nested refs resolve against the referencing file. Sibling keys are merged
//! over an object target and ignored for any other target.
const std = @import("std");
const config = @import("config.zig");

const Allocator = std.mem.Allocator;
const max_depth = 16;

pub const Reader = struct {
    ctx: *anyopaque,
    read: *const fn (ctx: *anyopaque, arena: Allocator, path: []const u8) anyerror![]u8,
};

pub const Loaded = struct {
    value: ?std.json.Value,
    /// Files that contributed, project-relative, in the order first read.
    files: []const []const u8,
};

/// Reads `entry` (a project-relative path) through `reader`, resolves every
/// `$ref`, and returns the assembled value. Problems go to `diags`.
pub fn load(
    arena: Allocator,
    reader: Reader,
    entry: []const u8,
    diags: *std.ArrayList(config.Diagnostic),
) Allocator.Error!Loaded {
    var state = State{ .arena = arena, .reader = reader, .diags = diags };
    try state.files.append(arena, entry);
    const text = reader.read(reader.ctx, arena, entry) catch |err| {
        try state.fail("{s} could not be read: {s}", .{ entry, @errorName(err) });
        return .{ .value = null, .files = state.files.items };
    };
    const root = std.json.parseFromSliceLeaky(std.json.Value, arena, text, .{}) catch {
        try state.fail("{s} is not valid JSON", .{entry});
        return .{ .value = null, .files = state.files.items };
    };
    try state.stack.append(arena, entry);
    const resolved = try state.resolve(root, dirName(entry), "", 0);
    return .{ .value = resolved, .files = state.files.items };
}

const State = struct {
    arena: Allocator,
    reader: Reader,
    diags: *std.ArrayList(config.Diagnostic),
    stack: std.ArrayList([]const u8) = .empty,
    files: std.ArrayList([]const u8) = .empty,

    fn fail(self: *State, comptime fmt: []const u8, args: anytype) Allocator.Error!void {
        try self.diags.append(self.arena, .{
            .severity = .@"error",
            .message = try std.fmt.allocPrint(self.arena, fmt, args),
        });
    }

    fn resolve(self: *State, value: std.json.Value, dir: []const u8, path: []const u8, depth: usize) Allocator.Error!std.json.Value {
        switch (value) {
            .array => |items| {
                var out = std.json.Array.init(self.arena);
                for (items.items, 0..) |item, i| {
                    const child = try std.fmt.allocPrint(self.arena, "{s}[{d}]", .{ path, i });
                    try out.append(try self.resolve(item, dir, child, depth));
                }
                return .{ .array = out };
            },
            .object => |obj| return self.resolveObject(obj, dir, path, depth),
            else => return value,
        }
    }

    fn resolveObject(self: *State, obj: std.json.ObjectMap, dir: []const u8, path: []const u8, depth: usize) Allocator.Error!std.json.Value {
        // Siblings (and plain objects) are resolved first, relative to this file.
        var plain: std.json.ObjectMap = .empty;
        var it = obj.iterator();
        while (it.next()) |entry| {
            if (std.mem.eql(u8, entry.key_ptr.*, "$ref")) continue;
            const child = if (path.len == 0)
                try self.arena.dupe(u8, entry.key_ptr.*)
            else
                try std.fmt.allocPrint(self.arena, "{s}.{s}", .{ path, entry.key_ptr.* });
            try plain.put(self.arena, entry.key_ptr.*, try self.resolve(entry.value_ptr.*, dir, child, depth));
        }
        const ref_value = obj.get("$ref") orelse return .{ .object = plain };
        const shown = if (path.len == 0) "(root)" else path;
        if (ref_value != .string) {
            try self.fail("{s}.$ref: expected a relative path to a .json file, found {s}", .{ shown, jsonType(ref_value) });
            return .{ .object = plain };
        }
        const target = normalize(self.arena, dir, ref_value.string) orelse {
            try self.fail("{s}.$ref: \"{s}\" must be a relative path inside the project", .{ shown, ref_value.string });
            return .{ .object = plain };
        };
        if (!std.mem.endsWith(u8, target, ".json")) {
            try self.fail("{s}.$ref: \"{s}\" must point to a .json file", .{ shown, ref_value.string });
            return .{ .object = plain };
        }
        for (self.stack.items) |seen| if (std.mem.eql(u8, seen, target)) {
            try self.fail("{s}.$ref: circular reference to {s}", .{ shown, target });
            return .{ .object = plain };
        };
        if (depth >= max_depth) {
            try self.fail("{s}.$ref: references are nested deeper than {d} files", .{ shown, max_depth });
            return .{ .object = plain };
        }
        try self.files.append(self.arena, target);
        const text = self.reader.read(self.reader.ctx, self.arena, target) catch |err| {
            try self.fail("{s}.$ref: {s} could not be read: {s}", .{ shown, target, @errorName(err) });
            return .{ .object = plain };
        };
        const parsed = std.json.parseFromSliceLeaky(std.json.Value, self.arena, text, .{}) catch {
            try self.fail("{s}.$ref: {s} is not valid JSON", .{ shown, target });
            return .{ .object = plain };
        };
        try self.stack.append(self.arena, target);
        const resolved = try self.resolve(parsed, dirName(target), path, depth + 1);
        _ = self.stack.pop();
        if (resolved != .object) return resolved; // siblings ignored for non-objects
        var merged = resolved.object;
        var sib = plain.iterator();
        while (sib.next()) |entry| try merged.put(self.arena, entry.key_ptr.*, entry.value_ptr.*);
        return .{ .object = merged };
    }
};

fn dirName(file: []const u8) []const u8 {
    const idx = std.mem.lastIndexOfScalar(u8, file, '/') orelse return "";
    return file[0..idx];
}

/// Joins `ref` onto `dir` and removes `.` and `..` segments. Returns null for
/// absolute paths, URLs, and any path that leaves the project root.
pub fn normalize(arena: Allocator, dir: []const u8, ref: []const u8) ?[]const u8 {
    if (ref.len == 0 or ref[0] == '/' or ref[0] == '\\') return null;
    if (std.mem.indexOfScalar(u8, ref, ':') != null or std.mem.indexOfScalar(u8, ref, '\\') != null) return null;
    var parts: std.ArrayList([]const u8) = .empty;
    inline for (.{ dir, ref }) |chunk| {
        var it = std.mem.splitScalar(u8, chunk, '/');
        while (it.next()) |seg| {
            if (seg.len == 0 or std.mem.eql(u8, seg, ".")) continue;
            if (std.mem.eql(u8, seg, "..")) {
                if (parts.items.len == 0) return null;
                _ = parts.pop();
                continue;
            }
            parts.append(arena, seg) catch return null;
        }
    }
    if (parts.items.len == 0) return null;
    return std.mem.join(arena, "/", parts.items) catch null;
}

pub fn jsonType(v: std.json.Value) []const u8 {
    return switch (v) {
        .null => "null",
        .bool => "a boolean",
        .integer, .float, .number_string => "a number",
        .string => "a string",
        .array => "an array",
        .object => "an object",
    };
}

// Tests ----------------------------------------------------------------

const TestFiles = struct {
    names: []const []const u8,
    texts: []const []const u8,

    fn read(ctx: *anyopaque, arena: Allocator, path: []const u8) anyerror![]u8 {
        const self: *TestFiles = @ptrCast(@alignCast(ctx));
        for (self.names, self.texts) |n, t| if (std.mem.eql(u8, n, path)) return arena.dupe(u8, t);
        return error.FileNotFound;
    }
};

fn runLoad(arena: Allocator, files: *TestFiles, diags: *std.ArrayList(config.Diagnostic)) !Loaded {
    return load(arena, .{ .ctx = files, .read = TestFiles.read }, "docs.json", diags);
}

test "ref replaces an object with the file content" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var files = TestFiles{
        .names = &.{ "docs.json", "config/nav.json" },
        .texts = &.{ "{\"navigation\":{\"$ref\":\"./config/nav.json\"}}", "{\"pages\":[\"index\"]}" },
    };
    var diags: std.ArrayList(config.Diagnostic) = .empty;
    const out = try runLoad(arena, &files, &diags);
    try std.testing.expectEqual(@as(usize, 0), diags.items.len);
    const pages = out.value.?.object.get("navigation").?.object.get("pages").?;
    try std.testing.expectEqualStrings("index", pages.array.items[0].string);
    try std.testing.expectEqual(@as(usize, 2), out.files.len);
}

test "ref siblings win over an object target" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var files = TestFiles{
        .names = &.{ "docs.json", "a.json" },
        .texts = &.{ "{\"appearance\":{\"$ref\":\"a.json\",\"strict\":true}}", "{\"strict\":false,\"default\":\"dark\"}" },
    };
    var diags: std.ArrayList(config.Diagnostic) = .empty;
    const out = try runLoad(arena, &files, &diags);
    const a = out.value.?.object.get("appearance").?;
    try std.testing.expect(a.object.get("strict").?.bool);
    try std.testing.expectEqualStrings("dark", a.object.get("default").?.string);
}

test "ref siblings are ignored for an array target" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var files = TestFiles{
        .names = &.{ "docs.json", "r.json" },
        .texts = &.{ "{\"redirects\":{\"$ref\":\"r.json\",\"x\":1}}", "[{\"source\":\"/a\",\"destination\":\"/b\"}]" },
    };
    var diags: std.ArrayList(config.Diagnostic) = .empty;
    const out = try runLoad(arena, &files, &diags);
    try std.testing.expectEqual(@as(usize, 0), diags.items.len);
    try std.testing.expectEqual(@as(usize, 1), out.value.?.object.get("redirects").?.array.items.len);
}

test "nested refs resolve against the referencing file" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var files = TestFiles{
        .names = &.{ "docs.json", "cfg/a.json", "cfg/sub/b.json" },
        .texts = &.{ "{\"x\":{\"$ref\":\"cfg/a.json\"}}", "{\"y\":{\"$ref\":\"sub/b.json\"}}", "{\"z\":1}" },
    };
    var diags: std.ArrayList(config.Diagnostic) = .empty;
    const out = try runLoad(arena, &files, &diags);
    try std.testing.expectEqual(@as(usize, 0), diags.items.len);
    try std.testing.expectEqual(@as(i64, 1), out.value.?.object.get("x").?.object.get("y").?.object.get("z").?.integer);
}

test "ref cycle, escape, missing and invalid json are errors with the key path" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var files = TestFiles{
        .names = &.{ "docs.json", "a.json", "b.json", "bad.json" },
        .texts = &.{
            "{\"c\":{\"$ref\":\"a.json\"},\"e\":{\"$ref\":\"../x.json\"},\"m\":{\"$ref\":\"nope.json\"},\"i\":{\"$ref\":\"bad.json\"},\"t\":{\"$ref\":\"a.txt\"}}",
            "{\"$ref\":\"b.json\"}",
            "{\"$ref\":\"a.json\"}",
            "{oops",
        },
    };
    var diags: std.ArrayList(config.Diagnostic) = .empty;
    _ = try runLoad(arena, &files, &diags);
    try std.testing.expectEqual(@as(usize, 5), diags.items.len);
    try std.testing.expect(std.mem.indexOf(u8, diags.items[0].message, "circular") != null);
    try std.testing.expect(std.mem.startsWith(u8, diags.items[0].message, "c.$ref"));
    try std.testing.expect(std.mem.indexOf(u8, diags.items[1].message, "inside the project") != null);
    try std.testing.expect(std.mem.indexOf(u8, diags.items[2].message, "could not be read") != null);
    try std.testing.expect(std.mem.indexOf(u8, diags.items[3].message, "not valid JSON") != null);
    try std.testing.expect(std.mem.indexOf(u8, diags.items[4].message, ".json file") != null);
}

test "normalize rejects absolute paths, urls and escapes" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    try std.testing.expect(normalize(arena, "", "/etc/passwd") == null);
    try std.testing.expect(normalize(arena, "", "https://x/y.json") == null);
    try std.testing.expect(normalize(arena, "a", "../../x.json") == null);
    try std.testing.expectEqualStrings("x.json", normalize(arena, "a", "../x.json").?);
    try std.testing.expectEqualStrings("a/b/c.json", normalize(arena, "a", "./b/c.json").?);
}
