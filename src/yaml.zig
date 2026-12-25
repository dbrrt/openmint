//! Reads YAML into JSON values, for OpenAPI files. Covers block and flow
//! collections, every scalar style, comments, anchors, aliases and merge keys.
//! Not covered, and reported as such: complex keys (`? `) and several
//! documents in one file.
const std = @import("std");
const util = @import("util.zig");

const Value = std.json.Value;
const Allocator = std.mem.Allocator;
pub const Error = error{ InvalidYaml, OutOfMemory };

pub const Failure = struct { line: usize = 0, message: []const u8 = "" };

pub fn parse(arena: Allocator, source: []const u8, failure: *Failure) Error!Value {
    var text = source;
    if (util.starts(text, "\xEF\xBB\xBF")) text = text[3..];
    if (std.mem.findScalar(u8, text, '\r') != null) text = try std.mem.replaceOwned(u8, arena, text, "\r\n", "\n");
    var p = Parser{ .arena = arena, .text = text, .failure = failure, .anchors = .init(arena) };
    if (!try p.toContent()) return .null;
    while (p.text[p.at] == '%') {
        p.at = p.lineEnd();
        if (!try p.toContent()) return .null;
    }
    if (p.marker("---")) {
        p.at += 3;
        // The document may begin on the marker's line.
        p.skipSpaces();
        if (p.atLineEnd() and !try p.toContent()) return .null;
    }
    const value = try p.node(-1, .root);
    if (try p.toContent()) {
        if (p.marker("---")) return p.fail("only one document per file is supported");
        if (!p.marker("...")) return p.fail("unexpected content; check the indentation");
    }
    return value;
}

const Place = enum { root, map_value, seq_item };

const Parser = struct {
    arena: Allocator,
    text: []const u8,
    at: usize = 0,
    depth: usize = 0,
    failure: *Failure,
    anchors: std.StringHashMap(Value),

    fn fail(self: *Parser, message: []const u8) Error {
        self.failure.* = .{ .line = std.mem.countScalar(u8, self.text[0..@min(self.at, self.text.len)], '\n') + 1, .message = message };
        return error.InvalidYaml;
    }

    fn peek(self: *const Parser, offset: usize) u8 {
        return if (self.at + offset < self.text.len) self.text[self.at + offset] else '\n';
    }

    fn lineStart(self: *const Parser) usize {
        return if (std.mem.findScalarLast(u8, self.text[0..self.at], '\n')) |i| i + 1 else 0;
    }

    fn lineEnd(self: *const Parser) usize {
        return std.mem.findScalarPos(u8, self.text, self.at, '\n') orelse self.text.len;
    }

    fn column(self: *const Parser) isize {
        return @intCast(self.at - self.lineStart());
    }

    fn skipSpaces(self: *Parser) void {
        while (self.at < self.text.len and (self.text[self.at] == ' ' or self.text[self.at] == '\t')) self.at += 1;
    }

    /// Nothing but a comment left on this line.
    fn atLineEnd(self: *const Parser) bool {
        if (self.at >= self.text.len or self.text[self.at] == '\n') return true;
        return self.text[self.at] == '#' and (self.at == 0 or std.mem.findScalar(u8, " \t\n", self.text[self.at - 1]) != null);
    }

    /// Moves to the next character that is neither space nor comment.
    fn toContent(self: *Parser) Error!bool {
        while (self.at < self.text.len) {
            const fresh = self.at == self.lineStart();
            const from = self.at;
            self.skipSpaces();
            if (self.atLineEnd()) {
                self.at = @min(self.lineEnd() + 1, self.text.len);
                continue;
            }
            if (fresh and std.mem.findScalar(u8, self.text[from..self.at], '\t') != null) return self.fail("tabs cannot indent YAML");
            return true;
        }
        return false;
    }

    /// `---` or `...` at the start of a line.
    fn marker(self: *const Parser, mark: []const u8) bool {
        return markerAt(self.text, self.at, mark);
    }

    fn markerAt(text: []const u8, at: usize, mark: []const u8) bool {
        if (at != 0 and text[at - 1] != '\n') return false;
        if (!util.starts(text[at..], mark)) return false;
        return at + 3 >= text.len or std.mem.findScalar(u8, " \t\n", text[at + 3]) != null;
    }

    fn dash(self: *const Parser) bool {
        return self.peek(0) == '-' and std.mem.findScalar(u8, " \t\n", self.peek(1)) != null;
    }

    /// The value at the cursor. `parent` is the column of the collection it
    /// belongs to.
    fn node(self: *Parser, parent: isize, place: Place) Error!Value {
        self.depth += 1;
        defer self.depth -= 1;
        if (self.depth > 200) return self.fail("nested too deeply");

        var fresh = place != .map_value;
        var anchor: ?[]const u8 = null;
        var text_tag = false;
        while (true) {
            self.skipSpaces();
            if (self.atLineEnd()) {
                if (!try self.toContent()) return self.keep(anchor, .null);
                const col = self.column();
                // A list may sit at the same column as the key that holds it.
                const list = place == .map_value and col == parent and self.dash();
                if ((col <= parent and !list) or self.marker("---") or self.marker("...")) return self.keep(anchor, .null);
                fresh = true;
            }
            const c = self.peek(0);
            if (c == '&') {
                anchor = self.word();
            } else if (c == '!') {
                text_tag = util.eql(self.word(), "!str");
            } else break;
        }
        return self.keep(anchor, try self.content(parent, fresh, text_tag));
    }

    fn keep(self: *Parser, anchor: ?[]const u8, value: Value) Error!Value {
        if (anchor) |name| try self.anchors.put(name, value);
        return value;
    }

    /// The name after `&`, `*` or `!`.
    fn word(self: *Parser) []const u8 {
        self.at += 1;
        const start = self.at;
        while (std.mem.findScalar(u8, " \t\n,[]{}", self.peek(0)) == null) self.at += 1;
        return self.text[start..self.at];
    }

    fn content(self: *Parser, parent: isize, fresh: bool, text_tag: bool) Error!Value {
        if (self.dash()) {
            if (!fresh) return self.fail("a list must start on its own line");
            return self.sequence();
        }
        const key = self.keyEnd() != null;
        if (key and fresh) return self.mapping();
        if (key) return self.fail("a second `: ` on the line; put the text in quotes");
        switch (self.peek(0)) {
            '|', '>' => return .{ .string = try self.blockText(parent) },
            '[', '{' => return self.finish(try self.flow()),
            '"', '\'' => return self.finish(.{ .string = try self.quoted() }),
            '*' => return self.finish(try self.alias()),
            '?' => if (self.peek(1) == ' ') return self.fail("complex keys are not supported"),
            '@', '`', '%' => return self.fail("text cannot start with this character; put it in quotes"),
            else => {},
        }
        const text = try self.plain(parent);
        return if (text_tag) .{ .string = text } else resolve(text);
    }

    fn alias(self: *Parser) Error!Value {
        const name = self.word();
        return self.anchors.get(name) orelse self.fail("unknown alias");
    }

    /// Only a comment may follow on the line.
    fn finish(self: *Parser, value: Value) Error!Value {
        self.skipSpaces();
        if (!self.atLineEnd()) return self.fail("unexpected text after the value");
        return value;
    }

    /// Where the `:` of a key at the cursor is, if this is a key.
    fn keyEnd(self: *const Parser) ?usize {
        const end = self.lineEnd();
        var i = self.at;
        const first = self.peek(0);
        if (first == '"' or first == '\'') {
            i += 1;
            while (i < end and self.text[i] != first) : (i += 1) {
                if (first == '"' and self.text[i] == '\\') i += 1;
                if (first == '\'' and i + 1 < end and self.text[i] == '\'' and self.text[i + 1] == '\'') i += 1;
            }
            i += 1;
            while (i < end and self.text[i] == ' ') i += 1;
            return if (i < end and self.text[i] == ':' and (i + 1 == end or self.text[i + 1] == ' ' or self.text[i + 1] == '\t')) i else null;
        }
        if (std.mem.findScalar(u8, "[{|>#", first) != null) return null;
        while (i < end) : (i += 1) {
            if (self.text[i] == '#' and i > self.at and self.text[i - 1] == ' ') return null;
            if (self.text[i] == ':' and (i + 1 == end or self.text[i + 1] == ' ' or self.text[i + 1] == '\t')) return i;
        }
        return null;
    }

    fn mapping(self: *Parser) Error!Value {
        const col = self.column();
        var map: std.json.ObjectMap = .empty;
        var merges: std.ArrayList(Value) = .empty;
        while (true) {
            const colon = self.keyEnd() orelse return self.fail("expected `key: value`");
            const quote = self.peek(0) == '"' or self.peek(0) == '\'';
            const name = if (quote) try self.quoted() else std.mem.trimEnd(u8, self.text[self.at..colon], " \t");
            self.at = colon + 1;
            const value = try self.node(col, .map_value);
            if (!quote and util.eql(name, "<<")) try merges.append(self.arena, value) else try map.put(self.arena, name, value);
            if (!try self.toContent()) break;
            const next = self.column();
            if (next < col or self.marker("---") or self.marker("...")) break;
            if (next > col) return self.fail("this line is indented too far");
            if (self.dash()) break;
        }
        for (merges.items) |merge| switch (merge) {
            .object => try self.mergeInto(&map, merge),
            .array => |list| for (list.items) |item| try self.mergeInto(&map, item),
            else => return self.fail("`<<` needs a mapping"),
        };
        return .{ .object = map };
    }

    /// Keys written next to `<<` win over merged ones.
    fn mergeInto(self: *Parser, map: *std.json.ObjectMap, from: Value) Error!void {
        if (from != .object) return self.fail("`<<` needs a mapping");
        for (from.object.keys(), from.object.values()) |name, value| {
            if (!map.contains(name)) try map.put(self.arena, name, value);
        }
    }

    fn sequence(self: *Parser) Error!Value {
        const col = self.column();
        var list: std.json.Array = .init(self.arena);
        while (true) {
            self.at += 1;
            try list.append(try self.node(col, .seq_item));
            if (!try self.toContent()) break;
            const next = self.column();
            if (next > col) return self.fail("this line is indented too far");
            if (next < col or !self.dash() or self.marker("---")) break;
        }
        return .{ .array = list };
    }

    /// Unquoted text, which may go on over more indented lines.
    fn plain(self: *Parser, parent: isize) Error![]const u8 {
        var out: std.ArrayList(u8) = .empty;
        try out.appendSlice(self.arena, self.plainLine());
        while (self.at < self.text.len and self.text[self.at] == '\n') {
            var blanks: usize = 0;
            var i = self.at + 1;
            const next = while (i < self.text.len) {
                const end = std.mem.findScalarPos(u8, self.text, i, '\n') orelse self.text.len;
                var first = i;
                while (first < end and (self.text[first] == ' ' or self.text[first] == '\t')) first += 1;
                if (first < end) break first;
                blanks += 1;
                i = end + 1;
            } else break;
            if (@as(isize, @intCast(next - i)) <= parent or self.text[next] == '#') break;
            if (markerAt(self.text, i, "---") or markerAt(self.text, i, "...")) break;
            self.at = next;
            if (self.keyEnd() != null) return self.fail("a key cannot follow text here; check the indentation");
            if (blanks == 0) try out.append(self.arena, ' ') else try out.appendNTimes(self.arena, '\n', blanks);
            try out.appendSlice(self.arena, self.plainLine());
        }
        return out.items;
    }

    fn plainLine(self: *Parser) []const u8 {
        const end = self.lineEnd();
        const line = self.text[self.at..end];
        const cut = std.mem.find(u8, line, " #");
        self.at = end;
        return std.mem.trimEnd(u8, if (cut) |i| line[0..i] else line, " \t");
    }

    /// `|` keeps line breaks, `>` joins lines.
    fn blockText(self: *Parser, parent: isize) Error![]const u8 {
        const folded = self.peek(0) == '>';
        self.at += 1;
        var chomp: u8 = 0;
        var indent: ?usize = null;
        while (true) : (self.at += 1) switch (self.peek(0)) {
            '+', '-' => |c| chomp = c,
            '1'...'9' => |c| indent = @as(usize, @intCast(@max(parent, 0))) + (c - '0'),
            else => break,
        };
        _ = try self.finish(.null);
        self.at = @min(self.lineEnd() + 1, self.text.len);

        var out: std.ArrayList(u8) = .empty;
        var breaks: usize = 0;
        var first = true;
        var was_deeper = false;
        // The last line of a file may lack its line break.
        var ended = true;
        while (self.at < self.text.len) {
            const end = self.lineEnd();
            const line = self.text[self.at..end];
            const spaces = line.len - std.mem.trimStart(u8, line, " ").len;
            if (spaces == line.len and (indent == null or line.len <= indent.?)) {
                breaks += 1;
                self.at = @min(end + 1, self.text.len);
                continue;
            }
            if (indent == null) {
                if (@as(isize, @intCast(spaces)) <= parent) break;
                indent = spaces;
            }
            if (spaces < indent.?) break;
            const body = line[indent.?..];
            const deeper = body[0] == ' ' or body[0] == '\t';
            // `breaks` counts the empty lines since the last text.
            if (first) {
                try out.appendNTimes(self.arena, '\n', breaks);
            } else if (folded and !deeper and !was_deeper) {
                if (breaks == 0) try out.append(self.arena, ' ') else try out.appendNTimes(self.arena, '\n', breaks);
            } else try out.appendNTimes(self.arena, '\n', breaks + 1);
            try out.appendSlice(self.arena, body);
            was_deeper = deeper;
            ended = end < self.text.len;
            first = false;
            breaks = 0;
            self.at = @min(end + 1, self.text.len);
        }
        if (first) {
            if (chomp == '+') try out.appendNTimes(self.arena, '\n', breaks);
            return out.items;
        }
        if (chomp == '+' and ended) try out.appendNTimes(self.arena, '\n', breaks + 1);
        if (chomp == 0 and ended) try out.append(self.arena, '\n');
        return out.items;
    }

    fn quoted(self: *Parser) Error![]const u8 {
        const quote = self.text[self.at];
        const start = self.at;
        self.at += 1;
        var out: std.ArrayList(u8) = .empty;
        // Spaces before this length came from an escape and stay.
        var solid: usize = 0;
        while (self.at < self.text.len) {
            const c = self.text[self.at];
            self.at += 1;
            if (c == quote) {
                if (quote == '"' or self.peek(0) != '\'') return out.items;
                self.at += 1;
                try out.append(self.arena, '\'');
            } else if (c == '\\' and quote == '"') {
                if (self.peek(0) == '\n') {
                    self.at += 1;
                    self.skipSpaces();
                } else try self.escape(&out);
                solid = out.items.len;
            } else if (c == '\n') {
                while (out.items.len > solid and (out.getLast() == ' ' or out.getLast() == '\t')) _ = out.pop();
                var blanks: usize = 0;
                self.skipSpaces();
                while (self.at < self.text.len and self.text[self.at] == '\n') {
                    blanks += 1;
                    self.at += 1;
                    self.skipSpaces();
                }
                if (blanks == 0) try out.append(self.arena, ' ') else try out.appendNTimes(self.arena, '\n', blanks);
            } else try out.append(self.arena, c);
        }
        self.at = start;
        return self.fail("the quote is not closed");
    }

    fn escape(self: *Parser, out: *std.ArrayList(u8)) Error!void {
        const c = self.peek(0);
        self.at += 1;
        const text: []const u8 = switch (c) {
            'n' => "\n",
            't', '\t' => "\t",
            'r' => "\r",
            '"' => "\"",
            '\\' => "\\",
            '/' => "/",
            ' ' => " ",
            '0' => "\x00",
            'a' => "\x07",
            'b' => "\x08",
            'e' => "\x1b",
            'f' => "\x0c",
            'v' => "\x0b",
            'N' => "\u{85}",
            '_' => "\u{a0}",
            'L' => "\u{2028}",
            'P' => "\u{2029}",
            'x' => return self.codepoint(out, 2),
            'u' => return self.codepoint(out, 4),
            'U' => return self.codepoint(out, 8),
            else => return self.fail("unknown escape in a double-quoted text"),
        };
        try out.appendSlice(self.arena, text);
    }

    fn hex(self: *Parser, digits: usize) Error!u21 {
        if (self.at + digits > self.text.len) return self.fail("incomplete escape");
        const n = std.fmt.parseInt(u21, self.text[self.at .. self.at + digits], 16) catch return self.fail("incomplete escape");
        self.at += digits;
        return n;
    }

    fn codepoint(self: *Parser, out: *std.ArrayList(u8), digits: usize) Error!void {
        var n = try self.hex(digits);
        // JSON-style surrogate pairs.
        if (n >= 0xD800 and n < 0xDC00 and util.starts(self.text[self.at..], "\\u")) {
            self.at += 2;
            const low = try self.hex(4);
            if (low < 0xDC00 or low > 0xDFFF) return self.fail("not a character");
            n = 0x10000 + ((n - 0xD800) << 10) + (low - 0xDC00);
        }
        var buf: [4]u8 = undefined;
        const len = std.unicode.utf8Encode(n, &buf) catch return self.fail("not a character");
        try out.appendSlice(self.arena, buf[0..len]);
    }

    /// `[a, b]` and `{a: b}`, over any number of lines.
    fn flow(self: *Parser) Error!Value {
        self.depth += 1;
        defer self.depth -= 1;
        if (self.depth > 200) return self.fail("nested too deeply");
        if (!try self.toContent()) return self.fail("the bracket is not closed");
        switch (self.peek(0)) {
            '{' => {
                self.at += 1;
                var map: std.json.ObjectMap = .empty;
                while (!try self.closes('}')) {
                    const name = try self.flowText();
                    try map.put(self.arena, name, try self.flowValue());
                    try self.separator('}');
                }
                return .{ .object = map };
            },
            '[' => {
                self.at += 1;
                var list: std.json.Array = .init(self.arena);
                while (!try self.closes(']')) {
                    var item = try self.flow();
                    if (try self.toContent() and self.peek(0) == ':') {
                        // A lone pair: `[a: b]`.
                        const name = if (item == .string) item.string else return self.fail("this key must be text");
                        var pair: std.json.ObjectMap = .empty;
                        try pair.put(self.arena, name, try self.flowValue());
                        item = .{ .object = pair };
                    }
                    try list.append(item);
                    try self.separator(']');
                }
                return .{ .array = list };
            },
            '"', '\'' => return .{ .string = try self.quoted() },
            '*' => return self.alias(),
            '&' => {
                const name = self.word();
                return self.keep(name, try self.flow());
            },
            '!' => {
                const text = util.eql(self.word(), "!str");
                if (!try self.toContent()) return self.fail("the bracket is not closed");
                return if (text) .{ .string = try self.flowText() } else self.flow();
            },
            else => return resolve(try self.flowText()),
        }
    }

    fn flowValue(self: *Parser) Error!Value {
        if (!try self.toContent()) return self.fail("the bracket is not closed");
        if (self.peek(0) != ':') return .null;
        self.at += 1;
        if (!try self.toContent()) return self.fail("the bracket is not closed");
        if (std.mem.findScalar(u8, ",]}", self.peek(0)) != null) return .null;
        return self.flow();
    }

    fn closes(self: *Parser, bracket: u8) Error!bool {
        if (!try self.toContent()) return self.fail("the bracket is not closed");
        if (self.peek(0) != bracket) return false;
        self.at += 1;
        return true;
    }

    fn separator(self: *Parser, bracket: u8) Error!void {
        if (!try self.toContent()) return self.fail("the bracket is not closed");
        if (self.peek(0) == ',') self.at += 1 else if (self.peek(0) != bracket) return self.fail("expected a comma or a closing bracket");
    }

    fn flowText(self: *Parser) Error![]const u8 {
        if (self.peek(0) == '"' or self.peek(0) == '\'') return self.quoted();
        var out: std.ArrayList(u8) = .empty;
        while (self.at < self.text.len) {
            const c = self.text[self.at];
            if (std.mem.findScalar(u8, ",[]{}", c) != null) break;
            if (c == ':' and std.mem.findScalar(u8, " \t\n,[]{}", self.peek(1)) != null) break;
            if (c == '#' and out.items.len > 0 and out.getLast() == ' ') break;
            if (c == '\n') {
                while (out.items.len > 0 and out.getLast() == ' ') _ = out.pop();
                self.at += 1;
                self.skipSpaces();
                try out.append(self.arena, ' ');
                continue;
            }
            try out.append(self.arena, c);
            self.at += 1;
        }
        const text = std.mem.trim(u8, out.items, " \t");
        if (text.len == 0) return self.fail("expected a value");
        return text;
    }
};

/// The type of unquoted text, by the YAML 1.2 core schema.
fn resolve(text: []const u8) Value {
    for ([_][]const u8{ "", "~", "null", "Null", "NULL" }) |word| if (util.eql(text, word)) return .null;
    for ([_][]const u8{ "true", "True", "TRUE" }) |word| if (util.eql(text, word)) return .{ .bool = true };
    for ([_][]const u8{ "false", "False", "FALSE" }) |word| if (util.eql(text, word)) return .{ .bool = false };
    if (util.starts(text, "0x")) return .{ .integer = std.fmt.parseInt(i64, text[2..], 16) catch return .{ .string = text } };
    if (util.starts(text, "0o")) return .{ .integer = std.fmt.parseInt(i64, text[2..], 8) catch return .{ .string = text } };
    // `parseInt` would take `1_000`, and `parseFloat` takes `inf` and `nan`.
    var digits = false;
    for (text, 0..) |c, i| switch (c) {
        '0'...'9' => digits = true,
        '+', '-' => if (i != 0 and std.ascii.toLower(text[i - 1]) != 'e') return .{ .string = text },
        '.' => {},
        'e', 'E' => if (!digits) return .{ .string = text },
        else => return .{ .string = text },
    };
    if (!digits) return .{ .string = text };
    if (std.fmt.parseInt(i64, text, 10)) |n| return .{ .integer = n } else |_| {}
    const n = std.fmt.parseFloat(f64, text) catch return .{ .string = text };
    return if (std.math.isFinite(n)) .{ .float = n } else .{ .string = text };
}

fn expectJson(source: []const u8, want: []const u8) !void {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    var failure: Failure = .{};
    const value = parse(arena_state.allocator(), source, &failure) catch |err| {
        std.debug.print("line {d}: {s}\n{s}\n", .{ failure.line, failure.message, source });
        return err;
    };
    try std.testing.expectEqualStrings(want, try std.json.Stringify.valueAlloc(arena_state.allocator(), value, .{}));
}

fn expectFailure(source: []const u8, line: usize) !void {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    var failure: Failure = .{};
    try std.testing.expectError(error.InvalidYaml, parse(arena_state.allocator(), source, &failure));
    try std.testing.expectEqual(line, failure.line);
}

test "block collections" {
    try expectJson("a: 1\nb:\n  c: [x, \"y\"]\n  d: {e: 1, f: }\n", "{\"a\":1,\"b\":{\"c\":[\"x\",\"y\"],\"d\":{\"e\":1,\"f\":null}}}");
    // A list at the column of its key, and items that are mappings.
    try expectJson("---\ntags:\n- name: a\n  x: 1\n-\n  name: b\n- - 1\n  - 2\nz:\n", "{\"tags\":[{\"name\":\"a\",\"x\":1},{\"name\":\"b\"},[1,2]],\"z\":null}");
    try expectJson("# c\r\n/pets/{id}: # note\r\n  '200':\r\n    ok: yes\r\n", "{\"/pets/{id}\":{\"200\":{\"ok\":\"yes\"}}}");
    try expectJson("", "null");
}

test "scalars" {
    try expectJson("[1, -2, 1.5, 1e3, 0x1f, true, ~, 1.2.3, 2026-01-02, +, .5, \"1\", !!str 5]", "[1,-2,1.5,1000,31,true,null,\"1.2.3\",\"2026-01-02\",\"+\",0.5,\"1\",\"5\"]");
    try expectJson("a: 'it''s'\nb: \"x\\n\\u00e9 \\\"q\\\"\"\nc: http://e.test/#x # y\nd: one\n  two\n\n  three\ne: \"one\n  two\"\n", "{\"a\":\"it's\",\"b\":\"x\\né \\\"q\\\"\",\"c\":\"http://e.test/#x\",\"d\":\"one two\\nthree\",\"e\":\"one two\"}");
}

test "block text" {
    try expectJson("a: |\n  one\n    two\n\n  three\n\nb: |-\n  x\nc: |+\n  y\n\nd: >\n  one\n  two\n\n  three\n    code\n  four\ne: >-\n  z\n", "{\"a\":\"one\\n  two\\n\\nthree\\n\",\"b\":\"x\",\"c\":\"y\\n\\n\",\"d\":\"one two\\nthree\\n  code\\nfour\\n\",\"e\":\"z\"}");
    try expectJson("- |\n # not a comment\n- b\n", "[\"# not a comment\\n\",\"b\"]");
}

test "block text at the end of a file" {
    try expectJson("- |\n  a", "[\"a\"]");
}

test "anchors and merge keys" {
    try expectJson("base: &b\n  x: 1\n  y: 2\nuse:\n  <<: *b\n  y: 3\nlist: [*b]\n", "{\"base\":{\"x\":1,\"y\":2},\"use\":{\"y\":3,\"x\":1},\"list\":[{\"x\":1,\"y\":2}]}");
}

test "mistakes name their line" {
    try expectFailure("a: 1\n   b: 2\n", 2);
    try expectFailure("a:\n\tb: 2\n", 2);
    try expectFailure("a: b: c\n", 1);
    try expectFailure("a: 1\nb: [1, 2\n", 3);
    try expectFailure("a: 1\nb: \"x\n", 2);
    try expectFailure("a: *none\n", 1);
    try expectFailure("a: 1\n---\nb: 1\n", 2);
}
