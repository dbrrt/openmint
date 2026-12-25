//! Argument parsing for `omint`, driven by each command's flag table.
const std = @import("std");

pub const Flag = struct {
    /// Without the leading dashes.
    name: []const u8,
    kind: enum {
        switch_,
        value,
        /// One value, split at commas.
        commas,
        /// Every argument up to the next flag.
        list,
    } = .switch_,
    /// Shown in the help text.
    arg: []const u8 = "",
    help: []const u8,
};

pub const Command = struct {
    name: []const u8,
    /// Positional arguments, as the help text shows them.
    args: []const u8 = "[directory]",
    max_positionals: usize = 1,
    summary: []const u8,
    flags: []const Flag = &.{},
};

pub const Parsed = struct {
    positionals: []const []const u8 = &.{},
    names: []const []const u8 = &.{},
    values: []const []const []const u8 = &.{},

    pub fn has(self: Parsed, name: []const u8) bool {
        for (self.names) |item| if (std.mem.eql(u8, item, name)) return true;
        return false;
    }

    pub fn list(self: Parsed, name: []const u8) []const []const u8 {
        for (self.names, self.values) |item, found| if (std.mem.eql(u8, item, name)) return found;
        return &.{};
    }

    pub fn value(self: Parsed, name: []const u8) ?[]const u8 {
        const found = self.list(name);
        return if (found.len > 0) found[0] else null;
    }

    pub fn positional(self: Parsed, index: usize) ?[]const u8 {
        return if (index < self.positionals.len) self.positionals[index] else null;
    }
};

pub const Result = union(enum) {
    ok: Parsed,
    /// What is wrong with the arguments.
    bad: []const u8,
};

pub fn parse(arena: std.mem.Allocator, command: Command, args: []const []const u8) !Result {
    var positionals: std.ArrayList([]const u8) = .empty;
    var names: std.ArrayList([]const u8) = .empty;
    var values: std.ArrayList([]const []const u8) = .empty;
    var only_positionals = false;
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        const arg = args[i];
        if (only_positionals or arg.len < 2 or arg[0] != '-') {
            if (positionals.items.len == command.max_positionals)
                return .{ .bad = try std.fmt.allocPrint(arena, "unexpected argument {s}", .{arg}) };
            try positionals.append(arena, arg);
            continue;
        }
        if (std.mem.eql(u8, arg, "--")) {
            only_positionals = true;
            continue;
        }
        const equals = std.mem.findScalar(u8, arg, '=');
        const name = std.mem.trimStart(u8, arg[0 .. equals orelse arg.len], "-");
        const flag = for (command.flags) |flag| {
            if (std.mem.eql(u8, flag.name, name)) break flag;
        } else return .{ .bad = try std.fmt.allocPrint(arena, "unknown flag {s}", .{arg}) };

        var found: std.ArrayList([]const u8) = .empty;
        if (flag.kind == .switch_) {
            if (equals) |at| {
                const text = arg[at + 1 ..];
                if (std.mem.eql(u8, text, "false")) continue;
                if (!std.mem.eql(u8, text, "true"))
                    return .{ .bad = try std.fmt.allocPrint(arena, "--{s} takes no value", .{name}) };
            }
        } else {
            if (equals) |at| {
                try found.append(arena, arg[at + 1 ..]);
            } else {
                while (i + 1 < args.len and (args[i + 1].len == 0 or args[i + 1][0] != '-')) {
                    i += 1;
                    try found.append(arena, args[i]);
                    if (flag.kind != .list) break;
                }
            }
            if (found.items.len == 0)
                return .{ .bad = try std.fmt.allocPrint(arena, "--{s} needs a value", .{name}) };
            if (flag.kind == .commas) {
                const joined = found.items[0];
                found.clearRetainingCapacity();
                var parts = std.mem.tokenizeAny(u8, joined, ", ");
                while (parts.next()) |part| try found.append(arena, part);
            }
        }
        try names.append(arena, flag.name);
        try values.append(arena, found.items);
    }
    return .{ .ok = .{ .positionals = positionals.items, .names = names.items, .values = values.items } };
}

test "flags and positionals" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const command: Command = .{ .name = "x", .summary = "", .flags = &.{
        .{ .name = "fix", .help = "" },
        .{ .name = "port", .kind = .value, .help = "" },
        .{ .name = "files", .kind = .list, .help = "" },
        .{ .name = "disable", .kind = .commas, .help = "" },
    } };
    const ok = (try parse(arena, command, &.{ "docs", "--port", "4000", "--files", "a", "b", "--disable=x,y", "--fix" })).ok;
    try std.testing.expectEqualStrings("docs", ok.positional(0).?);
    try std.testing.expectEqualStrings("4000", ok.value("port").?);
    try std.testing.expectEqual(2, ok.list("files").len);
    try std.testing.expectEqualStrings("y", ok.list("disable")[1]);
    try std.testing.expect(ok.has("fix"));
    try std.testing.expect(!(try parse(arena, command, &.{"--fix=false"})).ok.has("fix"));
    try std.testing.expectEqualStrings("unknown flag --nope", (try parse(arena, command, &.{"--nope"})).bad);
    try std.testing.expectEqualStrings("--port needs a value", (try parse(arena, command, &.{"--port"})).bad);
    try std.testing.expectEqualStrings("unexpected argument b", (try parse(arena, command, &.{ "a", "b" })).bad);
}
