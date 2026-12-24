//! Turns page source into the Markdown served at a page's `.md` address:
//! components and HTML become plain Markdown, and code is left as written.
const std = @import("std");
const util = @import("util.zig");
const markdown = @import("markdown.zig");

const Attr = markdown.Attr;
const Error = std.mem.Allocator.Error;

pub const Options = struct {
    snippets: []const markdown.Snippet = &.{},
    variables: []const markdown.Variable = &.{},
};

pub fn toMarkdown(alloc: std.mem.Allocator, src: []const u8, options: Options) Error![]const u8 {
    var self = Exporter{ .alloc = alloc, .options = options };
    return self.body(try markdown.preprocess(alloc, src, options.variables));
}

/// What a tag becomes. A block gets blank lines around it.
const Piece = struct { text: []const u8, block: bool = true };

/// The last theme-specific image, to drop the dark copy of a light and dark pair.
const ThemedImage = struct { dark: bool, start: usize, end: usize };

const Exporter = struct {
    alloc: std.mem.Allocator,
    options: Options,
    depth: u8 = 0,

    fn fmt(self: *Exporter, comptime text: []const u8, args: anytype) Error![]const u8 {
        return std.fmt.allocPrint(self.alloc, text, args);
    }

    /// The content of a block component: unindented, converted, trimmed.
    fn body(self: *Exporter, src: []const u8) Error![]const u8 {
        return tidy(self.alloc, try self.convert(try markdown.dedent(self.alloc, src)));
    }

    /// Text that has to stay on one line, such as a title.
    fn line(self: *Exporter, src: []const u8) Error![]const u8 {
        const text = try self.body(src);
        const out = try self.alloc.dupe(u8, text);
        for (out) |*c| if (c.* == '\n' or c.* == '\r') {
            c.* = ' ';
        };
        return out;
    }

    fn convert(self: *Exporter, src: []const u8) Error![]const u8 {
        var out: std.ArrayList(u8) = .empty;
        var i: usize = 0;
        var line_start = true;
        // Column where the text of the current list item starts; 0 outside a list.
        var list_col: usize = 0;
        var image: ?ThemedImage = null;
        while (i < src.len) {
            if (line_start) {
                line_start = false;
                const text = markdown.lineSlice(src, i);
                const trimmed = util.trim(text);
                if (markdown.fenceAt(text) != null) {
                    const end = fenceEnd(src, i);
                    try out.appendSlice(self.alloc, src[i..end]);
                    i = end;
                    line_start = true;
                    continue;
                }
                if (util.starts(trimmed, "import ") or util.starts(trimmed, "export ")) {
                    i = markdown.skipStatement(src, i);
                    line_start = true;
                    continue;
                }
                if (trimmed.len > 0 and trimmed[0] == '{') {
                    i = markdown.nextLine(src, i);
                    line_start = true;
                    continue;
                }
                if (markdown.listMarker(text)) |marker| {
                    list_col = markdown.indentOf(text) + (if (marker.ordered) std.mem.findAny(u8, trimmed, ".)").? + 2 else 2);
                } else if (trimmed.len > 0 and markdown.indentOf(text) == 0) list_col = 0;
            }
            const c = src[i];
            if (c == '\\' and i + 1 < src.len) {
                try out.appendSlice(self.alloc, src[i .. i + 2]);
                line_start = src[i + 1] == '\n';
                i += 2;
                continue;
            }
            if (c == '`') {
                const end = codeEnd(src, i);
                try out.appendSlice(self.alloc, src[i..end]);
                i = end;
                continue;
            }
            if (c == '<') {
                // JSX fragments have no output of their own.
                if (util.starts(src[i..], "<>")) {
                    i += 2;
                    continue;
                }
                if (util.starts(src[i..], "</>")) {
                    i += 3;
                    continue;
                }
                const tag = (try markdown.parseOpenTag(self.alloc, src[i..])) orelse {
                    // A rule that cannot be read hides the rest: better short than leaking.
                    if (util.starts(src[i..], "<Visibility")) break;
                    try out.append(self.alloc, c);
                    i += 1;
                    continue;
                };
                var inner: []const u8 = "";
                var end = i + tag.after;
                if (!tag.self_close and !markdown.isVoid(tag.name)) {
                    const close = markdown.findClose(src[end..], tag.name) orelse {
                        if (util.eql(tag.name, "Visibility")) break;
                        try out.append(self.alloc, c);
                        i += 1;
                        continue;
                    };
                    inner = src[end..][0..close.inner_end];
                    end += close.after;
                }
                if (util.eql(tag.name, "img")) {
                    if (imageTheme(tag.attrs)) |dark| {
                        if (image) |seen| if (seen.dark != dark and util.trim(out.items[seen.end..]).len == 0) {
                            image = null;
                            if (dark) {
                                i = end;
                                continue;
                            }
                            out.items.len = seen.start;
                        };
                        const start = out.items.len;
                        try out.appendSlice(self.alloc, try self.imageText(tag.attrs));
                        image = .{ .dark = dark, .start = start, .end = out.items.len };
                        i = end;
                        continue;
                    }
                }
                const piece = try self.component(tag.name, tag.attrs, inner, src[i..end]);
                if (piece.block) try self.place(&out, piece.text, list_col) else try out.appendSlice(self.alloc, piece.text);
                i = end;
                continue;
            }
            try out.append(self.alloc, c);
            line_start = c == '\n';
            i += 1;
        }
        return out.items;
    }

    /// Appends a block, indented to stay inside the list item it was written in.
    fn place(self: *Exporter, out: *std.ArrayList(u8), text: []const u8, list_col: usize) Error!void {
        const start = if (std.mem.findScalarLast(u8, out.items, '\n')) |n| n + 1 else 0;
        const before = out.items[start..];
        const blank = util.trim(before).len == 0;
        const indent = if (!blank or markdown.indentOf(before) >= list_col) list_col else 0;
        if (blank) out.items.len = start;
        if (text.len == 0) return;
        const bare_marker = if (markdown.listMarker(before)) |marker| util.trim(marker.content).len == 0 else false;
        if (!bare_marker and out.items.len > 0) {
            if (!blank) try out.append(self.alloc, '\n');
            if (!util.ends(out.items, "\n\n")) try out.append(self.alloc, '\n');
        }
        var lines = std.mem.splitScalar(u8, text, '\n');
        var first = true;
        while (lines.next()) |item| {
            if (item.len > 0 and !(first and bare_marker)) try out.appendNTimes(self.alloc, ' ', indent);
            first = false;
            try out.appendSlice(self.alloc, item);
            try out.append(self.alloc, '\n');
        }
        try out.append(self.alloc, '\n');
    }

    fn component(self: *Exporter, name: []const u8, attrs: []const Attr, inner: []const u8, raw: []const u8) Error!Piece {
        const kind = markdown.classify(name);
        return switch (kind) {
            .note, .info => self.alert("NOTE", attrs, inner),
            .tip, .check => self.alert("TIP", attrs, inner),
            .warning => self.alert("WARNING", attrs, inner),
            .danger => self.alert("CAUTION", attrs, inner),
            .card => .{ .text = try self.card(attrs, inner) },
            .accordion => .{ .text = try self.quoted("accordion", try self.line(get(attrs, "title")), &.{ try self.line(get(attrs, "description")), try self.body(inner) }) },
            .tab => .{ .text = try self.quoted("tab", try self.line(get(attrs, "title")), &.{try self.body(inner)}) },
            .steps => .{ .text = try self.steps(attrs, inner) },
            .step => .{ .text = try self.step(attrs, inner, 1, "p") },
            .param_field, .response_field, .property => .{ .text = try self.field(attrs, inner) },
            .tooltip => .{ .text = try self.tooltip(attrs, inner), .block = false },
            .badge => .{ .text = try self.line(inner), .block = false },
            .icon => .{ .text = "", .block = false },
            .frame => .{ .text = try self.stack(&.{ try self.line(get(attrs, "hint")), try self.body(inner), try self.line(markdown.attr(attrs, "caption") orelse get(attrs, "description")) }) },
            .update => .{ .text = try self.stack(&.{ try bold(self, get(attrs, "label")), try self.line(get(attrs, "description")), try self.body(inner) }) },
            .tile => .{ .text = try self.stack(&.{ try self.heading(markdown.attr(attrs, "title") orelse get(attrs, "aria-label"), get(attrs, "href")), try self.line(get(attrs, "description")), try self.body(inner) }) },
            .prompt => .{ .text = try self.stack(&.{ try self.line(get(attrs, "description")), try markdown.dedent(self.alloc, inner) }) },
            .color_item => .{ .text = try self.color(attrs) },
            .color => if (util.trim(inner).len > 0) .{ .text = try self.body(inner) } else .{ .text = try self.color(attrs) },
            .visibility => .{ .text = if (markdown.visibleInMarkdown(attrs)) try self.body(inner) else "" },
            .snippet => .{ .text = try self.snippet(attrs, raw) },
            .code_block => .{ .text = try self.codeBlock(attrs, inner) },
            .mermaid => .{ .text = try self.fence("mermaid", util.trim(markdown.attr(attrs, "chart") orelse inner)) },
            .tree => .{ .text = if (std.mem.find(u8, inner, "<Tree.") != null) try self.tree(inner) else try self.body(inner) },
            .tree_folder, .tree_file => .{ .text = try self.tree(raw) },
            .quote => .{ .text = try self.quote(attrs, inner) },
            .table => .{ .text = if (std.mem.find(u8, inner, "<Table.") != null) try self.table(inner, "Table.Row", &.{ "Table.HeaderCell", "Table.RowHeader", "Table.Cell" }) else try self.body(inner) },
            // They need a script to be of use, so they leave nothing behind.
            .api_playground, .popup => .{ .text = "" },
            .popup_trigger => .{ .text = "", .block = false },
            .html => self.html(name, attrs, inner),
            else => .{ .text = try self.generic(attrs, inner) },
        };
    }

    /// Any component without a Markdown form of its own keeps its text.
    fn generic(self: *Exporter, attrs: []const Attr, inner: []const u8) Error![]const u8 {
        return self.stack(&.{ try self.heading(get(attrs, "title"), get(attrs, "href")), try self.line(get(attrs, "description")), try self.body(inner) });
    }

    /// Joins the parts that are not empty with a blank line.
    fn stack(self: *Exporter, parts: []const []const u8) Error![]const u8 {
        var out: std.ArrayList(u8) = .empty;
        for (parts) |part| {
            if (util.trim(part).len == 0) continue;
            if (out.items.len > 0) try out.appendSlice(self.alloc, "\n\n");
            try out.appendSlice(self.alloc, part);
        }
        return out.items;
    }

    fn bold(self: *Exporter, src: []const u8) Error![]const u8 {
        const text = try self.line(src);
        return if (text.len == 0) "" else self.fmt("**{s}**", .{text});
    }

    /// A title: a link when there is somewhere to go, bold otherwise.
    fn heading(self: *Exporter, title: []const u8, href: []const u8) Error![]const u8 {
        if (href.len == 0) return self.bold(title);
        const text = try self.line(title);
        return if (text.len == 0) "" else self.fmt("[{s}]({s})", .{ text, href });
    }

    fn quoteLines(self: *Exporter, text: []const u8) Error![]const u8 {
        var out: std.ArrayList(u8) = .empty;
        var lines = std.mem.splitScalar(u8, text, '\n');
        while (lines.next()) |item| {
            if (out.items.len > 0) try out.append(self.alloc, '\n');
            try out.appendSlice(self.alloc, if (item.len > 0) "> " else ">");
            try out.appendSlice(self.alloc, item);
        }
        return out.items;
    }

    fn alert(self: *Exporter, name: []const u8, attrs: []const Attr, inner: []const u8) Error!Piece {
        return .{ .text = try self.quoteLines(try self.stack(&.{ try self.fmt("[!{s}]", .{name}), try self.bold(get(attrs, "title")), try self.body(inner) })) };
    }

    fn quoted(self: *Exporter, label: []const u8, title: []const u8, parts: []const []const u8) Error![]const u8 {
        const first = if (title.len > 0) try self.fmt("[{s}] {s}", .{ label, title }) else try self.fmt("[{s}]", .{label});
        return self.quoteLines(try self.stack(&.{ first, try self.stack(parts) }));
    }

    fn card(self: *Exporter, attrs: []const Attr, inner: []const u8) Error![]const u8 {
        const title = try self.line(get(attrs, "title"));
        const href = get(attrs, "href");
        if (title.len > 0) return self.quoted("card", if (href.len > 0) try self.fmt("[{s}]({s})", .{ title, href }) else title, &.{try self.body(inner)});
        return self.quoted("card", "", &.{ try self.body(inner), if (href.len > 0) try self.fmt("[Open]({s})", .{href}) else "" });
    }

    fn steps(self: *Exporter, attrs: []const Attr, inner: []const u8) Error![]const u8 {
        var out: std.ArrayList([]const u8) = .empty;
        const size = markdown.attr(attrs, "titleSize") orelse "p";
        var n = std.fmt.parseInt(usize, get(attrs, "start"), 10) catch 1;
        for (try markdown.splitPieces(self.alloc, inner)) |piece| switch (piece) {
            .tag => |tag| if (markdown.classify(tag.name) == .step) {
                try out.append(self.alloc, try self.step(tag.attrs, tag.inner, n, size));
                n += 1;
            },
            .text => {},
        };
        // Steps without `Step` children are one step on the page; here the text is enough.
        if (out.items.len == 0) return self.body(inner);
        return self.stack(out.items);
    }

    fn step(self: *Exporter, attrs: []const Attr, inner: []const u8, position: usize, size: []const u8) Error![]const u8 {
        const n = std.fmt.parseInt(usize, get(attrs, "stepNumber"), 10) catch position;
        const title = try self.line(get(attrs, "title"));
        const chosen = markdown.attr(attrs, "titleSize") orelse size;
        const level: usize = if (chosen.len == 2 and chosen[0] == 'h' and chosen[1] >= '2' and chosen[1] <= '4') chosen[1] - '0' else 0;
        const first = if (title.len == 0) try self.fmt("**{d}.**", .{n}) else if (level > 0) try self.fmt("{s} {d}. {s}", .{ "####"[0..level], n, title }) else try self.fmt("**{d}. {s}**", .{ n, title });
        return self.stack(&.{ first, try self.line(get(attrs, "description")), try self.body(inner) });
    }

    fn field(self: *Exporter, attrs: []const Attr, inner: []const u8) Error![]const u8 {
        var name = get(attrs, "name");
        for ([_][]const u8{ "path", "query", "body", "header" }) |key| {
            const value = get(attrs, key);
            if (value.len > 0) name = value;
        }
        var head: std.ArrayList(u8) = .empty;
        try head.print(self.alloc, "**{s}**", .{name});
        const kind = get(attrs, "type");
        if (kind.len > 0) try head.print(self.alloc, " `{s}`", .{kind});
        if (markdown.flagged(attrs, "required")) try head.appendSlice(self.alloc, " *required*");
        if (markdown.flagged(attrs, "deprecated")) try head.appendSlice(self.alloc, " *deprecated*");
        if (markdown.attr(attrs, "default")) |value| try head.print(self.alloc, " (default: {s})", .{value});
        return self.stack(&.{ head.items, try self.body(inner) });
    }

    fn tooltip(self: *Exporter, attrs: []const Attr, inner: []const u8) Error![]const u8 {
        const text = try self.line(inner);
        const tip = try self.line(markdown.attr(attrs, "tip") orelse get(attrs, "description"));
        return if (tip.len == 0) text else self.fmt("{s} ({s})", .{ text, tip });
    }

    fn color(self: *Exporter, attrs: []const Attr) Error![]const u8 {
        const name = try self.bold(get(attrs, "name"));
        const value = markdown.attr(attrs, "value") orelse get(attrs, "hex");
        const light = markdown.objectField(value, "light");
        const dark = markdown.objectField(value, "dark");
        const text = if (light != null and dark != null)
            try self.fmt("`{s}` (light) `{s}` (dark)", .{ light.?, dark.? })
        else
            try self.fmt("`{s}`", .{light orelse dark orelse value});
        return if (name.len > 0) self.fmt("{s} {s}", .{ name, text }) else text;
    }

    fn quote(self: *Exporter, attrs: []const Attr, inner: []const u8) Error![]const u8 {
        const author = try self.line(get(attrs, "author"));
        return self.quoteLines(try self.stack(&.{ try self.body(inner), if (author.len > 0) try self.fmt("— {s}", .{author}) else "" }));
    }

    fn snippet(self: *Exporter, attrs: []const Attr, raw: []const u8) Error![]const u8 {
        const file = markdown.normalizeSnippet(get(attrs, "file"));
        if (self.depth > 8) return "";
        for (self.options.snippets) |item| if (util.eql(markdown.normalizeSnippet(item.path), file)) {
            self.depth += 1;
            defer self.depth -= 1;
            return self.body(try markdown.preprocess(self.alloc, item.body, self.options.variables));
        };
        return raw;
    }

    fn codeBlock(self: *Exporter, attrs: []const Attr, inner: []const u8) Error![]const u8 {
        const lang = markdown.attr(attrs, "language") orelse get(attrs, "lang");
        const title = markdown.attr(attrs, "filename") orelse get(attrs, "title");
        return self.fence(if (title.len > 0) try self.fmt("{s} {s}", .{ lang, title }) else lang, try markdown.codeText(self.alloc, inner));
    }

    /// Uses a longer fence than any run of backticks inside.
    fn fence(self: *Exporter, info: []const u8, code: []const u8) Error![]const u8 {
        var longest: usize = 2;
        var run: usize = 0;
        for (code) |c| {
            run = if (c == '`') run + 1 else 0;
            longest = @max(longest, run);
        }
        const mark = try self.alloc.alloc(u8, longest + 1);
        @memset(mark, '`');
        return self.fmt("{s}{s}\n{s}\n{s}", .{ mark, info, code, mark });
    }

    /// `Tree.Folder` and `Tree.File` as the nested list `Tree` also accepts.
    fn tree(self: *Exporter, inner: []const u8) Error![]const u8 {
        var out: std.ArrayList(u8) = .empty;
        for (try markdown.splitPieces(self.alloc, inner)) |piece| switch (piece) {
            .text => {},
            .tag => |tag| {
                const kind = markdown.classify(tag.name);
                if (kind != .tree_folder and kind != .tree_file) continue;
                if (out.items.len > 0) try out.append(self.alloc, '\n');
                try out.print(self.alloc, "- {s}{s}", .{ get(tag.attrs, "name"), if (kind == .tree_folder) "/" else "" });
                if (kind == .tree_file) continue;
                const children = try self.tree(tag.inner);
                if (children.len == 0) continue;
                var lines = std.mem.splitScalar(u8, children, '\n');
                while (lines.next()) |item| try out.print(self.alloc, "\n  {s}", .{item});
            },
        };
        return out.items;
    }

    /// A Markdown table from row and cell tags. The first row is the header.
    fn table(self: *Exporter, inner: []const u8, row_tag: []const u8, cell_tags: []const []const u8) Error![]const u8 {
        var out: std.ArrayList(u8) = .empty;
        var at: usize = 0;
        var first = true;
        while (try self.nextTag(inner, &at, &.{row_tag})) |row| {
            var cell_at: usize = 0;
            var rule: std.ArrayList(u8) = .empty;
            try out.appendSlice(self.alloc, if (first) "|" else "\n|");
            while (try self.nextTag(row.inner, &cell_at, cell_tags)) |cell| {
                const text = try self.line(cell.inner);
                try out.append(self.alloc, ' ');
                for (text, 0..) |c, n| {
                    if (c == '|' and (n == 0 or text[n - 1] != '\\')) try out.append(self.alloc, '\\');
                    try out.append(self.alloc, c);
                }
                try out.appendSlice(self.alloc, " |");
                const side = get(cell.attrs, "align");
                try rule.appendSlice(self.alloc, if (util.eql(side, "center")) " :-: |" else if (util.eql(side, "end") or util.eql(side, "right")) " -: |" else " - |");
            }
            if (first) try out.print(self.alloc, "\n|{s}", .{rule.items});
            first = false;
        }
        return out.items;
    }

    /// The next of the named tags at or after `at`, wherever it is nested.
    fn nextTag(self: *Exporter, src: []const u8, at: *usize, names: []const []const u8) Error!?markdown.OpenTagAndInner {
        while (std.mem.findScalarPos(u8, src, at.*, '<')) |start| {
            at.* = start + 1;
            const tag = (try markdown.parseOpenTag(self.alloc, src[start..])) orelse continue;
            if (!markdown.oneOfNames(tag.name, names)) continue;
            const from = start + tag.after;
            at.* = from;
            if (tag.self_close) return .{ .name = tag.name, .attrs = tag.attrs, .inner = "" };
            const close = markdown.findClose(src[from..], tag.name) orelse continue;
            at.* = from + close.after;
            return .{ .name = tag.name, .attrs = tag.attrs, .inner = src[from..][0..close.inner_end] };
        }
        return null;
    }

    fn imageText(self: *Exporter, attrs: []const Attr) Error![]const u8 {
        return self.fmt("![{s}]({s})", .{ get(attrs, "alt"), get(attrs, "src") });
    }

    fn html(self: *Exporter, name: []const u8, attrs: []const Attr, inner: []const u8) Error!Piece {
        if (util.eql(name, "br")) return .{ .text = "  \n", .block = false };
        if (util.eql(name, "hr")) return .{ .text = "---" };
        if (util.eql(name, "img")) return .{ .text = try self.imageText(attrs), .block = false };
        if (util.eql(name, "a")) return self.anchor(attrs, inner);
        if (util.eql(name, "code")) return .{ .text = try self.fmt("`{s}`", .{util.trim(inner)}), .block = false };
        if (util.eql(name, "strong") or util.eql(name, "b")) return .{ .text = try self.wrap("**", inner), .block = false };
        if (util.eql(name, "em") or util.eql(name, "i")) return .{ .text = try self.wrap("*", inner), .block = false };
        if (util.eql(name, "del") or util.eql(name, "s")) return .{ .text = try self.wrap("~~", inner), .block = false };
        // Markdown has no form for these.
        if (markdown.oneOfNames(name, &.{ "kbd", "sub", "sup" })) return .{ .text = try self.fmt("<{s}>{s}</{s}>", .{ name, try self.convert(inner), name }), .block = false };
        if (markdown.isPhrasing(name)) return .{ .text = try self.convert(inner), .block = false };
        if (name.len == 2 and name[0] == 'h' and name[1] >= '1' and name[1] <= '6') return .{ .text = try self.fmt("{s} {s}", .{ "######"[0 .. name[1] - '0'], try self.line(inner) }) };
        if (markdown.oneOfNames(name, &.{ "script", "style", "svg", "input", "meta", "link", "source", "col", "area", "base" })) return .{ .text = "", .block = false };
        if (util.eql(name, "pre")) return .{ .text = try self.pre(inner) };
        if (util.eql(name, "blockquote")) return .{ .text = try self.quoteLines(try self.body(inner)) };
        if (util.eql(name, "summary")) return .{ .text = try self.bold(inner) };
        if (util.eql(name, "ul") or util.eql(name, "ol")) return .{ .text = try self.list(inner, util.eql(name, "ol")) };
        if (util.eql(name, "table")) return .{ .text = try self.table(inner, "tr", &.{ "th", "td" }) };
        if (markdown.oneOfNames(name, &.{ "iframe", "video", "audio" })) return .{ .text = try self.media(name, attrs, inner) };
        return .{ .text = try self.body(inner) };
    }

    fn wrap(self: *Exporter, mark: []const u8, inner: []const u8) Error![]const u8 {
        const text = try self.line(inner);
        return if (text.len == 0) "" else self.fmt("{s}{s}{s}", .{ mark, text, mark });
    }

    fn anchor(self: *Exporter, attrs: []const Attr, inner: []const u8) Error!Piece {
        const href = get(attrs, "href");
        const text = try self.body(inner);
        if (href.len == 0) return .{ .text = text, .block = false };
        const label = markdown.attr(attrs, "aria-label") orelse markdown.attr(attrs, "title") orelse "Open";
        if (std.mem.find(u8, text, "\n\n") != null) return .{ .text = try self.fmt("{s}\n\n[{s}]({s})", .{ text, label, href }) };
        // The link moves onto a heading it was wrapped around.
        const hashes = std.mem.findNone(u8, text, "#") orelse 0;
        if (hashes > 0 and hashes <= 6 and text[hashes] == ' ') return .{ .text = try self.fmt("{s} [{s}]({s})", .{ text[0..hashes], util.trim(text[hashes..]), href }) };
        return .{ .text = try self.fmt("[{s}]({s})", .{ if (text.len > 0) text else label, href }), .block = false };
    }

    fn pre(self: *Exporter, inner: []const u8) Error![]const u8 {
        var at: usize = 0;
        const code = if (try self.nextTag(inner, &at, &.{"code"})) |tag| tag.inner else inner;
        return self.fence("", std.mem.trim(u8, code, "\r\n"));
    }

    fn list(self: *Exporter, inner: []const u8, ordered: bool) Error![]const u8 {
        var out: std.ArrayList(u8) = .empty;
        var at: usize = 0;
        var n: usize = 1;
        while (try self.nextTag(inner, &at, &.{"li"})) |item| : (n += 1) {
            if (out.items.len > 0) try out.append(self.alloc, '\n');
            const marker = if (ordered) try self.fmt("{d}. ", .{n}) else "- ";
            var lines = std.mem.splitScalar(u8, try self.body(item.inner), '\n');
            try out.print(self.alloc, "{s}{s}", .{ marker, lines.first() });
            while (lines.next()) |text| {
                try out.append(self.alloc, '\n');
                if (text.len > 0) try out.appendNTimes(self.alloc, ' ', marker.len);
                try out.appendSlice(self.alloc, text);
            }
        }
        return out.items;
    }

    /// Embeds and media files stay reachable as a link.
    fn media(self: *Exporter, name: []const u8, attrs: []const Attr, inner: []const u8) Error![]const u8 {
        var src = get(attrs, "src");
        var at: usize = 0;
        if (src.len == 0) if (try self.nextTag(inner, &at, &.{"source"})) |source| {
            src = get(source.attrs, "src");
        };
        if (src.len == 0) return "";
        const fallback: []const u8 = if (util.eql(name, "iframe")) "Open" else if (util.eql(name, "video")) "Video" else "Audio";
        return self.fmt("[{s}]({s})", .{ markdown.attr(attrs, "title") orelse markdown.attr(attrs, "aria-label") orelse fallback, src });
    }
};

fn get(attrs: []const Attr, name: []const u8) []const u8 {
    return markdown.attr(attrs, name) orelse "";
}

/// True for a dark-only image, false for a light-only one, null for the rest.
fn imageTheme(attrs: []const Attr) ?bool {
    if (markdown.hasClass(attrs, "dark:hidden")) return false;
    if (!markdown.hasClass(attrs, "hidden")) return null;
    for ([_][]const u8{ "dark:block", "dark:inline", "dark:inline-block", "dark:flex", "dark:grid" }) |class| if (markdown.hasClass(attrs, class)) return true;
    return null;
}

/// The end of the fence that opens at `start`, with its closing line.
fn fenceEnd(src: []const u8, start: usize) usize {
    const open = markdown.fenceAt(markdown.lineSlice(src, start)).?;
    var i = markdown.nextLine(src, start);
    while (i < src.len) {
        const text = markdown.lineSlice(src, i);
        i = markdown.nextLine(src, i);
        if (markdown.fenceAt(text)) |close| if (close.mark == open.mark and close.len >= open.len and close.info.len == 0) break;
    }
    return i;
}

/// The end of a code span, or of the backticks when nothing closes them.
fn codeEnd(src: []const u8, start: usize) usize {
    const ticks = std.mem.findNonePos(u8, src, start, "`") orelse return src.len;
    const close = std.mem.findPos(u8, src, ticks, src[start..ticks]) orelse return ticks;
    // A span does not reach into the next paragraph.
    if (std.mem.find(u8, src[ticks..close], "\n\n") != null) return ticks;
    return close + (ticks - start);
}

/// Trims, and leaves one blank line where conversion left several.
fn tidy(alloc: std.mem.Allocator, src: []const u8) Error![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    var blank = true;
    while (i < src.len) {
        const text = markdown.lineSlice(src, i);
        if (markdown.fenceAt(text) != null) {
            const end = fenceEnd(src, i);
            try out.appendSlice(alloc, src[i..end]);
            if (!util.ends(out.items, "\n")) try out.append(alloc, '\n');
            i = end;
            blank = false;
            continue;
        }
        i = markdown.nextLine(src, i);
        const empty = util.trim(text).len == 0;
        if (empty and blank) continue;
        blank = empty;
        if (!empty) try out.appendSlice(alloc, text);
        try out.append(alloc, '\n');
    }
    return std.mem.trimEnd(u8, out.items, " \t\r\n");
}

/// Points links between pages at their Markdown versions, so a reader that
/// follows one keeps reading Markdown. `isPage` answers for a path without its
/// query and hash. Code and other links stay as written.
pub fn linkPages(alloc: std.mem.Allocator, src: []const u8, context: anytype) Error![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    var line_start = true;
    while (i < src.len) {
        if (line_start) {
            line_start = false;
            // A fence can sit in a quote, where every line starts with `>`.
            const text = markdown.lineSlice(src, i);
            const lead = std.mem.findNone(u8, text, "> ") orelse text.len;
            if (markdown.fenceAt(text[lead..])) |open| {
                var end = markdown.nextLine(src, i);
                while (end < src.len) {
                    const next = markdown.lineSlice(src, end);
                    end = markdown.nextLine(src, end);
                    const from = std.mem.findNone(u8, next, "> ") orelse next.len;
                    if (markdown.fenceAt(next[from..])) |close| if (close.mark == open.mark and close.len >= open.len and close.info.len == 0) break;
                }
                try out.appendSlice(alloc, src[i..end]);
                i = end;
                line_start = true;
                continue;
            }
        }
        if (src[i] == '`') {
            const end = codeEnd(src, i);
            try out.appendSlice(alloc, src[i..end]);
            i = end;
            continue;
        }
        if (util.starts(src[i..], "](/")) {
            const from = i + 2;
            const end = std.mem.findAnyPos(u8, src, from, ") \n") orelse src.len;
            const href = src[from..end];
            const cut = std.mem.findAny(u8, href, "?#") orelse href.len;
            try out.appendSlice(alloc, "](");
            if (try context.markdownFor(href[0..cut])) |path| try out.appendSlice(alloc, path) else try out.appendSlice(alloc, href[0..cut]);
            try out.appendSlice(alloc, href[cut..]);
            i = end;
            continue;
        }
        try out.append(alloc, src[i]);
        line_start = src[i] == '\n';
        i += 1;
    }
    return out.items;
}

fn expectExport(src: []const u8, want: []const u8) !void {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    try std.testing.expectEqualStrings(want, try toMarkdown(arena.allocator(), src, .{
        .snippets = &.{.{ .path = "snippets/a.mdx", .body = "From {{app}}.\n\n<Tip>Go.</Tip>" }},
        .variables = &.{.{ .name = "app", .value = "Acme" }},
    }));
}

test "components become Markdown" {
    const cases = [_][2][]const u8{
        .{ "<Note>Read **this**.</Note>", "> [!NOTE]\n>\n> Read **this**." },
        .{ "<Check title=\"Done\">Yes.</Check>\n<Danger>No.</Danger>", "> [!TIP]\n>\n> **Done**\n>\n> Yes.\n\n> [!CAUTION]\n>\n> No." },
        .{ "<Columns cols={2}>\n  <Card title=\"Start\" icon=\"rocket\" href=\"/start\">\n    Ship it.\n  </Card>\n  <Card href=\"/more\">More.</Card>\n</Columns>", "> [card] [Start](/start)\n>\n> Ship it.\n\n> [card]\n>\n> More.\n>\n> [Open](/more)" },
        .{ "<Accordion title=\"Why\" description=\"Short\">\n  Because.\n</Accordion>", "> [accordion] Why\n>\n> Short\n>\n> Because." },
        .{ "<Tabs>\n  <Tab title=\"npm\">\n    ```sh\n    npm i\n    ```\n  </Tab>\n  <Tab title=\"pnpm\">Add.</Tab>\n</Tabs>", "> [tab] npm\n>\n> ```sh\n> npm i\n> ```\n\n> [tab] pnpm\n>\n> Add." },
        .{ "<Steps>\n  <Step title=\"Install\">Run.</Step>\n  <Step title=\"Use\" stepNumber={5} titleSize=\"h3\" />\n  <Step title=\"End\" />\n</Steps>", "**1. Install**\n\nRun.\n\n### 5. Use\n\n**3. End**" },
        .{ "<ParamField path=\"id\" type=\"string\" required default=\"x\">The id.</ParamField>", "**id** `string` *required* (default: x)\n\nThe id." },
        .{ "<ResponseField name=\"user\" type=\"User\" deprecated>\n  <Expandable title=\"properties\">\n    <ResponseField name=\"mail\" />\n  </Expandable>\n</ResponseField>", "**user** `User` *deprecated*\n\n**properties**\n\n**mail**" },
        .{ "A <Tooltip tip={<>Run <code>mint dev</code></>}>preview</Tooltip> here <Icon icon=\"x\" />.", "A preview (Run `mint dev`) here ." },
        .{ "<Frame caption=\"The *home* page\">\n  <img src=\"/a.png\" alt=\"Home\" />\n</Frame>", "![Home](/a.png)\n\nThe *home* page" },
        .{ "<Update label=\"May 2026\" description=\"v1\" tags={[\"A\"]}>\n  ## New\n</Update>", "**May 2026**\n\nv1\n\n## New" },
        .{ "<Tile href=\"/x\" aria-label=\"Label\">Text</Tile>", "[Label](/x)\n\nText" },
        .{ "<Prompt description=\"Ask\">\n  Line <b>one</b>.\n</Prompt>", "Ask\n\nLine <b>one</b>." },
        .{ "<Color variant=\"table\"><Color.Row title=\"Brand\"><Color.Item name=\"a\" value=\"#fff\" /><Color.Item name=\"b\" value={{ light: \"#eee\", dark: \"#111\" }} /></Color.Row></Color>", "**Brand**\n\n**a** `#fff`\n\n**b** `#eee` (light) `#111` (dark)" },
        .{ "<Tree>\n  <Tree.Folder name=\"src\">\n    <Tree.File name=\"a.zig\" />\n  </Tree.Folder>\n  <Tree.File name=\"b\" />\n</Tree>", "- src/\n  - a.zig\n- b" },
        .{ "<Table><Table.Header><Table.Row><Table.HeaderCell>A</Table.HeaderCell><Table.HeaderCell align=\"end\">B</Table.HeaderCell></Table.Row></Table.Header><Table.Body><Table.Row><Table.RowHeader>1</Table.RowHeader><Table.Cell>x|y</Table.Cell></Table.Row></Table.Body></Table>", "| A | B |\n| - | -: |\n| 1 | x\\|y |" },
        .{ "<Custom title=\"Name\" href=\"/n\" data={rows}>Text</Custom>\n\n<Chart data={rows} />", "[Name](/n)\n\nText" },
        .{ "<Snippet file=\"/snippets/a.mdx\" />\n\n<Snippet file=\"none.mdx\" />", "From Acme.\n\n> [!TIP]\n>\n> Go.\n\n<Snippet file=\"none.mdx\" />" },
        .{ "<ApiPlayground />Text", "Text" },
    };
    for (cases) |case| try expectExport(case[0], case[1]);
}

test "code and component source are handled as they should be" {
    try expectExport("```mdx\n<Note>As written</Note>\n\n\n{x}\n```\nUse `<Note>` and \\<b>.", "```mdx\n<Note>As written</Note>\n\n\n{x}\n```\nUse `<Note>` and \\<b>.");
    try expectExport("import A from \"/snippets/a\"\nexport const Counter = () => {\n  const [n] = useState(0)\n\n  return <b>{n}</b>\n}\n\nText", "Text");
    // A block inside a list item stays in the item.
    try expectExport("1. One\n\n   <Note>\n     In.\n   </Note>\n\n2. Two\n\n<Note>Out.</Note>", "1. One\n\n   > [!NOTE]\n   >\n   > In.\n\n2. Two\n\n> [!NOTE]\n>\n> Out.");
}

test "HTML becomes Markdown" {
    const cases = [_][2][]const u8{
        .{ "<div className=\"grid\">\n  <h2>Title</h2>\n  <p>Some <b>bold</b>, <em>soft</em> and <span>plain</span> text<br/>here</p>\n</div>", "## Title\n\nSome **bold**, *soft* and plain text  \nhere" },
        .{ "<a href=\"/x\"><h3>Go</h3></a>", "### [Go](/x)" },
        .{ "<a href=\"/x\" title=\"All\"><h3>Go</h3><p>Now</p></a>", "### Go\n\nNow\n\n[All](/x)" },
        .{ "<img className=\"block dark:hidden\" src=\"/l.png\" alt=\"L\" />\n<img className=\"hidden dark:block\" src=\"/d.png\" />", "![L](/l.png)" },
        .{ "<img className=\"hidden dark:block\" src=\"/d.png\" alt=\"D\" />", "![D](/d.png)" },
        .{ "<ul><li>One</li><li>Two <a href=\"/b\">b</a></li></ul>", "- One\n- Two [b](/b)" },
        .{ "<table><tr><th>A</th></tr><tr><td>1</td></tr></table>", "| A |\n| - |\n| 1 |" },
        .{ "<iframe src=\"https://e.test/v\" title=\"Tour\"></iframe>", "[Tour](https://e.test/v)" },
        .{ "Press <kbd>K</kbd> if a < b", "Press <kbd>K</kbd> if a < b" },
    };
    for (cases) |case| try expectExport(case[0], case[1]);
}

test "audience rules hold in Markdown" {
    const secret = "<Visibility for=\"humans\">no</Visibility><Visibility for=\"agents\">yes</Visibility>\n\n<Visibility for={{ groups: { excludes: [\"a\"] } }}>no</Visibility><Visibility for=\"signed-in\">no</Visibility><Visibility for={who}>no</Visibility>";
    try expectExport(secret, "yes");
    try expectExport("<Visibility for=\"signed-out\">Sign in.</Visibility>", "Sign in.");
    try expectExport("Open.\n\n<Visibility for=\"humans\">no", "Open.");
}

test "links between pages" {
    const Pages = struct {
        fn markdownFor(_: @This(), path: []const u8) Error!?[]const u8 {
            return if (util.eql(path, "/start")) "/start.md" else null;
        }
    };
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    try std.testing.expectEqualStrings(
        "[a](/start.md#x) [b](/b.png) `[c](/start)`\n> ```\n> [d](/start)\n> ```\n[e](/start.md)",
        try linkPages(arena.allocator(), "[a](/start#x) [b](/b.png) `[c](/start)`\n> ```\n> [d](/start)\n> ```\n[e](/start)", Pages{}),
    );
}
