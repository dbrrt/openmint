//! The YAML block at the top of a page: `key: value` lines, with lists either
//! inline (`[a, b]`) or on the following lines. Nested objects are skipped.
const std = @import("std");
const util = @import("util.zig");

pub const Meta = struct {
    /// The whole block, for keys that are read by name.
    text: []const u8 = "",
    tag: ?[]const u8 = null,
    deprecated: bool = false,
    title: ?[]const u8 = null,
    description: ?[]const u8 = null,
    icon: ?[]const u8 = null,
    icon_type: []const u8 = "",
    sidebar_title: ?[]const u8 = null,
    mode: ?[]const u8 = null,
    last_updated: ?[]const u8 = null,
    rss: bool = false,
    updates_per_page: u32 = 50,
    filter_match_all: bool = false,
    /// Null when the page does not say, so that a group can decide.
    hidden: ?bool = null,
    noindex: bool = false,
    searchable: bool = true,
    boost: ?f64 = null,
    hide_pagination: bool = false,
    hide_api_marker: bool = false,

    /// The text after `name:`, without quotes. Null when absent or empty.
    pub fn get(self: Meta, name: []const u8) ?[]const u8 {
        const entry = find(self.text, name) orelse return null;
        return if (entry.value.len > 0) entry.value else null;
    }

    pub fn list(self: Meta, name: []const u8) List {
        const entry = find(self.text, name) orelse return .{};
        if (util.starts(entry.value, "[")) return .{ .inline_rest = std.mem.trim(u8, entry.value, "[] \t") };
        if (entry.value.len > 0) return .{ .single = entry.value };
        return .{ .block = entry.block };
    }
};

pub const Entry = struct {
    key: []const u8,
    value: []const u8,
    /// The indented or `- ` lines below the key.
    block: []const u8,
};

pub const Entries = struct {
    text: []const u8,
    at: usize = 0,

    pub fn next(self: *Entries) ?Entry {
        while (self.at < self.text.len) {
            const line = self.take();
            const cut = keyEnd(line) orelse continue;
            const start = self.at;
            while (self.at < self.text.len and !topLevel(self.text[self.at..])) _ = self.take();
            return .{ .key = unquote(util.trim(line[0..cut])), .value = scalar(line[cut + 1 ..]), .block = self.text[start..self.at] };
        }
        return null;
    }

    fn take(self: *Entries) []const u8 {
        const end = std.mem.findScalarPos(u8, self.text, self.at, '\n') orelse self.text.len;
        defer self.at = @min(end + 1, self.text.len);
        return std.mem.trimEnd(u8, self.text[self.at..end], " \t\r");
    }

    fn topLevel(rest: []const u8) bool {
        return switch (rest[0]) {
            ' ', '\t', '-', '\r', '\n', '#' => false,
            else => true,
        };
    }
};

/// Where the key ends; a quoted key such as `"og:title"` may hold colons.
fn keyEnd(line: []const u8) ?usize {
    if (line.len == 0 or line[0] == '#' or line[0] == ' ' or line[0] == '\t' or line[0] == '-') return null;
    const from = if (line[0] == '"' or line[0] == '\'') (std.mem.findScalarPos(u8, line, 1, line[0]) orelse return null) else 0;
    return std.mem.findScalarPos(u8, line, from, ':');
}

fn find(text: []const u8, name: []const u8) ?Entry {
    var it = Entries{ .text = text };
    var found: ?Entry = null;
    while (it.next()) |entry| if (util.eql(entry.key, name)) {
        found = entry;
    };
    return found;
}

/// Without quotes, or without a trailing ` # comment`.
fn scalar(raw: []const u8) []const u8 {
    const value = util.trim(raw);
    if (value.len == 0 or value[0] == '#') return "";
    if (value[0] == '"' or value[0] == '\'') {
        if (std.mem.find(u8, value, " #")) |at| {
            const kept = util.trim(value[0..at]);
            if (kept.len >= 2 and kept[kept.len - 1] == value[0]) return unquote(kept);
        }
        return unquote(value);
    }
    if (std.mem.find(u8, value, " #")) |at| return util.trim(value[0..at]);
    return value;
}

pub const List = struct {
    inline_rest: ?[]const u8 = null,
    single: ?[]const u8 = null,
    block: []const u8 = "",

    pub fn next(self: *List) ?[]const u8 {
        if (self.single) |value| {
            self.single = null;
            return value;
        }
        if (self.inline_rest) |rest| {
            if (rest.len == 0) return null;
            var end: usize = 0;
            var quote: u8 = 0;
            while (end < rest.len) : (end += 1) {
                if (quote != 0) {
                    if (rest[end] == quote) quote = 0;
                } else if (rest[end] == '"' or rest[end] == '\'') {
                    quote = rest[end];
                } else if (rest[end] == ',') break;
            }
            self.inline_rest = util.trim(rest[@min(end + 1, rest.len)..]);
            return unquote(util.trim(rest[0..end]));
        }
        while (self.block.len > 0) {
            const end = std.mem.findScalar(u8, self.block, '\n') orelse self.block.len;
            const line = util.trim(self.block[0..end]);
            self.block = self.block[@min(end + 1, self.block.len)..];
            if (util.starts(line, "- ")) return scalar(line[2..]);
        }
        return null;
    }
};

pub fn parse(text: []const u8) Meta {
    var out: Meta = .{ .text = text };
    var it = Entries{ .text = text };
    while (it.next()) |entry| {
        const key = entry.key;
        const value = entry.value;
        const yes = util.eql(value, "true");
        if (util.eql(key, "title")) out.title = value;
        if (util.eql(key, "description")) out.description = value;
        if (util.eql(key, "icon")) out.icon = value;
        if (util.eql(key, "iconType")) out.icon_type = value;
        if (util.eql(key, "sidebarTitle") or util.eql(key, "sidebar_title")) out.sidebar_title = value;
        if (util.eql(key, "mode")) out.mode = value;
        if (util.eql(key, "tag")) out.tag = value;
        if (util.eql(key, "deprecated")) out.deprecated = yes;
        if (util.eql(key, "lastUpdatedDate")) out.last_updated = value;
        if (util.eql(key, "rss")) out.rss = yes;
        if (util.eql(key, "updatesPerPage")) {
            const n = std.fmt.parseInt(u32, value, 10) catch 0;
            if (n > 0) out.updates_per_page = n;
        }
        if (util.eql(key, "filterTagMatch")) out.filter_match_all = util.eql(value, "all");
        if (util.eql(key, "hidden") and value.len > 0) out.hidden = yes;
        if (util.eql(key, "noindex")) out.noindex = yes;
        if (util.eql(key, "searchable")) out.searchable = !util.eql(value, "false");
        if (util.eql(key, "boost")) if (std.fmt.parseFloat(f64, value)) |n| {
            if (std.math.isFinite(n) and n > 0) out.boost = n;
        } else |_| {};
        if (util.eql(key, "hideFooterPagination")) out.hide_pagination = yes;
        if (util.eql(key, "hideApiMarker")) out.hide_api_marker = yes;
    }
    return out;
}

/// A value on one line: `>` and `|` blocks are joined with spaces.
pub fn joined(arena: std.mem.Allocator, meta: Meta, name: []const u8) !?[]const u8 {
    const entry = find(meta.text, name) orelse return null;
    if (entry.value.len == 0 or (entry.value[0] != '>' and entry.value[0] != '|')) return entry.value;
    var out: std.ArrayList(u8) = .empty;
    var lines = std.mem.tokenizeAny(u8, entry.block, "\r\n");
    while (lines.next()) |raw| {
        const line = util.trim(raw);
        if (line.len == 0) continue;
        if (out.items.len > 0) try out.append(arena, ' ');
        try out.appendSlice(arena, line);
    }
    return out.items;
}

fn unquote(s: []const u8) []const u8 {
    if (s.len >= 2) {
        const a = s[0];
        const b = s[s.len - 1];
        if ((a == '"' and b == '"') or (a == '\'' and b == '\'')) return s[1 .. s.len - 1];
    }
    return s;
}

test "keys, lists and blocks" {
    const t = std.testing;
    const meta = parse(
        \\title: "A: b"   # note
        \\hidden: true # for now
        \\boost: 2.5
        \\searchable: false
        \\"og:title": Social
        \\keywords: ["one, two", three]
        \\related:
        \\  - /guides/setup
        \\  - Acme status: https://status.acme.example
        \\description: >-
        \\  First line
        \\  second line.
        \\contextual:
        \\  title: not the title
        \\noindex: false
    );
    try t.expectEqualStrings("A: b", meta.title.?);
    try t.expectEqual(true, meta.hidden.?);
    try t.expectEqual(@as(f64, 2.5), meta.boost.?);
    try t.expect(!meta.searchable and !meta.noindex);
    try t.expectEqualStrings("Social", meta.get("og:title").?);
    var words = meta.list("keywords");
    try t.expectEqualStrings("one, two", words.next().?);
    try t.expectEqualStrings("three", words.next().?);
    try t.expect(words.next() == null);
    var related = meta.list("related");
    try t.expectEqualStrings("/guides/setup", related.next().?);
    try t.expectEqualStrings("Acme status: https://status.acme.example", related.next().?);
    try t.expect(related.next() == null);
    var arena_state = std.heap.ArenaAllocator.init(t.allocator);
    defer arena_state.deinit();
    try t.expectEqualStrings("First line second line.", (try joined(arena_state.allocator(), meta, "description")).?);
}

test "values out of range are ignored" {
    const t = std.testing;
    const meta = parse("boost: -1\nupdatesPerPage: 0\nhidden:\n");
    try t.expect(meta.boost == null and meta.hidden == null);
    try t.expectEqual(@as(u32, 50), meta.updates_per_page);
}
