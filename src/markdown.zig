const std = @import("std");
const util = @import("util.zig");
const icons = @import("icons.zig");
const highlight = @import("highlight.zig");

pub const Heading = struct {
    level: u8,
    id: []const u8,
    text: []const u8,
};

pub const Document = struct {
    html: []const u8,
    headings: []Heading,
    plain: []const u8,
    warnings: []const []const u8,

    pub fn deinit(self: *Document, gpa: std.mem.Allocator) void {
        gpa.free(self.html);
        gpa.free(self.plain);
        for (self.headings) |h| {
            gpa.free(h.id);
            gpa.free(h.text);
        }
        gpa.free(self.headings);
        for (self.warnings) |w| gpa.free(w);
        gpa.free(self.warnings);
    }
};

pub const Snippet = struct { path: []const u8, body: []const u8 };
pub const Variable = struct { name: []const u8, value: []const u8 };

pub const Options = struct {
    snippets: []const Snippet = &.{},
    variables: []const Variable = &.{},
};

pub const Meta = struct {
    title: ?[]const u8 = null,
    description: ?[]const u8 = null,
    icon: ?[]const u8 = null,
    sidebar_title: ?[]const u8 = null,
    mode: ?[]const u8 = null,
    last_updated: ?[]const u8 = null,
};

pub fn splitFrontmatter(src: []const u8) struct { meta: []const u8, body: []const u8 } {
    if (!util.starts(src, "---")) return .{ .meta = "", .body = src };
    const after: usize = if (src.len > 3 and src[3] == '\n') 4 else if (util.starts(src, "---\r\n")) 5 else return .{ .meta = "", .body = src };
    const rest = src[after..];
    if (std.mem.find(u8, rest, "\n---")) |at| {
        const line_end = at + 4;
        var body_at = line_end;
        if (body_at < rest.len and rest[body_at] == '\r') body_at += 1;
        if (body_at < rest.len and rest[body_at] == '\n') body_at += 1;
        return .{ .meta = rest[0..at], .body = rest[body_at..] };
    }
    return .{ .meta = "", .body = src };
}

pub fn parseFrontmatter(meta: []const u8) Meta {
    var out: Meta = .{};
    var it = std.mem.splitScalar(u8, meta, '\n');
    while (it.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t\r");
        if (line.len == 0 or line[0] == '#') continue;
        const colon = std.mem.findScalar(u8, line, ':') orelse continue;
        const key = util.trim(line[0..colon]);
        const value = unquote(util.trim(line[colon + 1 ..]));
        if (util.eql(key, "title")) out.title = value;
        if (util.eql(key, "description")) out.description = value;
        if (util.eql(key, "icon")) out.icon = value;
        if (util.eql(key, "sidebarTitle") or util.eql(key, "sidebar_title")) out.sidebar_title = value;
        if (util.eql(key, "mode")) out.mode = value;
        if (util.eql(key, "lastUpdatedDate")) out.last_updated = value;
    }
    return out;
}

fn unquote(s: []const u8) []const u8 {
    if (s.len >= 2) {
        const a = s[0];
        const b = s[s.len - 1];
        if ((a == '"' and b == '"') or (a == '\'' and b == '\'')) return s[1 .. s.len - 1];
    }
    return s;
}

pub fn render(gpa: std.mem.Allocator, source: []const u8, options: Options) !Document {
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const built = try renderAlloc(arena, source, options);
    var headings = try gpa.alloc(Heading, built.headings.len);
    errdefer gpa.free(headings);
    for (built.headings, 0..) |h, i| {
        headings[i] = .{
            .level = h.level,
            .id = try gpa.dupe(u8, h.id),
            .text = try gpa.dupe(u8, h.text),
        };
    }
    var warnings = try gpa.alloc([]const u8, built.warnings.len);
    errdefer gpa.free(warnings);
    for (built.warnings, 0..) |w, i| warnings[i] = try gpa.dupe(u8, w);
    return .{
        .html = try gpa.dupe(u8, built.html),
        .plain = try gpa.dupe(u8, built.plain),
        .headings = headings,
        .warnings = warnings,
    };
}

fn renderAlloc(arena: std.mem.Allocator, source: []const u8, options: Options) !Document {
    const prepared = try preprocess(arena, source, options.variables);
    var out: std.ArrayList(u8) = .empty;
    var plain: std.ArrayList(u8) = .empty;
    var headings: std.ArrayList(Heading) = .empty;
    var warnings: std.ArrayList([]const u8) = .empty;
    var ctx = Ctx{
        .alloc = arena,
        .out = &out,
        .plain = &plain,
        .headings = &headings,
        .warnings = &warnings,
        .ids = std.StringHashMap(u32).init(arena),
        .snippets = std.StringHashMap([]const u8).init(arena),
    };
    for (options.snippets) |snip| try ctx.snippets.put(normalizeSnippet(snip.path), snip.body);
    try renderBlocks(&ctx, prepared);
    return .{
        .html = out.items,
        .plain = plain.items,
        .headings = headings.items,
        .warnings = warnings.items,
    };
}

const Ctx = struct {
    alloc: std.mem.Allocator,
    out: *std.ArrayList(u8),
    plain: *std.ArrayList(u8),
    headings: *std.ArrayList(Heading),
    warnings: *std.ArrayList([]const u8),
    ids: std.StringHashMap(u32),
    snippets: std.StringHashMap([]const u8),
    seq: u32 = 0,
    snippet_depth: u8 = 0,

    fn w(self: *Ctx, s: []const u8) std.mem.Allocator.Error!void {
        try self.out.appendSlice(self.alloc, s);
    }
    fn f(self: *Ctx, comptime fmt: []const u8, args: anytype) std.mem.Allocator.Error!void {
        try self.out.print(self.alloc, fmt, args);
    }
    fn esc(self: *Ctx, s: []const u8) std.mem.Allocator.Error!void {
        try util.appendEscaped(self.out, self.alloc, s);
    }
    fn text(self: *Ctx, s: []const u8) std.mem.Allocator.Error!void {
        try self.plain.appendSlice(self.alloc, s);
    }
    fn warn(self: *Ctx, comptime fmt: []const u8, args: anytype) std.mem.Allocator.Error!void {
        try self.warnings.append(self.alloc, try std.fmt.allocPrint(self.alloc, fmt, args));
    }
    fn id(self: *Ctx, prefix: []const u8) ![]u8 {
        self.seq += 1;
        return std.fmt.allocPrint(self.alloc, "{s}-{d}", .{ prefix, self.seq });
    }
};

const Kind = enum {
    note,
    info,
    warning,
    check,
    danger,
    tip,
    card,
    columns,
    card_group,
    steps,
    step,
    tabs,
    tab,
    accordion,
    accordion_group,
    code_group,
    frame,
    expandable,
    update,
    badge,
    param_field,
    response_field,
    request_example,
    response_example,
    tooltip,
    tree,
    tree_folder,
    tree_file,
    color,
    color_item,
    color_row,
    tile,
    views,
    view,
    callout,
    property,
    mermaid,
    prompt,
    panel,
    snippet,
    icon,
    html,
    unknown,
};

fn classify(name: []const u8) Kind {
    if (util.eql(name, "Note")) return .note;
    if (util.eql(name, "Info")) return .info;
    if (util.eql(name, "Warning")) return .warning;
    if (util.eql(name, "Check")) return .check;
    if (util.eql(name, "Danger")) return .danger;
    if (util.eql(name, "Tip")) return .tip;
    if (util.eql(name, "Callout")) return .callout;
    if (util.eql(name, "Card")) return .card;
    if (util.eql(name, "Columns")) return .columns;
    if (util.eql(name, "CardGroup")) return .card_group;
    if (util.eql(name, "Steps")) return .steps;
    if (util.eql(name, "Step") or util.eql(name, "Steps.Item")) return .step;
    if (util.eql(name, "Tabs")) return .tabs;
    if (util.eql(name, "Tab") or util.eql(name, "Tabs.Item")) return .tab;
    if (util.eql(name, "Accordion")) return .accordion;
    if (util.eql(name, "AccordionGroup") or util.eql(name, "Accordion.Group")) return .accordion_group;
    if (util.eql(name, "CodeGroup")) return .code_group;
    if (util.eql(name, "Frame")) return .frame;
    if (util.eql(name, "Expandable")) return .expandable;
    if (util.eql(name, "Update")) return .update;
    if (util.eql(name, "Badge")) return .badge;
    if (util.eql(name, "ParamField")) return .param_field;
    if (util.eql(name, "ResponseField")) return .response_field;
    if (util.eql(name, "RequestExample")) return .request_example;
    if (util.eql(name, "ResponseExample")) return .response_example;
    if (util.eql(name, "Tooltip")) return .tooltip;
    if (util.eql(name, "Tree")) return .tree;
    if (util.eql(name, "Tree.Folder")) return .tree_folder;
    if (util.eql(name, "Tree.File")) return .tree_file;
    if (util.eql(name, "Color")) return .color;
    if (util.eql(name, "Color.Item") or util.eql(name, "ColorItem")) return .color_item;
    if (util.eql(name, "Color.Row") or util.eql(name, "ColorRow")) return .color_row;
    if (util.eql(name, "Tile")) return .tile;
    if (util.eql(name, "Views")) return .views;
    if (util.eql(name, "View")) return .view;
    if (util.eql(name, "Property")) return .property;
    if (util.eql(name, "Mermaid")) return .mermaid;
    if (util.eql(name, "Prompt")) return .prompt;
    if (util.eql(name, "Panel")) return .panel;
    if (util.eql(name, "Snippet")) return .snippet;
    if (util.eql(name, "Icon")) return .icon;
    if (name.len > 0 and std.ascii.isLower(name[0])) return .html;
    return .unknown;
}

fn isBlockKind(kind: Kind) bool {
    return switch (kind) {
        .badge, .icon, .tooltip, .html => false,
        else => true,
    };
}

const Attr = struct { name: []const u8, value: []const u8, flag: bool };

const OpenTag = struct {
    name: []const u8,
    attrs: []Attr,
    after: usize,
    self_close: bool,
};

fn parseOpenTag(alloc: std.mem.Allocator, src: []const u8) !?OpenTag {
    if (src.len < 2 or src[0] != '<') return null;
    if (src[1] == '/' or src[1] == '!' or src[1] == '?') return null;
    var i: usize = 1;
    const name_start = i;
    if (i >= src.len or !std.ascii.isAlphabetic(src[i])) return null;
    i += 1;
    while (i < src.len and (std.ascii.isAlphanumeric(src[i]) or src[i] == '.' or src[i] == '-' or src[i] == ':')) i += 1;
    const name = src[name_start..i];
    var attrs: std.ArrayList(Attr) = .empty;
    var self_close = false;
    while (i < src.len) {
        while (i < src.len and std.ascii.isWhitespace(src[i])) i += 1;
        if (i >= src.len) return null;
        if (src[i] == '>') {
            i += 1;
            break;
        }
        if (src[i] == '/' and i + 1 < src.len and src[i + 1] == '>') {
            self_close = true;
            i += 2;
            break;
        }
        const an_start = i;
        if (!(std.ascii.isAlphabetic(src[i]) or src[i] == '_' or src[i] == ':')) return null;
        i += 1;
        while (i < src.len and (std.ascii.isAlphanumeric(src[i]) or src[i] == '_' or src[i] == '-' or src[i] == ':' or src[i] == '.')) i += 1;
        const aname = src[an_start..i];
        while (i < src.len and (src[i] == ' ' or src[i] == '\t')) i += 1;
        if (i < src.len and src[i] == '=') {
            i += 1;
            while (i < src.len and (src[i] == ' ' or src[i] == '\t')) i += 1;
            if (i >= src.len) return null;
            if (src[i] == '"' or src[i] == '\'') {
                const q = src[i];
                i += 1;
                const vs = i;
                while (i < src.len and src[i] != q) i += 1;
                if (i >= src.len) return null;
                try attrs.append(alloc, .{ .name = aname, .value = src[vs..i], .flag = false });
                i += 1;
            } else if (src[i] == '{') {
                i += 1;
                const vs = i;
                var depth: usize = 1;
                while (i < src.len and depth > 0) : (i += 1) {
                    if (src[i] == '{') depth += 1;
                    if (src[i] == '}') depth -= 1;
                }
                if (depth != 0) return null;
                var value = util.trim(src[vs .. i - 1]);
                value = unquote(value);
                try attrs.append(alloc, .{ .name = aname, .value = value, .flag = false });
            } else {
                const vs = i;
                while (i < src.len and !std.ascii.isWhitespace(src[i]) and src[i] != '>' and src[i] != '/') i += 1;
                try attrs.append(alloc, .{ .name = aname, .value = src[vs..i], .flag = false });
            }
        } else {
            try attrs.append(alloc, .{ .name = aname, .value = "", .flag = true });
        }
    } else return null;
    return .{ .name = name, .attrs = attrs.items, .after = i, .self_close = self_close };
}

fn attr(attrs: []const Attr, name: []const u8) ?[]const u8 {
    for (attrs) |a| if (util.eql(a.name, name)) return a.value;
    return null;
}

fn flagged(attrs: []const Attr, name: []const u8) bool {
    for (attrs) |a| if (util.eql(a.name, name) and (a.flag or a.value.len == 0 or util.eql(a.value, "true"))) return true;
    return false;
}

fn lineEnd(src: []const u8, i: usize) usize {
    return std.mem.findScalarPos(u8, src, i, '\n') orelse src.len;
}

fn nextLine(src: []const u8, i: usize) usize {
    const end = lineEnd(src, i);
    return if (end < src.len) end + 1 else end;
}

fn lineSlice(src: []const u8, i: usize) []const u8 {
    var end = lineEnd(src, i);
    if (end > i and src[end - 1] == '\r') end -= 1;
    return src[i..end];
}

fn indentOf(line: []const u8) usize {
    var n: usize = 0;
    for (line) |c| {
        if (c == ' ') n += 1 else if (c == '\t') n += 2 else break;
    }
    return n;
}

fn skipBlank(src: []const u8, i: usize) usize {
    var j = i;
    while (j < src.len) {
        const line = lineSlice(src, j);
        if (util.trim(line).len != 0) return j;
        j = nextLine(src, j);
    }
    return j;
}

fn fenceAt(line: []const u8) ?struct { mark: u8, len: usize, info: []const u8 } {
    const trimmed = std.mem.trimStart(u8, line, " \t");
    if (trimmed.len < 3) return null;
    const mark = trimmed[0];
    if (mark != '`' and mark != '~') return null;
    var n: usize = 0;
    while (n < trimmed.len and trimmed[n] == mark) n += 1;
    if (n < 3) return null;
    return .{ .mark = mark, .len = n, .info = util.trim(trimmed[n..]) };
}

fn isHr(line: []const u8) bool {
    const t = util.trim(line);
    if (t.len < 3) return false;
    const c = t[0];
    if (c != '-' and c != '*' and c != '_') return false;
    for (t) |ch| if (ch != c and ch != ' ' and ch != '\t') return false;
    var n: usize = 0;
    for (t) |ch| if (ch == c) {
        n += 1;
    };
    return n >= 3;
}

fn listMarker(line: []const u8) ?struct { ordered: bool, task: ?bool, content: []const u8, content_col: usize } {
    const indent = indentOf(line);
    var i = indent;
    if (i >= line.len) return null;
    var ordered = false;
    if (line[i] == '-' or line[i] == '*' or line[i] == '+') {
        i += 1;
    } else if (std.ascii.isDigit(line[i])) {
        while (i < line.len and std.ascii.isDigit(line[i])) i += 1;
        if (i >= line.len or (line[i] != '.' and line[i] != ')')) return null;
        i += 1;
        ordered = true;
    } else return null;
    if (i >= line.len or (line[i] != ' ' and line[i] != '\t')) return null;
    i += 1;
    var content = line[i..];
    var task: ?bool = null;
    if (content.len >= 3 and content[0] == '[' and content[2] == ']' and (content[1] == ' ' or content[1] == 'x' or content[1] == 'X')) {
        task = content[1] != ' ';
        content = if (content.len > 3) util.trim(content[3..]) else "";
    }
    return .{ .ordered = ordered, .task = task, .content = content, .content_col = i };
}

fn isTableStart(src: []const u8, i: usize) bool {
    const line = lineSlice(src, i);
    if (std.mem.findScalar(u8, line, '|') == null) return false;
    const n = nextLine(src, i);
    if (n >= src.len) return false;
    return isSep(lineSlice(src, n));
}

fn isSep(line: []const u8) bool {
    const t = util.trim(line);
    if (std.mem.findScalar(u8, t, '-') == null) return false;
    for (t) |c| {
        if (c != '|' and c != '-' and c != ':' and c != ' ' and c != '\t') return false;
    }
    return true;
}

fn startsBlock(alloc: std.mem.Allocator, src: []const u8, i: usize) bool {
    if (i >= src.len) return true;
    const line = lineSlice(src, i);
    const trimmed = util.trim(line);
    if (trimmed.len == 0) return true;
    if (trimmed[0] == '#') return true;
    if (fenceAt(line) != null) return true;
    if (isHr(line)) return true;
    if (trimmed[0] == '>') return true;
    if (listMarker(line) != null) return true;
    if (isTableStart(src, i)) return true;
    if (util.starts(trimmed, "import ") or util.starts(trimmed, "export ")) return true;
    if (trimmed[0] == '<' and blockTag(alloc, trimmed)) return true;
    return false;
}

fn renderBlocks(ctx: *Ctx, src: []const u8) std.mem.Allocator.Error!void {
    var i: usize = 0;
    while (i < src.len) {
        i = skipBlank(src, i);
        if (i >= src.len) break;
        const line = lineSlice(src, i);
        const trimmed = util.trim(line);
        if (fenceAt(line) != null) {
            i = try renderFence(ctx, src, i);
        } else if (trimmed.len > 0 and trimmed[0] == '<' and blockTag(ctx.alloc, trimmed)) {
            i = try renderTagAt(ctx, src, i);
        } else if (trimmed.len > 0 and trimmed[0] == '#') {
            i = try renderHeading(ctx, src, i);
        } else if (isHr(line)) {
            try ctx.w("<hr>\n");
            i = nextLine(src, i);
        } else if (trimmed.len > 0 and trimmed[0] == '>') {
            i = try renderQuote(ctx, src, i);
        } else if (listMarker(line) != null) {
            i = try renderList(ctx, src, i);
        } else if (isTableStart(src, i)) {
            i = try renderTable(ctx, src, i);
        } else if (util.starts(trimmed, "import ") or util.starts(trimmed, "export ")) {
            i = nextLine(src, i);
        } else if (trimmed.len > 0 and trimmed[0] == '{' and !util.starts(trimmed, "{/*")) {
            try ctx.warn("skipped a JavaScript expression; OpenMint renders components, not MDX expressions", .{});
            i = nextLine(src, i);
        } else {
            i = try renderParagraph(ctx, src, i);
        }
    }
}

fn blockTag(alloc: std.mem.Allocator, trimmed: []const u8) bool {
    const tag = (parseOpenTag(alloc, trimmed) catch return false) orelse return false;
    const kind = classify(tag.name);
    if (kind == .html) return true;
    if (kind == .unknown) return tag.name.len > 0 and std.ascii.isUpper(tag.name[0]);
    return isBlockKind(kind);
}

fn renderHeading(ctx: *Ctx, src: []const u8, i: usize) std.mem.Allocator.Error!usize {
    const line = lineSlice(src, i);
    const trimmed = util.trim(line);
    var level: u8 = 0;
    while (level < trimmed.len and level < 6 and trimmed[level] == '#') level += 1;
    if (level == 0 or (level < trimmed.len and trimmed[level] != ' ' and trimmed[level] != '\t')) {
        return renderParagraph(ctx, src, i);
    }
    const text = util.trim(trimmed[level..]);
    const slug = try util.slugify(ctx.alloc, text);
    const seen = ctx.ids.get(slug) orelse 0;
    try ctx.ids.put(try ctx.alloc.dupe(u8, slug), seen + 1);
    const id = if (seen == 0) slug else try std.fmt.allocPrint(ctx.alloc, "{s}-{d}", .{ slug, seen + 1 });
    try ctx.headings.append(ctx.alloc, .{ .level = level, .id = id, .text = text });
    try ctx.f("<h{d} id=\"", .{level});
    try ctx.esc(id);
    try ctx.w("\">");
    try renderInline(ctx, text);
    try ctx.f("<a class=\"anchor\" href=\"#{s}\" aria-label=\"Link to this section\">#</a></h{d}>\n", .{ id, level });
    try ctx.text(text);
    try ctx.text("\n");
    return nextLine(src, i);
}

fn renderParagraph(ctx: *Ctx, src: []const u8, start: usize) std.mem.Allocator.Error!usize {
    var end = start;
    while (end < src.len) {
        if (end != start and startsBlock(ctx.alloc, src, end)) break;
        const line = lineSlice(src, end);
        if (end != start and util.trim(line).len == 0) break;
        end = nextLine(src, end);
    }
    var body: std.ArrayList(u8) = .empty;
    var i = start;
    var first = true;
    while (i < end) {
        const line = lineSlice(src, i);
        if (!first) {
            if (util.ends(std.mem.trimEnd(u8, lineSlice(src, if (i == 0) 0 else i - 1), " \t"), "  ") or util.ends(util.trim(lineSlice(src, previousLine(src, i))), "\\")) {
                try body.appendSlice(ctx.alloc, "\n");
            } else try body.append(ctx.alloc, ' ');
        }
        try body.appendSlice(ctx.alloc, util.trim(line));
        first = false;
        i = nextLine(src, i);
    }
    try ctx.w("<p>");
    try renderInline(ctx, body.items);
    try ctx.w("</p>\n");
    return end;
}

fn previousLine(src: []const u8, i: usize) usize {
    if (i == 0) return 0;
    var j = i - 1;
    if (j > 0 and src[j - 1] == '\r') j -= 1;
    while (j > 0 and src[j - 1] != '\n') j -= 1;
    return j;
}

fn renderQuote(ctx: *Ctx, src: []const u8, start: usize) std.mem.Allocator.Error!usize {
    var body: std.ArrayList(u8) = .empty;
    var i = start;
    while (i < src.len) {
        const line = lineSlice(src, i);
        const trimmed = util.trim(line);
        if (trimmed.len == 0) break;
        if (trimmed[0] != '>') break;
        var rest = trimmed[1..];
        if (rest.len > 0 and rest[0] == ' ') rest = rest[1..];
        try body.appendSlice(ctx.alloc, rest);
        try body.append(ctx.alloc, '\n');
        i = nextLine(src, i);
    }
    try ctx.w("<blockquote>\n");
    try renderBlocks(ctx, body.items);
    try ctx.w("</blockquote>\n");
    return i;
}

fn renderList(ctx: *Ctx, src: []const u8, start: usize) std.mem.Allocator.Error!usize {
    const first = listMarker(lineSlice(src, start)).?;
    const base = indentOf(lineSlice(src, start));
    try ctx.w(if (first.ordered) "<ol>\n" else "<ul>\n");
    var i = start;
    while (i < src.len) {
        if (util.trim(lineSlice(src, i)).len == 0) {
            const n = skipBlank(src, i);
            if (n >= src.len) break;
            const peek = lineSlice(src, n);
            if (indentOf(peek) != base or listMarker(peek) == null) break;
            i = n;
        }
        const line = lineSlice(src, i);
        if (indentOf(line) < base) break;
        const marker = listMarker(line) orelse break;
        if (indentOf(line) != base) break;
        if (marker.ordered != first.ordered) break;
        var item: std.ArrayList(u8) = .empty;
        try item.appendSlice(ctx.alloc, marker.content);
        try item.append(ctx.alloc, '\n');
        i = nextLine(src, i);
        while (i < src.len) {
            const cont = lineSlice(src, i);
            if (util.trim(cont).len == 0) {
                const n = skipBlank(src, i);
                if (n < src.len and indentOf(lineSlice(src, n)) > base) {
                    try item.append(ctx.alloc, '\n');
                    i = n;
                    continue;
                }
                break;
            }
            if (indentOf(cont) > base) {
                const dedent = @min(indentOf(cont), marker.content_col);
                const cut = if (dedent < cont.len) cont[dedent..] else "";
                try item.appendSlice(ctx.alloc, cut);
                try item.append(ctx.alloc, '\n');
                i = nextLine(src, i);
                continue;
            }
            if (indentOf(cont) == base and listMarker(cont) != null) break;
            break;
        }
        try ctx.w("<li");
        if (marker.task) |done| {
            try ctx.f(" class=\"task\"><input type=\"checkbox\" disabled{s}> ", .{if (done) " checked" else ""});
        } else try ctx.w(">");
        try renderBlocks(ctx, item.items);
        try ctx.w("</li>\n");
    }
    try ctx.w(if (first.ordered) "</ol>\n" else "</ul>\n");
    return i;
}

fn renderTable(ctx: *Ctx, src: []const u8, start: usize) std.mem.Allocator.Error!usize {
    const header = splitRow(ctx.alloc, lineSlice(src, start)) catch return start;
    const sep_line = lineSlice(src, nextLine(src, start));
    const seps = try splitRow(ctx.alloc, sep_line);
    try ctx.w("<div class=\"table-wrap\"><table>\n<thead><tr>");
    for (header, 0..) |cell, col| {
        const text_align = if (col < seps.len) alignment(seps[col]) else "";
        try ctx.w("<th");
        if (text_align.len > 0) try ctx.f(" style=\"text-align:{s}\"", .{text_align});
        try ctx.w(">");
        try renderInline(ctx, util.trim(cell));
        try ctx.w("</th>");
    }
    try ctx.w("</tr></thead>\n<tbody>\n");
    var i = nextLine(src, nextLine(src, start));
    while (i < src.len) {
        const line = lineSlice(src, i);
        if (util.trim(line).len == 0 or std.mem.findScalar(u8, line, '|') == null) break;
        const cells = try splitRow(ctx.alloc, line);
        try ctx.w("<tr>");
        for (cells, 0..) |cell, col| {
            const text_align = if (col < seps.len) alignment(seps[col]) else "";
            try ctx.w("<td");
            if (text_align.len > 0) try ctx.f(" style=\"text-align:{s}\"", .{text_align});
            try ctx.w(">");
            try renderInline(ctx, util.trim(cell));
            try ctx.w("</td>");
        }
        try ctx.w("</tr>\n");
        i = nextLine(src, i);
    }
    try ctx.w("</tbody></table></div>\n");
    return i;
}

fn alignment(cell: []const u8) []const u8 {
    const t = util.trim(cell);
    if (t.len == 0) return "";
    const left = t[0] == ':';
    const right = t[t.len - 1] == ':';
    if (left and right) return "center";
    if (right) return "right";
    return "";
}

fn splitRow(alloc: std.mem.Allocator, line: []const u8) ![][]const u8 {
    var t = util.trim(line);
    if (t.len > 0 and t[0] == '|') t = t[1..];
    if (t.len > 0 and t[t.len - 1] == '|') t = t[0 .. t.len - 1];
    var cells: std.ArrayList([]const u8) = .empty;
    var it = std.mem.splitScalar(u8, t, '|');
    while (it.next()) |cell| try cells.append(alloc, cell);
    return cells.items;
}

fn renderFence(ctx: *Ctx, src: []const u8, start: usize) std.mem.Allocator.Error!usize {
    const open = fenceAt(lineSlice(src, start)).?;
    var body: std.ArrayList(u8) = .empty;
    var i = nextLine(src, start);
    while (i < src.len) {
        const line = lineSlice(src, i);
        if (fenceAt(line)) |close| {
            if (close.mark == open.mark and close.len >= open.len and util.trim(close.info).len == 0 and util.trim(std.mem.trimStart(u8, line, " \t")).len == close.len) {
                i = nextLine(src, i);
                break;
            }
        }
        try body.appendSlice(ctx.alloc, line);
        try body.append(ctx.alloc, '\n');
        i = nextLine(src, i);
    }
    if (body.items.len > 0 and body.items[body.items.len - 1] == '\n') body.items.len -= 1;
    try writeCode(ctx, body.items, open.info);
    return i;
}

const FenceOpts = struct {
    lang: []const u8 = "",
    filename: []const u8 = "",
    lines: bool = false,
    wrap: bool = false,
    expandable: bool = false,
    highlight: []const u8 = "",
};

fn parseFenceInfo(info: []const u8) FenceOpts {
    var opts = FenceOpts{};
    var it = std.mem.tokenizeAny(u8, util.trim(info), " \t");
    while (it.next()) |token| {
        if (util.eql(token, "lines")) {
            opts.lines = true;
        } else if (util.eql(token, "wrap")) {
            opts.wrap = true;
        } else if (util.eql(token, "expandable")) {
            opts.expandable = true;
        } else if (util.starts(token, "highlight=")) {
            opts.highlight = std.mem.trim(u8, token["highlight=".len..], "{}");
        } else if (opts.lang.len == 0) {
            opts.lang = token;
        } else if (opts.filename.len == 0) {
            opts.filename = token;
        }
    }
    return opts;
}

fn lineHighlighted(spec: []const u8, line_no: usize) bool {
    var it = std.mem.tokenizeAny(u8, spec, ",");
    while (it.next()) |part| {
        const piece = util.trim(part);
        if (std.mem.findScalar(u8, piece, '-')) |dash| {
            const start = std.fmt.parseInt(usize, piece[0..dash], 10) catch continue;
            const end = std.fmt.parseInt(usize, piece[dash + 1 ..], 10) catch continue;
            if (line_no >= start and line_no <= end) return true;
        } else if (std.fmt.parseInt(usize, piece, 10)) |n| {
            if (n == line_no) return true;
        } else |_| {}
    }
    return false;
}

fn writeCode(ctx: *Ctx, code: []const u8, info: []const u8) std.mem.Allocator.Error!void {
    const opts = parseFenceInfo(info);
    if (util.eqlIgnore(opts.lang, "mermaid")) {
        try ctx.w("<pre class=\"mermaid\">");
        try ctx.esc(code);
        try ctx.w("</pre>\n");
        return;
    }
    const uid = try ctx.id("code");
    try ctx.w("<figure class=\"code");
    if (opts.wrap) try ctx.w(" is-wrap");
    if (opts.expandable) try ctx.w(" is-expandable");
    try ctx.w("\"><figcaption><span class=\"code-lang\">");
    try ctx.esc(if (opts.filename.len > 0) opts.filename else if (opts.lang.len > 0) opts.lang else "text");
    try ctx.f("</span><button type=\"button\" class=\"copy\" data-copy=\"{s}\">Copy</button></figcaption>", .{uid});
    try ctx.f("<pre id=\"{s}\" class=\"code-raw\" hidden>", .{uid});
    try ctx.esc(code);
    try ctx.w("</pre><pre class=\"code-view");
    if (opts.lines) try ctx.w(" has-lines");
    try ctx.w("\"><code>");
    var line_no: usize = 1;
    var rest = code;
    while (rest.len > 0 or line_no == 1) {
        const nl = std.mem.findScalar(u8, rest, '\n');
        const line = if (nl) |i| rest[0..i] else rest;
        const hl = lineHighlighted(opts.highlight, line_no);
        try ctx.w("<span class=\"code-line");
        if (hl) try ctx.w(" is-hl");
        try ctx.w("\">");
        if (opts.lines) try ctx.f("<span class=\"ln\">{d}</span>", .{line_no});
        try ctx.w(try highlight.highlight(ctx.alloc, line, opts.lang));
        try ctx.w("</span>\n");
        if (nl == null) break;
        rest = rest[nl.? + 1 ..];
        line_no += 1;
        if (rest.len == 0) break;
    }
    try ctx.w("</code></pre>");
    if (opts.expandable) try ctx.w("<button type=\"button\" class=\"code-expand\">Expand</button>");
    try ctx.w("</figure>\n");
}

fn renderTagAt(ctx: *Ctx, src: []const u8, line_at: usize) std.mem.Allocator.Error!usize {
    const col = std.mem.find(u8, src[line_at..], "<") orelse 0;
    const abs = line_at + col;
    const tag = (try parseOpenTag(ctx.alloc, src[abs..])) orelse {
        return renderParagraph(ctx, src, line_at);
    };
    const kind = classify(tag.name);
    if (tag.self_close or isVoid(tag.name)) {
        try renderComponent(ctx, kind, tag.name, tag.attrs, "");
        return abs + tag.after;
    }
    const inner_src = src[abs + tag.after ..];
    if (findClose(inner_src, tag.name)) |close| {
        const inner = inner_src[0..close.inner_end];
        try renderComponent(ctx, kind, tag.name, tag.attrs, inner);
        return abs + tag.after + close.after;
    }
    try ctx.warn("unclosed <{s}>", .{tag.name});
    return renderParagraph(ctx, src, line_at);
}

fn isVoid(name: []const u8) bool {
    const voids = [_][]const u8{ "br", "hr", "img", "input", "meta", "link", "source", "wbr", "col", "area", "base" };
    for (voids) |v| if (util.eql(name, v)) return true;
    return false;
}

const Close = struct { inner_end: usize, after: usize };

fn findClose(src: []const u8, name: []const u8) ?Close {
    var depth: usize = 1;
    var i: usize = 0;
    var line_start = true;
    var in_fence = false;
    var fence_mark: u8 = 0;
    var fence_len: usize = 0;
    while (i < src.len) {
        if (line_start) {
            const line = lineSlice(src, i);
            if (fenceAt(line)) |f| {
                const only = util.trim(std.mem.trimStart(u8, line, " \t"));
                const is_close = in_fence and f.mark == fence_mark and f.len >= fence_len and only.len == f.len;
                if (is_close) in_fence = false else if (!in_fence) {
                    in_fence = true;
                    fence_mark = f.mark;
                    fence_len = f.len;
                }
            }
        }
        if (!in_fence and src[i] == '<' and i + 1 < src.len) {
            if (src[i + 1] == '/') {
                if (nameFollows(src, i + 2, name)) {
                    depth -= 1;
                    if (depth == 0) {
                        const gt = std.mem.findScalarPos(u8, src, i, '>') orelse return null;
                        return .{ .inner_end = i, .after = gt + 1 - 0 };
                    }
                }
            } else if (nameFollows(src, i + 1, name)) {
                if (!opensSelfClose(src[i..])) depth += 1;
            }
        }
        line_start = src[i] == '\n';
        i += 1;
    }
    return null;
}

fn opensSelfClose(src: []const u8) bool {
    var quote: u8 = 0;
    var braces: usize = 0;
    var j: usize = 0;
    while (j < src.len) : (j += 1) {
        const c = src[j];
        if (quote != 0) {
            if (c == quote) quote = 0;
            continue;
        }
        if (c == '"' or c == '\'') {
            quote = c;
            continue;
        }
        if (c == '{') braces += 1;
        if (c == '}' and braces > 0) braces -= 1;
        if (braces > 0) continue;
        if (c == '/' and j + 1 < src.len and src[j + 1] == '>') return true;
        if (c == '>') return false;
    }
    return false;
}

fn nameFollows(src: []const u8, i: usize, name: []const u8) bool {
    if (i + name.len > src.len) return false;
    if (!util.eql(src[i .. i + name.len], name)) return false;
    if (i + name.len >= src.len) return true;
    const n = src[i + name.len];
    return !(std.ascii.isAlphanumeric(n) or n == '.' or n == '-' or n == ':');
}

const Piece = union(enum) {
    text: []const u8,
    tag: OpenTagAndInner,
};

const OpenTagAndInner = struct {
    name: []const u8,
    attrs: []Attr,
    inner: []const u8,
};

fn splitPieces(ctx: *Ctx, src: []const u8) std.mem.Allocator.Error![]Piece {
    var pieces: std.ArrayList(Piece) = .empty;
    var i: usize = 0;
    var text_start: usize = 0;
    while (i < src.len) {
        if (src[i] == '<') {
            if (parseOpenTag(ctx.alloc, src[i..]) catch null) |tag| {
                const kind = classify(tag.name);
                const interesting = kind != .html and kind != .unknown or (kind == .unknown and tag.name.len > 0 and std.ascii.isUpper(tag.name[0]));
                if (interesting) {
                    if (i > text_start) try pieces.append(ctx.alloc, .{ .text = src[text_start..i] });
                    if (tag.self_close) {
                        try pieces.append(ctx.alloc, .{ .tag = .{ .name = tag.name, .attrs = tag.attrs, .inner = "" } });
                        i += tag.after;
                        text_start = i;
                        continue;
                    }
                    const inner_src = src[i + tag.after ..];
                    if (findClose(inner_src, tag.name)) |close| {
                        try pieces.append(ctx.alloc, .{ .tag = .{
                            .name = tag.name,
                            .attrs = tag.attrs,
                            .inner = inner_src[0..close.inner_end],
                        } });
                        i = i + tag.after + close.after;
                        text_start = i;
                        continue;
                    }
                }
            }
        }
        i += 1;
    }
    if (text_start < src.len) try pieces.append(ctx.alloc, .{ .text = src[text_start..] });
    return pieces.items;
}

fn renderComponent(ctx: *Ctx, kind: Kind, name: []const u8, attrs: []const Attr, inner: []const u8) std.mem.Allocator.Error!void {
    switch (kind) {
        .note, .info, .warning, .check, .danger, .tip, .callout => try renderCallout(ctx, kind, attrs, inner),
        .tile => try renderTile(ctx, attrs, inner),
        .views => try renderViews(ctx, inner),
        .view => try renderBlocks(ctx, inner),
        .color_item => try renderColorItem(ctx, attrs),
        .color_row => {
            try ctx.w("<div class=\"color-row\">\n");
            try renderBlocks(ctx, inner);
            try ctx.w("</div>\n");
        },
        .property => try renderParam(ctx, attrs, inner),
        .card => try renderCard(ctx, attrs, inner),
        .columns, .card_group => {
            const cols = attr(attrs, "cols") orelse "2";
            try ctx.f("<div class=\"cols\" style=\"--cols:{s}\">\n", .{cols});
            try renderBlocks(ctx, inner);
            try ctx.w("</div>\n");
        },
        .steps => try renderSteps(ctx, inner),
        .step => try renderStep(ctx, attrs, inner, 1),
        .tabs => try renderTabs(ctx, inner),
        .tab => try renderBlocks(ctx, inner),
        .accordion_group => try renderAccordions(ctx, inner),
        .accordion => try renderAccordion(ctx, attrs, inner),
        .code_group => try renderCodeGroup(ctx, inner),
        .frame => {
            try openClass(ctx, "figure", "frame", attrs);
            try ctx.w(">");
            if (attr(attrs, "title")) |title| {
                try ctx.w("<p class=\"frame-title\">");
                try renderInline(ctx, title);
                try ctx.w("</p>");
            }
            try renderBlocks(ctx, inner);
            if (attr(attrs, "description") orelse attr(attrs, "caption")) |cap| {
                try ctx.w("<figcaption>");
                try renderInline(ctx, cap);
                try ctx.w("</figcaption>");
            }
            try ctx.w("</figure>\n");
        },
        .expandable => {
            const title = attr(attrs, "title") orelse "Details";
            const closed = attr(attrs, "closedText") orelse title;
            const opened = attr(attrs, "openedText") orelse title;
            try ctx.w("<details class=\"expandable\"");
            if (flagged(attrs, "defaultOpen")) try ctx.w(" open");
            try ctx.w("><summary><span class=\"when-closed\">");
            try renderInline(ctx, closed);
            try ctx.w("</span><span class=\"when-open\">");
            try renderInline(ctx, opened);
            try ctx.w("</span></summary><div>");
            try renderBlocks(ctx, inner);
            try ctx.w("</div></details>\n");
        },
        .update => {
            const id = attr(attrs, "id") orelse try ctx.id("update");
            try ctx.f("<article class=\"update\" id=\"{s}\"><header>", .{id});
            if (attr(attrs, "label")) |label| {
                try ctx.f("<a class=\"update-label\" href=\"#{s}\">", .{id});
                try ctx.esc(label);
                try ctx.w("</a>");
            }
            if (attr(attrs, "tags")) |tags| {
                try ctx.w("<span class=\"update-tags\">");
                var it = std.mem.tokenizeAny(u8, tags, ",[]\"");
                while (it.next()) |tag| {
                    const item = util.trim(tag);
                    if (item.len == 0) continue;
                    try ctx.w("<span>");
                    try ctx.esc(item);
                    try ctx.w("</span>");
                }
                try ctx.w("</span>");
            }
            if (attr(attrs, "description")) |desc| {
                try ctx.w("<p>");
                try renderInline(ctx, desc);
                try ctx.w("</p>");
            }
            try ctx.w("</header><div>");
            try renderBlocks(ctx, inner);
            try ctx.w("</div></article>\n");
        },
        .badge => {
            const color = cssToken(attr(attrs, "color") orelse "gray", "gray");
            const shape = cssToken(attr(attrs, "shape") orelse "rounded", "rounded");
            const size = cssToken(attr(attrs, "size") orelse "md", "md");
            const href = attr(attrs, "href");
            try ctx.w(if (href != null) "<a" else "<span");
            try ctx.f(" class=\"badge badge-{s} shape-{s} size-{s}\"", .{ color, shape, size });
            if (href) |link| {
                try ctx.w(" href=\"");
                try ctx.esc(link);
                try ctx.w("\"");
            }
            try ctx.w(">");
            try renderInline(ctx, inner);
            try ctx.w(if (href != null) "</a>" else "</span>");
        },
        .param_field => try renderParam(ctx, attrs, inner),
        .response_field => try renderResponse(ctx, attrs, inner),
        .request_example, .response_example => {
            const label = if (kind == .request_example) "Request" else "Response";
            try ctx.f("<div class=\"example\"><div class=\"example-label\">{s}</div>\n", .{label});
            try renderBlocks(ctx, inner);
            try ctx.w("</div>\n");
        },
        .tooltip => {
            try ctx.w("<span class=\"tip\" tabindex=\"0\">");
            try renderInline(ctx, inner);
            try ctx.w("<span class=\"tip-bubble\">");
            if (attr(attrs, "title")) |title| {
                try ctx.w("<strong>");
                try ctx.esc(title);
                try ctx.w("</strong>");
            }
            try ctx.esc(attr(attrs, "description") orelse attr(attrs, "tip") orelse "");
            if (attr(attrs, "cta")) |cta| {
                try ctx.w("<a class=\"tip-cta\" href=\"");
                try ctx.esc(attr(attrs, "href") orelse "#");
                try ctx.w("\">");
                try ctx.esc(cta);
                try ctx.w("</a>");
            }
            try ctx.w("</span></span>");
        },
        .tree => {
            try ctx.w("<ul class=\"tree\">\n");
            try renderBlocks(ctx, inner);
            try ctx.w("</ul>\n");
        },
        .tree_folder => {
            try ctx.w("<li class=\"tree-folder\"><details");
            if (flagged(attrs, "defaultOpen") or flagged(attrs, "open")) try ctx.w(" open");
            try ctx.w("><summary>");
            try writeIcon(ctx, "folder");
            try ctx.esc(attr(attrs, "name") orelse "folder");
            try ctx.w("</summary><ul>\n");
            try renderBlocks(ctx, inner);
            try ctx.w("</ul></details></li>\n");
        },
        .tree_file => {
            try ctx.w("<li class=\"tree-file\">");
            try writeIcon(ctx, "file");
            try ctx.esc(attr(attrs, "name") orelse "file");
            try ctx.w("</li>\n");
        },
        .color => {
            if (util.trim(inner).len > 0) {
                const variant = cssToken(attr(attrs, "variant") orelse "compact", "compact");
                try ctx.f("<div class=\"colors variant-{s}\">\n", .{variant});
                try renderBlocks(ctx, inner);
                try ctx.w("</div>\n");
            } else {
                var item_attrs: [2]Attr = undefined;
                var n: usize = 0;
                if (attr(attrs, "value") orelse attr(attrs, "hex")) |value| {
                    item_attrs[n] = .{ .name = "value", .value = value, .flag = false };
                    n += 1;
                }
                if (attr(attrs, "name")) |color_name| {
                    item_attrs[n] = .{ .name = "name", .value = color_name, .flag = false };
                    n += 1;
                }
                if (n == 0) item_attrs[0] = .{ .name = "value", .value = "#000000", .flag = false };
                try renderColorItem(ctx, if (n == 0) item_attrs[0..1] else item_attrs[0..n]);
            }
        },
        .mermaid => {
            const chart = attr(attrs, "chart") orelse inner;
            try ctx.w("<pre class=\"mermaid\">");
            try ctx.esc(util.trim(chart));
            try ctx.w("</pre>\n");
        },
        .prompt => {
            const uid = try ctx.id("prompt");
            try ctx.w("<div class=\"prompt\"><div class=\"prompt-top\"><span>");
            try ctx.esc(attr(attrs, "description") orelse "Prompt");
            try ctx.f("</span><button type=\"button\" class=\"copy\" data-copy=\"{s}\">Copy</button></div>", .{uid});
            try ctx.f("<pre id=\"{s}\" class=\"code-raw\">", .{uid});
            try ctx.esc(util.trim(inner));
            try ctx.w("</pre></div>\n");
        },
        .panel => {
            try openClass(ctx, "aside", "panel", attrs);
            try ctx.w(">");
            try renderBlocks(ctx, inner);
            try ctx.w("</aside>\n");
        },
        .snippet => {
            const file = attr(attrs, "file") orelse "";
            if (ctx.snippets.get(normalizeSnippet(file))) |body| {
                if (ctx.snippet_depth > 8) {
                    try ctx.warn("snippet cycle at {s}", .{file});
                    return;
                }
                ctx.snippet_depth += 1;
                try renderBlocks(ctx, body);
                ctx.snippet_depth -= 1;
            } else try ctx.warn("missing snippet {s}", .{file});
        },
        .icon => try writeIcon(ctx, attr(attrs, "icon") orelse attr(attrs, "name") orelse ""),
        .html => {
            try ctx.w("<");
            try ctx.w(name);
            for (attrs) |a| {
                try ctx.w(" ");
                try ctx.w(a.name);
                if (!a.flag) {
                    try ctx.w("=\"");
                    try ctx.esc(a.value);
                    try ctx.w("\"");
                }
            }
            if (inner.len == 0) {
                try ctx.w(">");
            } else {
                try ctx.w(">");
                try ctx.w(inner);
                try ctx.f("</{s}>", .{name});
            }
        },
        .unknown => {
            try ctx.f("<div class=\"unknown\" data-component=\"{s}\">", .{name});
            try renderBlocks(ctx, inner);
            try ctx.w("</div>\n");
            try ctx.warn("unknown component <{s}>", .{name});
        },
    }
}

fn renderCallout(ctx: *Ctx, kind: Kind, attrs: []const Attr, inner: []const u8) std.mem.Allocator.Error!void {
    const name: []const u8 = switch (kind) {
        .note => "note",
        .info => "info",
        .warning => "warning",
        .check => "check",
        .danger => "danger",
        .tip => "tip",
        .callout => cssToken(attr(attrs, "variant") orelse "info", "info"),
        else => "note",
    };
    const icon = attr(attrs, "icon") orelse switch (kind) {
        .warning => "alert-triangle",
        .danger => "alert-circle",
        .check => "check",
        .tip => "lightbulb",
        .callout => if (util.eql(name, "warning")) "alert-triangle" else if (util.eql(name, "danger")) "alert-circle" else if (util.eql(name, "check") or util.eql(name, "tip")) "check" else "info",
        else => "info",
    };
    try ctx.f("<div class=\"callout callout-{s}", .{name});
    if (attr(attrs, "className")) |c| {
        try ctx.w(" ");
        try ctx.esc(c);
    }
    try ctx.w("\"><span class=\"callout-icon\" data-component-part=\"callout-icon\">");
    try writeIcon(ctx, icon);
    try ctx.w("</span><div>");
    if (attr(attrs, "title")) |title| {
        try ctx.w("<p class=\"callout-title\">");
        try renderInline(ctx, title);
        try ctx.w("</p>");
    }
    try renderBlocks(ctx, inner);
    try ctx.w("</div></div>\n");
}

fn renderTile(ctx: *Ctx, attrs: []const Attr, inner: []const u8) std.mem.Allocator.Error!void {
    const href = attr(attrs, "href") orelse "#";
    const external = util.starts(href, "http://") or util.starts(href, "https://");
    try ctx.w("<a class=\"tile\" href=\"");
    try ctx.esc(href);
    try ctx.w("\"");
    if (external) try ctx.w(" target=\"_blank\" rel=\"noreferrer\"");
    try ctx.w("><span class=\"tile-stage\">");
    try renderBlocks(ctx, inner);
    try ctx.w("</span>");
    if (attr(attrs, "title") != null or attr(attrs, "description") != null) {
        try ctx.w("<span class=\"tile-text\">");
        if (attr(attrs, "title")) |title| {
            try ctx.w("<span class=\"tile-title\">");
            try ctx.esc(title);
            try ctx.w("</span>");
        }
        if (attr(attrs, "description")) |desc| {
            try ctx.w("<span class=\"tile-desc\">");
            try ctx.esc(desc);
            try ctx.w("</span>");
        }
        try ctx.w("</span>");
    }
    try ctx.w("</a>\n");
}

fn renderViews(ctx: *Ctx, inner: []const u8) std.mem.Allocator.Error!void {
    const pieces = try splitPieces(ctx, inner);
    const gid = try ctx.id("views");
    try ctx.f("<div class=\"tabs views\" data-tabs=\"{s}\"><div class=\"tab-bar\" role=\"tablist\">", .{gid});
    var index: usize = 0;
    for (pieces) |piece| switch (piece) {
        .tag => |tag| if (classify(tag.name) == .view) {
            const title = attr(tag.attrs, "title") orelse "View";
            try ctx.f("<button type=\"button\" role=\"tab\" data-tab=\"{d}\" class=\"{s}\">", .{ index, if (index == 0) "is-active" else "" });
            try ctx.esc(title);
            try ctx.w("</button>");
            index += 1;
        },
        .text => {},
    };
    try ctx.w("</div>");
    index = 0;
    for (pieces) |piece| switch (piece) {
        .tag => |tag| if (classify(tag.name) == .view) {
            try ctx.f("<div role=\"tabpanel\" data-panel=\"{d}\" class=\"tab-panel{s}\">\n", .{ index, if (index == 0) " is-active" else "" });
            try renderBlocks(ctx, tag.inner);
            try ctx.w("</div>");
            index += 1;
        },
        .text => {},
    };
    try ctx.w("</div>\n");
}

fn renderColorItem(ctx: *Ctx, attrs: []const Attr) std.mem.Allocator.Error!void {
    const value = attr(attrs, "value") orelse "#000000";
    try ctx.w("<button type=\"button\" class=\"color-item\" data-copy-text=\"");
    try ctx.esc(value);
    try ctx.w("\"><span class=\"color-chip\" style=\"background:");
    try ctx.esc(value);
    try ctx.w("\"></span>");
    if (attr(attrs, "name")) |n| {
        try ctx.w("<span class=\"color-name\">");
        try ctx.esc(n);
        try ctx.w("</span>");
    }
    try ctx.w("<code>");
    try ctx.esc(value);
    try ctx.w("</code></button>\n");
}

fn cssToken(s: []const u8, fallback: []const u8) []const u8 {
    if (s.len == 0 or s.len > 32) return fallback;
    for (s) |c| if (!(std.ascii.isAlphanumeric(c) or c == '-')) return fallback;
    return s;
}

fn renderCard(ctx: *Ctx, attrs: []const Attr, inner: []const u8) std.mem.Allocator.Error!void {
    const href = attr(attrs, "href");
    const cta = attr(attrs, "cta");
    const linked = href != null and cta == null;
    try ctx.w(if (linked) "<a" else "<div");
    try ctx.w(" class=\"card");
    if (flagged(attrs, "horizontal")) try ctx.w(" horizontal");
    if (attr(attrs, "variant")) |v| {
        try ctx.f(" variant-{s}", .{v});
    }
    if (attr(attrs, "className")) |c| {
        try ctx.w(" ");
        try ctx.esc(c);
    }
    try ctx.w("\"");
    if (linked) {
        try ctx.w(" href=\"");
        try ctx.esc(href.?);
        try ctx.w("\"");
    }
    try ctx.w(">");
    if (attr(attrs, "img")) |img| {
        try ctx.w("<img class=\"card-img\" alt=\"\" src=\"");
        try ctx.esc(img);
        try ctx.w("\">");
    } else if (attr(attrs, "icon")) |icon| {
        try ctx.w("<span class=\"card-icon\">");
        try writeIcon(ctx, icon);
        try ctx.w("</span>");
    }
    try ctx.w("<span class=\"card-body\">");
    if (attr(attrs, "title")) |title| {
        try ctx.w("<span class=\"card-title\">");
        try renderInline(ctx, title);
        try ctx.w("</span>");
    }
    try ctx.w("<span class=\"card-copy\">");
    try renderBlocks(ctx, inner);
    try ctx.w("</span>");
    if (cta) |label| {
        try ctx.w("<span class=\"card-cta\">");
        if (href) |h| {
            try ctx.w("<a href=\"");
            try ctx.esc(h);
            try ctx.w("\">");
            try ctx.esc(label);
            try ctx.w("</a>");
        } else try ctx.esc(label);
        try ctx.w("</span>");
    }
    try ctx.w("</span></");
    try ctx.w(if (linked) "a>\n" else "div>\n");
}

fn renderSteps(ctx: *Ctx, inner: []const u8) std.mem.Allocator.Error!void {
    const pieces = try splitPieces(ctx, inner);
    try ctx.w("<ol class=\"steps\">\n");
    var n: usize = 1;
    var any = false;
    for (pieces) |piece| switch (piece) {
        .tag => |tag| if (classify(tag.name) == .step) {
            any = true;
            try renderStep(ctx, tag.attrs, tag.inner, n);
            n += 1;
        },
        .text => {},
    };
    if (!any) {
        try renderStep(ctx, &.{}, inner, 1);
    }
    try ctx.w("</ol>\n");
}

fn renderStep(ctx: *Ctx, attrs: []const Attr, inner: []const u8, n: usize) std.mem.Allocator.Error!void {
    try ctx.w("<li class=\"step\"><span class=\"step-index\">");
    if (attr(attrs, "icon")) |icon| {
        try writeIcon(ctx, icon);
    } else if (attr(attrs, "stepNumber")) |num| {
        try ctx.esc(num);
    } else try ctx.f("{d}", .{n});
    try ctx.w("</span><div>");
    if (attr(attrs, "title")) |title| {
        try ctx.w("<h3>");
        try renderInline(ctx, title);
        try ctx.w("</h3>");
    }
    try renderBlocks(ctx, inner);
    if (attr(attrs, "title")) |_| {}
    try ctx.w("</div></li>\n");
}

fn renderTabs(ctx: *Ctx, inner: []const u8) std.mem.Allocator.Error!void {
    const pieces = try splitPieces(ctx, inner);
    const gid = try ctx.id("tabs");
    try ctx.f("<div class=\"tabs\" data-tabs=\"{s}\"><div class=\"tab-bar\" role=\"tablist\">", .{gid});
    var index: usize = 0;
    for (pieces) |piece| switch (piece) {
        .tag => |tag| if (classify(tag.name) == .tab) {
            const title = attr(tag.attrs, "title") orelse "Tab";
            try ctx.f("<button type=\"button\" role=\"tab\" data-tab=\"{d}\" class=\"{s}\">", .{ index, if (index == 0) "is-active" else "" });
            if (attr(tag.attrs, "icon")) |icon| try writeIcon(ctx, icon);
            try ctx.esc(title);
            try ctx.w("</button>");
            index += 1;
        },
        .text => {},
    };
    try ctx.w("</div>");
    index = 0;
    for (pieces) |piece| switch (piece) {
        .tag => |tag| if (classify(tag.name) == .tab) {
            try ctx.f("<div role=\"tabpanel\" data-panel=\"{d}\" class=\"tab-panel{s}\">\n", .{ index, if (index == 0) " is-active" else "" });
            try renderBlocks(ctx, tag.inner);
            try ctx.w("</div>");
            index += 1;
        },
        .text => {},
    };
    try ctx.w("</div>\n");
}

fn renderAccordions(ctx: *Ctx, inner: []const u8) std.mem.Allocator.Error!void {
    const pieces = try splitPieces(ctx, inner);
    try ctx.w("<div class=\"accordions\">\n");
    var any = false;
    for (pieces) |piece| switch (piece) {
        .tag => |tag| if (classify(tag.name) == .accordion) {
            any = true;
            try renderAccordion(ctx, tag.attrs, tag.inner);
        },
        .text => {},
    };
    if (!any) try renderBlocks(ctx, inner);
    try ctx.w("</div>\n");
}

fn renderAccordion(ctx: *Ctx, attrs: []const Attr, inner: []const u8) std.mem.Allocator.Error!void {
    try ctx.w("<details class=\"accordion\"");
    if (flagged(attrs, "defaultOpen")) try ctx.w(" open");
    try ctx.w("><summary>");
    if (attr(attrs, "icon")) |icon| try writeIcon(ctx, icon);
    try ctx.w("<span>");
    try renderInline(ctx, attr(attrs, "title") orelse "Section");
    if (attr(attrs, "description")) |desc| {
        try ctx.w("<small class=\"accordion-desc\">");
        try ctx.esc(desc);
        try ctx.w("</small>");
    }
    try ctx.w("</span></summary><div>");
    try renderBlocks(ctx, inner);
    try ctx.w("</div></details>\n");
}

fn renderCodeGroup(ctx: *Ctx, inner: []const u8) std.mem.Allocator.Error!void {
    var fences: std.ArrayList(struct { info: []const u8, code: []const u8 }) = .empty;
    var i: usize = 0;
    while (i < inner.len) {
        i = skipBlank(inner, i);
        if (i >= inner.len) break;
        if (fenceAt(lineSlice(inner, i)) == null) {
            i = nextLine(inner, i);
            continue;
        }
        const open = fenceAt(lineSlice(inner, i)).?;
        var body: std.ArrayList(u8) = .empty;
        i = nextLine(inner, i);
        while (i < inner.len) {
            const line = lineSlice(inner, i);
            if (fenceAt(line)) |close| {
                if (close.mark == open.mark and close.len >= open.len and util.trim(close.info).len == 0) {
                    i = nextLine(inner, i);
                    break;
                }
            }
            try body.appendSlice(ctx.alloc, line);
            try body.append(ctx.alloc, '\n');
            i = nextLine(inner, i);
        }
        if (body.items.len > 0 and body.items[body.items.len - 1] == '\n') body.items.len -= 1;
        try fences.append(ctx.alloc, .{ .info = open.info, .code = body.items });
    }
    if (fences.items.len == 0) {
        try renderBlocks(ctx, inner);
        return;
    }
    const gid = try ctx.id("cg");
    try ctx.f("<div class=\"tabs code-group\" data-tabs=\"{s}\"><div class=\"tab-bar\" role=\"tablist\">", .{gid});
    for (fences.items, 0..) |fence, idx| {
        const opts = parseFenceInfo(fence.info);
        const label = if (opts.filename.len > 0) opts.filename else if (opts.lang.len > 0) opts.lang else "text";
        try ctx.f("<button type=\"button\" role=\"tab\" data-tab=\"{d}\" class=\"{s}\">", .{ idx, if (idx == 0) "is-active" else "" });
        try ctx.esc(label);
        try ctx.w("</button>");
    }
    try ctx.w("</div>");
    for (fences.items, 0..) |fence, idx| {
        try ctx.f("<div role=\"tabpanel\" data-panel=\"{d}\" class=\"tab-panel{s}\">\n", .{ idx, if (idx == 0) " is-active" else "" });
        try writeCode(ctx, fence.code, fence.info);
        try ctx.w("</div>");
    }
    try ctx.w("</div>\n");
}

fn writePills(ctx: *Ctx, list: []const u8) std.mem.Allocator.Error!void {
    var it = std.mem.tokenizeAny(u8, list, ",");
    while (it.next()) |pill| {
        const item = util.trim(pill);
        if (item.len == 0) continue;
        try ctx.w("<span class=\"field-pill\">");
        try ctx.esc(item);
        try ctx.w("</span>");
    }
}

fn renderParam(ctx: *Ctx, attrs: []const Attr, inner: []const u8) std.mem.Allocator.Error!void {
    const locs = [_][]const u8{ "path", "query", "body", "header" };
    var loc: []const u8 = "param";
    var name: []const u8 = attr(attrs, "name") orelse "";
    for (locs) |key| if (attr(attrs, key)) |value| {
        if (value.len > 0) {
            loc = key;
            name = value;
        }
    };
    try ctx.w("<div class=\"field\"><div class=\"field-head\"><code class=\"field-name\">");
    try ctx.esc(name);
    try ctx.w("</code>");
    if (attr(attrs, "type")) |t| {
        try ctx.w("<span class=\"field-type\">");
        try ctx.esc(t);
        try ctx.w("</span>");
    }
    if (attr(attrs, "location")) |location| loc = location;
    if (!util.eql(loc, "param") or attr(attrs, "location") != null) try ctx.f("<span class=\"field-loc\">{s}</span>", .{cssToken(loc, "param")});
    if (attr(attrs, "pre")) |pre| try writePills(ctx, pre);
    if (attr(attrs, "post")) |post| try writePills(ctx, post);
    if (flagged(attrs, "required")) try ctx.w("<span class=\"field-flag\">required</span>");
    if (flagged(attrs, "deprecated")) try ctx.w("<span class=\"field-flag deprecated\">deprecated</span>");
    if (attr(attrs, "default")) |d| {
        try ctx.w("<span class=\"field-default\">");
        try ctx.esc(d);
        try ctx.w("</span>");
    }
    try ctx.w("</div><div class=\"field-body\">");
    try renderBlocks(ctx, inner);
    try ctx.w("</div></div>\n");
}

fn renderResponse(ctx: *Ctx, attrs: []const Attr, inner: []const u8) std.mem.Allocator.Error!void {
    try ctx.w("<div class=\"field response\"><div class=\"field-head\"><code class=\"field-name\">");
    try ctx.esc(attr(attrs, "name") orelse "");
    try ctx.w("</code>");
    if (attr(attrs, "type")) |t| {
        try ctx.w("<span class=\"field-type\">");
        try ctx.esc(t);
        try ctx.w("</span>");
    }
    if (flagged(attrs, "required")) try ctx.w("<span class=\"field-flag\">required</span>");
    try ctx.w("</div><div class=\"field-body\">");
    try renderBlocks(ctx, inner);
    try ctx.w("</div></div>\n");
}

fn openClass(ctx: *Ctx, tag: []const u8, class: []const u8, attrs: []const Attr) std.mem.Allocator.Error!void {
    try ctx.f("<{s} class=\"{s}", .{ tag, class });
    if (attr(attrs, "className")) |c| {
        try ctx.w(" ");
        try ctx.esc(c);
    }
    try ctx.w("\"");
}

fn writeIcon(ctx: *Ctx, name: []const u8) std.mem.Allocator.Error!void {
    if (name.len == 0) return;
    if (icons.markup(name)) |svg| {
        try ctx.w(svg);
    } else if (!icons.isIconName(name)) {
        try ctx.esc(name);
    } else try ctx.w(icons.fallback);
}

fn renderInline(ctx: *Ctx, src: []const u8) std.mem.Allocator.Error!void {
    var i: usize = 0;
    while (i < src.len) {
        if (src[i] == '\\' and i + 1 < src.len) {
            try ctx.esc(src[i + 1 .. i + 2]);
            try ctx.text(src[i + 1 .. i + 2]);
            i += 2;
            continue;
        }
        if (src[i] == '`') {
            var n: usize = 0;
            while (i + n < src.len and src[i + n] == '`') n += 1;
            if (std.mem.findPos(u8, src, i + n, src[i .. i + n])) |end| {
                try ctx.w("<code>");
                try ctx.esc(src[i + n .. end]);
                try ctx.text(src[i + n .. end]);
                try ctx.w("</code>");
                i = end + n;
                continue;
            }
        }
        if (src[i] == '<' ) {
            if (parseOpenTag(ctx.alloc, src[i..]) catch null) |tag| {
                const kind = classify(tag.name);
                if (kind != .unknown or (tag.name.len > 0 and std.ascii.isUpper(tag.name[0]))) {
                    if (tag.self_close or isVoid(tag.name)) {
                        try renderComponent(ctx, kind, tag.name, tag.attrs, "");
                        i += tag.after;
                        continue;
                    }
                    const inner_src = src[i + tag.after ..];
                    if (findClose(inner_src, tag.name)) |close| {
                        try renderComponent(ctx, kind, tag.name, tag.attrs, inner_src[0..close.inner_end]);
                        i += tag.after + close.after;
                        continue;
                    }
                }
            }
            if (util.starts(src[i..], "<http://") or util.starts(src[i..], "<https://")) {
                const end = std.mem.findScalarPos(u8, src, i, '>') orelse src.len;
                const url = src[i + 1 .. end];
                try writeLink(ctx, url, url, false);
                i = @min(src.len, end + 1);
                continue;
            }
        }
        if (src[i] == '!' and i + 1 < src.len and src[i + 1] == '[') {
            if (readLink(src, i + 1)) |link| {
                try ctx.w("<img alt=\"");
                try ctx.esc(link.text);
                try ctx.w("\" src=\"");
                try ctx.esc(link.href);
                try ctx.w("\">");
                i = link.after;
                continue;
            }
        }
        if (src[i] == '[') {
            if (readLink(src, i)) |link| {
                try writeLink(ctx, link.href, link.text, true);
                i = link.after;
                continue;
            }
        }
        if (src[i] == '*' or src[i] == '_') {
            if (closer(src, i)) |mark| {
                const tag = if (mark.len >= 2) "strong" else "em";
                try ctx.f("<{s}>", .{tag});
                try renderInline(ctx, src[i + mark.len .. mark.end]);
                try ctx.f("</{s}>", .{tag});
                i = mark.end + mark.len;
                continue;
            }
        }
        if (util.starts(src[i..], "~~")) {
            if (std.mem.findPos(u8, src, i + 2, "~~")) |end| {
                try ctx.w("<s>");
                try renderInline(ctx, src[i + 2 .. end]);
                try ctx.w("</s>");
                i = end + 2;
                continue;
            }
        }
        if (util.starts(src[i..], "http://") or util.starts(src[i..], "https://")) {
            var j = i;
            while (j < src.len and src[j] != ' ' and src[j] != '\n' and src[j] != '<' and src[j] != ')') j += 1;
            while (j > i and (src[j - 1] == '.' or src[j - 1] == ',' or src[j - 1] == ';')) j -= 1;
            try writeLink(ctx, src[i..j], src[i..j], false);
            i = j;
            continue;
        }
        if (src[i] == '\n') {
            try ctx.w("<br>\n");
            try ctx.text(" ");
            i += 1;
            continue;
        }
        try ctx.esc(src[i .. i + 1]);
        if (src[i] != '\r') try ctx.text(src[i .. i + 1]);
        i += 1;
    }
}

fn writeLink(ctx: *Ctx, href: []const u8, text: []const u8, inline_text: bool) std.mem.Allocator.Error!void {
    const external = util.starts(href, "http://") or util.starts(href, "https://");
    try ctx.w("<a href=\"");
    try ctx.esc(href);
    try ctx.w("\"");
    if (external) try ctx.w(" target=\"_blank\" rel=\"noreferrer\"");
    try ctx.w(">");
    if (inline_text) try renderInline(ctx, text) else {
        try ctx.esc(text);
        try ctx.text(text);
    }
    try ctx.w("</a>");
}

const Link = struct { text: []const u8, href: []const u8, after: usize };

fn readLink(src: []const u8, start: usize) ?Link {
    if (start >= src.len or src[start] != '[') return null;
    var i = start + 1;
    var depth: usize = 1;
    while (i < src.len and depth > 0) : (i += 1) {
        if (src[i] == '[') depth += 1;
        if (src[i] == ']') depth -= 1;
    }
    if (depth != 0 or i >= src.len or src[i] != '(') return null;
    const text = src[start + 1 .. i - 1];
    i += 1;
    const href_start = i;
    while (i < src.len and src[i] != ')' and src[i] != ' ' and src[i] != '\n') i += 1;
    const href = src[href_start..i];
    if (i < src.len and src[i] == ' ') {
        while (i < src.len and src[i] != ')') i += 1;
    }
    if (i >= src.len or src[i] != ')') return null;
    return .{ .text = text, .href = href, .after = i + 1 };
}

const Mark = struct { len: usize, end: usize };

fn closer(src: []const u8, i: usize) ?Mark {
    const mark = src[i];
    if (mark == '_' and i > 0 and std.ascii.isAlphanumeric(src[i - 1])) return null;
    var len: usize = 0;
    while (i + len < src.len and src[i + len] == mark and len < 2) len += 1;
    if (len == 0) return null;
    var j = i + len;
    while (j + len <= src.len) : (j += 1) {
        if (std.mem.startsWith(u8, src[j..], src[i .. i + len])) {
            if (mark == '_' and j + len < src.len and std.ascii.isAlphanumeric(src[j + len])) continue;
            if (j == i + len) continue;
            return .{ .len = len, .end = j };
        }
    }
    return null;
}

fn normalizeSnippet(path: []const u8) []const u8 {
    var s = path;
    if (util.starts(s, "/")) s = s[1..];
    if (util.starts(s, "./")) s = s[2..];
    return s;
}

fn preprocess(alloc: std.mem.Allocator, src: []const u8, variables: []const Variable) ![]u8 {
    var buf: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    var in_fence = false;
    var line_start = true;
    var fence_mark: u8 = 0;
    var fence_len: usize = 0;
    while (i < src.len) {
        if (line_start) {
            const line = lineSlice(src, i);
            if (fenceAt(line)) |f| {
                const only = util.trim(std.mem.trimStart(u8, line, " \t"));
                if (in_fence and f.mark == fence_mark and f.len >= fence_len and only.len == f.len) in_fence = false else if (!in_fence) {
                    in_fence = true;
                    fence_mark = f.mark;
                    fence_len = f.len;
                }
            }
        }
        if (!in_fence and util.starts(src[i..], "{/*")) {
            if (std.mem.findPos(u8, src, i + 3, "*/}")) |end| {
                i = end + 3;
                line_start = i < src.len and (i == 0 or src[i - 1] == '\n');
                continue;
            }
        }
        if (!in_fence and util.starts(src[i..], "{{")) {
            if (std.mem.findScalarPos(u8, src, i + 2, '}')) |end| {
                if (end + 1 < src.len and src[end + 1] == '}') {
                    const key = util.trim(src[i + 2 .. end]);
                    for (variables) |variable| if (util.eql(variable.name, key)) {
                        try buf.appendSlice(alloc, variable.value);
                        i = end + 2;
                        break;
                    } else continue;
                    if (i == end + 2) {
                        line_start = false;
                        continue;
                    }
                }
            }
        }
        try buf.append(alloc, src[i]);
        line_start = src[i] == '\n';
        i += 1;
    }
    return buf.items;
}

fn expectHas(hay: []const u8, needle: []const u8) std.mem.Allocator.Error!void {
    if (std.mem.find(u8, hay, needle) == null) {
        std.debug.print("missing `{s}` in:\n{s}\n", .{ needle, hay });
        return error.TestExpectedEqual;
    }
}

test "inline markdown" {
    const gpa = std.testing.allocator;
    var doc = try render(gpa, "Hello **world** and `code`.", .{});
    defer doc.deinit(gpa);
    try expectHas(doc.html, "<strong>world</strong>");
    try expectHas(doc.html, "<code>code</code>");
}

test "heading slug and list and table" {
    const gpa = std.testing.allocator;
    const src =
        \\## Install OpenMint
        \\
        \\- first
        \\- second
        \\
        \\| Name | Kind |
        \\| --- | ---: |
        \\| mint | theme |
    ;
    var doc = try render(gpa, src, .{});
    defer doc.deinit(gpa);
    try expectHas(doc.html, "id=\"install-open-mint\"");
    try expectHas(doc.html, "<li>");
    try expectHas(doc.html, "text-align:right");
    try std.testing.expectEqual(@as(usize, 1), doc.headings.len);
}

test "callout card steps and code group" {
    const gpa = std.testing.allocator;
    const src =
        \\<Note>Read this.</Note>
        \\
        \\<Columns cols={2}>
        \\  <Card title="Start" icon="rocket" href="/quickstart">
        \\    Ship a site.
        \\  </Card>
        \\</Columns>
        \\
        \\<Steps>
        \\  <Step title="Install">Run zig build.</Step>
        \\</Steps>
        \\
        \\<CodeGroup>
        \\```zig main.zig
        \\const x = 1;
        \\```
        \\```bash
        \\zig build
        \\```
        \\</CodeGroup>
    ;
    var doc = try render(gpa, src, .{});
    defer doc.deinit(gpa);
    try expectHas(doc.html, "callout-note");
    try expectHas(doc.html, "card-title");
    try expectHas(doc.html, "step-index");
    try expectHas(doc.html, "code-group");
    try expectHas(doc.html, "main.zig");
}

test "library components" {
    const gpa = std.testing.allocator;
    const src =
        \\<Callout variant="warning" title="Heads up">Careful.</Callout>
        \\
        \\<Tile href="/writing" title="Pages" description="Write them">
        \\  Mark
        \\</Tile>
        \\
        \\<Color variant="compact">
        \\  <Color.Item name="Mint" value="#0D9373" />
        \\</Color>
        \\
        \\<Views>
        \\  <View title="macOS">brew</View>
        \\  <View title="Linux">apt</View>
        \\</Views>
        \\
        \\```zig lines highlight={1,3}
        \\const a = 1;
        \\const b = 2;
        \\const c = 3;
        \\```
    ;
    var doc = try render(gpa, src, .{});
    defer doc.deinit(gpa);
    try expectHas(doc.html, "callout-warning");
    try expectHas(doc.html, "callout-title");
    try expectHas(doc.html, "class=\"tile\"");
    try expectHas(doc.html, "data-copy-text=\"#0D9373\"");
    try expectHas(doc.html, "macOS");
    try expectHas(doc.html, "class=\"ln\"");
    try expectHas(doc.html, "is-hl");
}

test "frontmatter" {
    const src =
        \\---
        \\title: "Hello"
        \\sidebarTitle: Hi
        \\---
        \\
        \\Body
    ;
    const split = splitFrontmatter(src);
    const meta = parseFrontmatter(split.meta);
    try std.testing.expectEqualStrings("Hello", meta.title.?);
    try std.testing.expectEqualStrings("Hi", meta.sidebar_title.?);
    try std.testing.expect(std.mem.startsWith(u8, util.trim(split.body), "Body"));
}
