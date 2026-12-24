const std = @import("std");
const util = @import("util.zig");
const icons = @import("icons.zig");
const highlight = @import("highlight.zig");
const feed = @import("feed.zig");

pub const Heading = struct {
    level: u8,
    id: []const u8,
    text: []const u8,
};

/// Values of `data-rail`.
pub const RailKind = enum { toc, panel, examples };

pub const Document = struct {
    html: []const u8,
    headings: []Heading,
    plain: []const u8,
    warnings: []const []const u8,
    /// Right-hand column content: a `Panel`, or request and response examples.
    rail: []const u8 = "",
    rail_kind: RailKind = .toc,
    /// What the page's `Update` components publish as RSS.
    feed: []FeedEntry = &.{},

    pub fn deinit(self: *Document, gpa: std.mem.Allocator) void {
        gpa.free(self.html);
        gpa.free(self.plain);
        gpa.free(self.rail);
        for (self.headings) |h| {
            gpa.free(h.id);
            gpa.free(h.text);
        }
        gpa.free(self.headings);
        for (self.feed) |entry| {
            gpa.free(entry.id);
            gpa.free(entry.title);
            gpa.free(entry.description);
            gpa.free(entry.date);
        }
        gpa.free(self.feed);
        for (self.warnings) |w| gpa.free(w);
        gpa.free(self.warnings);
    }
};

pub const FeedEntry = struct {
    /// Anchor on the changelog page.
    id: []const u8,
    title: []const u8,
    description: []const u8 = "",
    /// `YYYY-MM-DD` or `YYYY-MM`; empty when neither `rss` nor the label gives one.
    date: []const u8 = "",
};

pub const Snippet = struct { path: []const u8, body: []const u8 };
pub const Variable = struct { name: []const u8, value: []const u8 };

pub const Options = struct {
    snippets: []const Snippet = &.{},
    variables: []const Variable = &.{},
    /// Theme generation. Version 1 keeps its own component details.
    theme_version: i64 = 2,
    /// Keeps generated element ids apart when several documents share a page.
    id_prefix: []const u8 = "",
    icon_library: icons.Library = .fontawesome,
    updates_per_page: u32 = 50,
    /// Changelog filters need every chosen tag instead of any of them.
    filter_match_all: bool = false,
};

pub const Meta = struct {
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
        if (util.eql(key, "iconType")) out.icon_type = value;
        if (util.eql(key, "sidebarTitle") or util.eql(key, "sidebar_title")) out.sidebar_title = value;
        if (util.eql(key, "mode")) out.mode = value;
        if (util.eql(key, "tag")) out.tag = value;
        if (util.eql(key, "deprecated")) out.deprecated = util.eql(value, "true");
        if (util.eql(key, "lastUpdatedDate")) out.last_updated = value;
        if (util.eql(key, "rss")) out.rss = util.eql(value, "true");
        if (util.eql(key, "updatesPerPage")) {
            const n = std.fmt.parseInt(u32, value, 10) catch 0;
            if (n > 0) out.updates_per_page = n;
        }
        if (util.eql(key, "filterTagMatch")) out.filter_match_all = util.eql(value, "all");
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
    const entries = try gpa.alloc(FeedEntry, built.feed.len);
    errdefer gpa.free(entries);
    for (built.feed, entries) |entry, *copy| copy.* = .{
        .id = try gpa.dupe(u8, entry.id),
        .title = try gpa.dupe(u8, entry.title),
        .description = try gpa.dupe(u8, entry.description),
        .date = try gpa.dupe(u8, entry.date),
    };
    var warnings = try gpa.alloc([]const u8, built.warnings.len);
    errdefer gpa.free(warnings);
    for (built.warnings, 0..) |w, i| warnings[i] = try gpa.dupe(u8, w);
    return .{
        .html = try gpa.dupe(u8, built.html),
        .plain = try gpa.dupe(u8, built.plain),
        .rail = try gpa.dupe(u8, built.rail),
        .rail_kind = built.rail_kind,
        .headings = headings,
        .feed = entries,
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
        .version = options.theme_version,
        .id_prefix = options.id_prefix,
        .options = options,
    };
    for (options.snippets) |snip| try ctx.snippets.put(normalizeSnippet(snip.path), try preprocess(arena, snip.body, options.variables));
    try renderBlocks(&ctx, prepared);
    const has_panel = ctx.rail.panel.items.len > 0;
    var rail: std.ArrayList(u8) = .empty;
    try rail.appendSlice(arena, ctx.rail.panel.items);
    // The response sits under the request whatever the source order.
    try rail.appendSlice(arena, ctx.rail.request.items);
    try rail.appendSlice(arena, ctx.rail.response.items);
    return .{
        .rail = rail.items,
        .rail_kind = if (has_panel) .panel else if (rail.items.len > 0) .examples else .toc,
        .html = out.items,
        .plain = plain.items,
        .headings = headings.items,
        .feed = ctx.feed.items,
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
    version: i64 = 2,
    id_prefix: []const u8 = "",
    rail: struct {
        panel: std.ArrayList(u8) = .empty,
        request: std.ArrayList(u8) = .empty,
        response: std.ArrayList(u8) = .empty,
    } = .{},
    in_panel: bool = false,
    in_link: bool = false,
    has_changelog: bool = false,
    options: Options = .{},
    feed: std.ArrayList(FeedEntry) = .empty,
    field_depth: usize = 0,
    /// Variant a `Columns` sets for the cards inside it.
    card_variant: ?[]const u8 = null,
    list_marker: ?[]const u8 = null,
    list_start: ?u32 = null,
    table_class: []const u8 = "",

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
        return std.fmt.allocPrint(self.alloc, "{s}{s}-{d}", .{ self.id_prefix, prefix, self.seq });
    }
};

pub const Kind = enum {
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
    column,
    code_block,
    mdx,
    visibility,
    quote,
    list,
    table,
    table_header,
    table_body,
    table_row,
    table_header_cell,
    table_row_header,
    table_cell,
    property,
    mermaid,
    prompt,
    panel,
    snippet,
    icon,
    /// Version 1 only, with no props documented: its content is kept.
    github,
    api_playground,
    popup,
    popup_trigger,
    html,
    unknown,
};

pub fn classify(name: []const u8) Kind {
    if (util.eql(name, "Note")) return .note;
    if (util.eql(name, "Info")) return .info;
    if (util.eql(name, "Warning")) return .warning;
    if (util.eql(name, "Check")) return .check;
    if (util.eql(name, "Danger")) return .danger;
    if (util.eql(name, "Tip")) return .tip;
    if (util.eql(name, "Callout")) return .callout;
    if (util.eql(name, "Card")) return .card;
    if (util.eql(name, "Columns")) return .columns;
    if (util.eql(name, "Column")) return .column;
    if (util.eql(name, "CodeBlock")) return .code_block;
    if (util.eql(name, "MDX")) return .mdx;
    if (util.eql(name, "Visibility")) return .visibility;
    if (util.eql(name, "Quote")) return .quote;
    if (util.eql(name, "List")) return .list;
    if (util.eql(name, "Table")) return .table;
    if (util.eql(name, "Table.Header")) return .table_header;
    if (util.eql(name, "Table.Body")) return .table_body;
    if (util.eql(name, "Table.Row")) return .table_row;
    if (util.eql(name, "Table.HeaderCell")) return .table_header_cell;
    if (util.eql(name, "Table.RowHeader")) return .table_row_header;
    if (util.eql(name, "Table.Cell")) return .table_cell;
    if (util.eql(name, "CardGroup")) return .card_group;
    if (util.eql(name, "Steps")) return .steps;
    if (util.eql(name, "Step") or util.eql(name, "Steps.Item")) return .step;
    if (util.eql(name, "Tabs")) return .tabs;
    if (util.eql(name, "Tab") or util.eql(name, "Tabs.Item")) return .tab;
    if (util.eql(name, "Accordion")) return .accordion;
    if (util.eql(name, "AccordionGroup") or util.eql(name, "Accordion.Group")) return .accordion_group;
    if (util.eql(name, "CodeGroup") or util.eql(name, "SnippetGroup")) return .code_group;
    if (util.eql(name, "Frame")) return .frame;
    if (util.eql(name, "Expandable")) return .expandable;
    if (util.eql(name, "Update")) return .update;
    if (util.eql(name, "Badge")) return .badge;
    if (util.eql(name, "ParamField") or util.eql(name, "Param")) return .param_field;
    if (util.eql(name, "ResponseField")) return .response_field;
    if (util.eql(name, "RequestExample")) return .request_example;
    if (util.eql(name, "ResponseExample")) return .response_example;
    if (util.eql(name, "Tooltip")) return .tooltip;
    if (util.eql(name, "Tree") or util.eql(name, "FileTree")) return .tree;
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
    if (util.eql(name, "GitHub") or util.eql(name, "GitHub.Repo")) return .github;
    if (util.eql(name, "ApiPlayground")) return .api_playground;
    if (util.eql(name, "Popup") or util.eql(name, "PopupContent")) return .popup;
    if (util.eql(name, "PopupTrigger")) return .popup_trigger;
    if (name.len > 0 and std.ascii.isLower(name[0])) return .html;
    return .unknown;
}

fn isBlockKind(kind: Kind) bool {
    return switch (kind) {
        .badge, .icon, .tooltip, .popup_trigger, .html => false,
        else => true,
    };
}

pub const Attr = struct { name: []const u8, value: []const u8, flag: bool };

pub const OpenTag = struct {
    name: []const u8,
    attrs: []Attr,
    after: usize,
    self_close: bool,
};

pub fn parseOpenTag(alloc: std.mem.Allocator, src: []const u8) !?OpenTag {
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

pub fn attr(attrs: []const Attr, name: []const u8) ?[]const u8 {
    for (attrs) |a| if (util.eql(a.name, name)) return a.value;
    return null;
}

pub fn flagged(attrs: []const Attr, name: []const u8) bool {
    for (attrs) |a| if (util.eql(a.name, name) and (a.flag or a.value.len == 0 or util.eql(a.value, "true"))) return true;
    return false;
}

fn lineEnd(src: []const u8, i: usize) usize {
    return std.mem.findScalarPos(u8, src, i, '\n') orelse src.len;
}

pub fn nextLine(src: []const u8, i: usize) usize {
    const end = lineEnd(src, i);
    return if (end < src.len) end + 1 else end;
}

pub fn lineSlice(src: []const u8, i: usize) []const u8 {
    var end = lineEnd(src, i);
    if (end > i and src[end - 1] == '\r') end -= 1;
    return src[i..end];
}

pub fn indentOf(line: []const u8) usize {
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

pub fn fenceAt(line: []const u8) ?struct { mark: u8, len: usize, info: []const u8 } {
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

pub fn listMarker(line: []const u8) ?struct { ordered: bool, task: ?bool, content: []const u8, content_col: usize } {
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
    if (trimmed[0] == '#' or util.starts(trimmed, "$$")) return true;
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
        } else if (util.starts(trimmed, "$$")) {
            i = try renderFormula(ctx, src, i);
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
            i = skipStatement(src, i);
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
    if (kind == .html) {
        // A sentence can start with an inline tag; it is still a paragraph.
        if (!isPhrasing(tag.name)) return true;
        return std.mem.find(u8, trimmed[tag.after..], "</") == null;
    }
    if (kind == .unknown) return tag.name.len > 0 and std.ascii.isUpper(tag.name[0]);
    return isBlockKind(kind);
}

/// `$$` on its own line, the expression, and `$$` again; or all of it on one line.
fn renderFormula(ctx: *Ctx, src: []const u8, start: usize) std.mem.Allocator.Error!usize {
    const from = start + (std.mem.find(u8, src[start..], "$$") orelse 0) + 2;
    const end = std.mem.findPos(u8, src, from, "$$") orelse {
        try ctx.warn("unclosed $$ formula", .{});
        try ctx.w("<p>");
        try ctx.esc(util.trim(lineSlice(src, start)));
        try ctx.w("</p>\n");
        return nextLine(src, start);
    };
    const tex = util.trim(src[from..end]);
    try ctx.w("<div class=\"formula\" data-component-item=\"formula-block\">");
    try ctx.esc(tex);
    try ctx.w("</div>\n");
    try ctx.text(tex);
    try ctx.text(" ");
    const rest = end + 2;
    return if (util.trim(src[rest..lineEnd(src, rest)]).len == 0) nextLine(src, rest) else rest;
}

/// End of a `$...$` formula. Prices stay text: a formula has no space inside
/// its dollars, and no digit follows the closing one.
fn formulaEnd(src: []const u8, i: usize) ?usize {
    if (i + 2 >= src.len or std.ascii.isWhitespace(src[i + 1]) or src[i + 1] == '$') return null;
    var j = i + 1;
    while (j < src.len and src[j] != '\n') : (j += 1) {
        if (src[j] == '\\') {
            j += 1;
            continue;
        }
        if (src[j] != '$') continue;
        if (std.ascii.isWhitespace(src[j - 1])) return null;
        if (j + 1 < src.len and std.ascii.isDigit(src[j + 1])) return null;
        return j;
    }
    return null;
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
    const id = try uniqueId(ctx, text);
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
    // An image alone in its paragraph is a figure.
    if (ctx.version != 1 and util.starts(body.items, "![")) if (readLink(body.items, 1)) |link| if (link.after == body.items.len) {
        try writeImage(ctx, &.{ .{ .name = "alt", .value = link.text, .flag = false }, .{ .name = "src", .value = link.href, .flag = false } }, true);
        return end;
    };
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
    if (try githubAlert(ctx, body.items)) return i;
    const split = splitAttribution(body.items);
    try ctx.w("<blockquote class=\"quote\" data-component-item=\"quote\" data-variant=\"rule\"><div class=\"flow\" data-component-item=\"quote-text\">\n");
    try renderBlocks(ctx, split.text);
    try ctx.w("</div>");
    try writeAttribution(ctx, split.author, null);
    try ctx.w("</blockquote>\n");
    return i;
}

/// `> [!NOTE]` is shorthand for the matching callout.
fn githubAlert(ctx: *Ctx, body: []const u8) std.mem.Allocator.Error!bool {
    const first = util.trim(lineSlice(body, 0));
    const alerts = [_]struct { []const u8, Kind }{
        .{ "[!NOTE]", .note },       .{ "[!TIP]", .check },      .{ "[!IMPORTANT]", .info },
        .{ "[!WARNING]", .warning }, .{ "[!CAUTION]", .danger },
    };
    for (alerts) |alert| if (util.eqlIgnore(first, alert[0])) {
        try renderCallout(ctx, alert[1], &.{}, body[nextLine(body, 0)..]);
        return true;
    };
    return false;
}

/// A last line that opens with a dash names the author.
fn splitAttribution(body: []const u8) struct { text: []const u8, author: ?[]const u8 } {
    const text = std.mem.trimEnd(u8, body, " \t\r\n");
    const start = if (std.mem.findScalarLast(u8, text, '\n')) |n| n + 1 else 0;
    const line = util.trim(text[start..]);
    for ([_][]const u8{ "—", "–", "--" }) |dash| {
        if (start > 0 and util.starts(line, dash) and line.len > dash.len and line[dash.len] != '-') return .{ .text = text[0..start], .author = util.trim(line[dash.len..]) };
    }
    return .{ .text = body, .author = null };
}

fn writeAttribution(ctx: *Ctx, author: ?[]const u8, img: ?[]const u8) std.mem.Allocator.Error!void {
    const name = author orelse return;
    try ctx.w("<footer data-component-item=\"quote-attribution\">");
    if (img) |src| {
        try ctx.w("<img alt=\"\" src=\"");
        try ctx.esc(src);
        try ctx.w("\">");
    }
    try ctx.w("<cite>");
    try renderInline(ctx, name);
    try ctx.w("</cite></footer>");
}

fn renderList(ctx: *Ctx, src: []const u8, start: usize) std.mem.Allocator.Error!usize {
    const first = listMarker(lineSlice(src, start)).?;
    const base = indentOf(lineSlice(src, start));
    const marker_kind = ctx.list_marker orelse if (first.ordered) "number" else "dot";
    const list_start = ctx.list_start orelse if (first.ordered) std.fmt.parseInt(u32, orderedDigits(lineSlice(src, start)), 10) catch 1 else 1;
    ctx.list_start = null;
    try ctx.f("<{s} class=\"list\" data-component-item=\"list\" data-marker=\"{s}\"", .{ if (first.ordered) "ol" else "ul", marker_kind });
    if (list_start != 1) try ctx.f(" start=\"{d}\" style=\"--start:{d}\"", .{ list_start, @as(i64, list_start) - 1 });
    try ctx.w(">\n");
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
                const strip = @min(indentOf(cont), marker.content_col);
                const cut = if (strip < cont.len) cont[strip..] else "";
                try item.appendSlice(ctx.alloc, cut);
                try item.append(ctx.alloc, '\n');
                i = nextLine(src, i);
                continue;
            }
            if (indentOf(cont) == base and listMarker(cont) != null) break;
            break;
        }
        try ctx.w("<li data-component-item=\"list-item\"");
        if (marker.task) |done| {
            try ctx.f(" class=\"task\"><input type=\"checkbox\" disabled{s}> ", .{if (done) " checked" else ""});
        } else {
            try ctx.w(">");
            if (ctx.version != 1) try ctx.w("<span class=\"list-marker\" data-component-item=\"list-marker\" aria-hidden=\"true\"></span>");
        }
        try renderBlocks(ctx, item.items);
        try ctx.w("</li>\n");
    }
    try ctx.w(if (first.ordered) "</ol>\n" else "</ul>\n");
    return i;
}

fn orderedDigits(line: []const u8) []const u8 {
    const text = std.mem.trimStart(u8, line, " \t");
    var n: usize = 0;
    while (n < text.len and std.ascii.isDigit(text[n])) n += 1;
    return text[0..n];
}

fn renderTable(ctx: *Ctx, src: []const u8, start: usize) std.mem.Allocator.Error!usize {
    const header = splitRow(ctx.alloc, lineSlice(src, start)) catch return start;
    const sep_line = lineSlice(src, nextLine(src, start));
    const seps = try splitRow(ctx.alloc, sep_line);
    try ctx.f("<div class=\"table-wrap{s}\" data-component-item=\"docs-table\">{s}<table data-component-item=\"docs-table-content\">\n<thead><tr>", .{ ctx.table_class, tableScroller(ctx) });
    for (header, 0..) |cell, col| {
        const text_align = if (col < seps.len) alignment(seps[col]) else "";
        try ctx.w("<th scope=\"col\" data-component-item=\"docs-table-header-cell\"");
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
            try ctx.w("<td data-component-item=\"docs-table-cell\"");
            if (text_align.len > 0) try ctx.f(" style=\"text-align:{s}\"", .{text_align});
            try ctx.w(">");
            try renderInline(ctx, util.trim(cell));
            try ctx.w("</td>");
        }
        try ctx.w("</tr>\n");
        i = nextLine(src, i);
    }
    try ctx.w("</tbody></table></div>");
    try ctx.w(if (ctx.version != 1) "</div>\n" else "\n");
    return i;
}

/// Version 1 scrolls the outer box itself.
fn tableScroller(ctx: *const Ctx) []const u8 {
    return if (ctx.version != 1) "<div class=\"table-scroll\" data-component-item=\"docs-table-scroller\" tabindex=\"0\">" else "";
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
    // `\\|` is a literal pipe, inside code as well.
    var cell: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    while (i < t.len) : (i += 1) {
        if (t[i] == '\\' and i + 1 < t.len and t[i + 1] == '|') {
            try cell.append(alloc, '|');
            i += 1;
        } else if (t[i] == '|') {
            try cells.append(alloc, cell.items);
            cell = .empty;
        } else try cell.append(alloc, t[i]);
    }
    try cells.append(alloc, cell.items);
    return cells.items;
}

const Fence = struct { info: []const u8, body: []const u8, after: usize };

/// Reads the fence that opens at `start`. A fence nested in a component loses
/// the indentation of its opening line.
fn readFence(ctx: *Ctx, src: []const u8, start: usize) std.mem.Allocator.Error!Fence {
    const first = lineSlice(src, start);
    const open = fenceAt(first).?;
    const indent = indentOf(first);
    var body: std.ArrayList(u8) = .empty;
    var i = nextLine(src, start);
    while (i < src.len) {
        const line = lineSlice(src, i);
        i = nextLine(src, i);
        if (fenceAt(line)) |close| {
            if (close.mark == open.mark and close.len >= open.len and close.info.len == 0) break;
        }
        try body.appendSlice(ctx.alloc, stripIndent(line, indent));
        try body.append(ctx.alloc, '\n');
    }
    if (body.items.len > 0) body.items.len -= 1;
    return .{ .info = open.info, .body = body.items, .after = i };
}

fn renderFence(ctx: *Ctx, src: []const u8, start: usize) std.mem.Allocator.Error!usize {
    const fence = try readFence(ctx, src, start);
    try writeCode(ctx, fence.body, try parseFenceInfo(ctx.alloc, fence.info));
    return fence.after;
}

const FenceOpts = struct {
    lang: []const u8 = "",
    filename: []const u8 = "",
    icon: []const u8 = "",
    lines: bool = false,
    wrap: bool = false,
    expandable: bool = false,
    highlight: []const u8 = "",
    focus: []const u8 = "",
    nocopy: bool = false,
    /// Copy button beside the code, no header. Only without a title, icon or `expandable`.
    beside: bool = false,
    /// Mermaid only: `actions={false}` hides the zoom and full-screen buttons.
    actions: bool = true,
};

/// One word of a fence info string. Quoted and braced values keep their spaces.
fn nextToken(info: []const u8, at: *usize) ?[]const u8 {
    var i = at.*;
    while (i < info.len and std.ascii.isWhitespace(info[i])) i += 1;
    if (i >= info.len) return null;
    const start = i;
    var quote: u8 = 0;
    var braces: usize = 0;
    while (i < info.len) : (i += 1) {
        const c = info[i];
        if (quote != 0) {
            if (c == quote) quote = 0;
            continue;
        }
        // Only a value can be quoted, so an apostrophe in a title is plain text.
        if ((c == '"' or c == '\'') and i > start and info[i - 1] == '=') quote = c;
        if (c == '{') braces += 1;
        if (c == '}' and braces > 0) braces -= 1;
        if (braces == 0 and std.ascii.isWhitespace(c)) break;
    }
    at.* = i;
    return info[start..i];
}

fn parseFenceInfo(alloc: std.mem.Allocator, info: []const u8) std.mem.Allocator.Error!FenceOpts {
    var opts = FenceOpts{};
    var title: std.ArrayList(u8) = .empty;
    // Only the last `inline` is the option; an earlier one belongs to the title.
    var inline_at: ?usize = null;
    var scan: usize = 0;
    while (nextToken(info, &scan)) |token| if (util.eql(token, "inline")) {
        inline_at = scan;
    };
    var at: usize = 0;
    var first = true;
    while (nextToken(info, &at)) |token| {
        defer first = false;
        if (first and token[0] != '{' and std.mem.findScalar(u8, token, '=') == null) {
            opts.lang = token;
            continue;
        }
        const eq = std.mem.findScalar(u8, token, '=');
        const key = if (eq) |n| token[0..n] else token;
        const value = if (eq) |n| std.mem.trim(u8, token[n + 1 ..], "{}[]\"'") else "";
        const on = !util.eql(value, "false");
        if (util.eql(key, "lines")) {
            opts.lines = on;
        } else if (util.eql(key, "wrap")) {
            opts.wrap = on;
        } else if (util.eql(key, "expandable")) {
            opts.expandable = on;
        } else if (util.eql(key, "nocopy")) {
            opts.nocopy = on;
        } else if (util.eql(key, "twoslash") and eq == null) {
            // Type information needs a TypeScript compiler; the block renders without it.
        } else if (inline_at == at and util.eql(token, "inline")) {
            opts.beside = true;
        } else if (util.eql(key, "focus") and eq != null) {
            opts.focus = value;
        } else if (util.eql(key, "actions") and eq != null) {
            opts.actions = on;
        } else if (util.eql(key, "highlight") and eq != null) {
            opts.highlight = value;
        } else if (util.eql(key, "icon") and eq != null) {
            opts.icon = value;
        } else if ((util.eql(key, "title") or util.eql(key, "filename")) and eq != null) {
            opts.filename = value;
        } else if (token[0] == '{') {
            opts.highlight = std.mem.trim(u8, token, "{}");
        } else {
            if (title.items.len > 0) try title.append(alloc, ' ');
            try title.appendSlice(alloc, token);
        }
    }
    if (opts.filename.len == 0) opts.filename = title.items;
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

/// The sides a light box-drawing character reaches: up, right, down, left.
fn boxArms(char: []const u8) ?[]const u8 {
    const arms = [_]struct { []const u8, []const u8 }{
        .{ "─", "rl" },
        .{ "│", "ud" },
        .{ "┌", "rd" },
        .{ "┐", "dl" },
        .{ "└", "ur" },
        .{ "┘", "ul" },
        .{ "├", "urd" },
        .{ "┤", "udl" },
        .{ "┬", "rdl" },
        .{ "┴", "url" },
        .{ "┼", "urdl" },
    };
    for (arms) |arm| if (util.eql(arm[0], char)) return arm[1];
    return null;
}

fn hasBoxLines(code: []const u8) bool {
    var i: usize = 0;
    while (std.mem.findPos(u8, code, i, "\xe2\x94")) |at| : (i = at + 1) {
        if (at + 3 <= code.len and boxArms(code[at .. at + 3]) != null) return true;
    }
    return false;
}

/// Code rows are taller than the font, so box-drawing glyphs would leave gaps
/// between rows. The stylesheet draws them at full row height instead; the
/// character stays in the text for selection and copy.
fn writeBoxLines(ctx: *Ctx, line: []const u8) std.mem.Allocator.Error!void {
    var from: usize = 0;
    var i: usize = 0;
    while (std.mem.findPos(u8, line, i, "\xe2\x94")) |at| {
        i = at + 1;
        if (at + 3 > line.len) break;
        const arms = boxArms(line[at .. at + 3]) orelse continue;
        try ctx.w(line[from..at]);
        try ctx.f("<span class=\"bx\" data-arms=\"{s}\">{s}</span>", .{ arms, line[at .. at + 3] });
        i = at + 3;
        from = i;
    }
    try ctx.w(line[from..]);
}

fn writeCode(ctx: *Ctx, code: []const u8, opts: FenceOpts) std.mem.Allocator.Error!void {
    if (util.eqlIgnore(opts.lang, "mermaid")) return writeMermaid(ctx, code, opts.filename, opts.actions, null);
    const uid = try ctx.id("code");
    const parts = try readDiff(ctx.alloc, code);
    // The language of a file tree or box diagram is never shown, so its header would be an empty bar.
    const beside = (opts.beside or hasBoxLines(parts.view)) and opts.filename.len == 0 and opts.icon.len == 0 and !opts.expandable;
    try ctx.w("<figure class=\"code");
    if (beside) try ctx.w(" is-beside");
    if (opts.wrap) try ctx.w(" is-wrap");
    if (opts.expandable) try ctx.w(" is-expandable");
    try ctx.w("\" data-component-item=\"code-block\">");
    if (!beside and !(opts.nocopy and opts.filename.len == 0 and opts.icon.len == 0)) {
        try ctx.w("<figcaption data-component-item=\"code-block-header\"><span class=\"code-lang");
        if (opts.filename.len == 0) try ctx.w(" is-lang");
        try ctx.w("\" data-component-item=\"code-block-title\">");
        if (opts.icon.len > 0) try writeIcon(ctx, try authorIcon(ctx, opts.icon, &.{}));
        try ctx.esc(if (opts.filename.len > 0) opts.filename else if (opts.lang.len > 0) opts.lang else "text");
        try ctx.w("</span>");
        if (!opts.nocopy) try writeCopy(ctx, uid, "Copy code", "Copy");
        try ctx.w("</figcaption>");
    }
    if (!opts.nocopy) {
        try ctx.f("<pre id=\"{s}\" class=\"code-raw\" hidden>", .{uid});
        try ctx.esc(parts.copy);
        try ctx.w("</pre>");
    }
    try ctx.w("<pre class=\"code-view");
    if (opts.lines) try ctx.w(" has-lines");
    if (opts.focus.len > 0) try ctx.w(" has-focus");
    try ctx.w("\" data-component-item=\"code-block-card\" tabindex=\"0\"><code data-component-item=\"code-block-code\">");
    var line_no: usize = 1;
    var rest: []const u8 = try highlight.highlight(ctx.alloc, parts.view, opts.lang);
    var open: []const u8 = "";
    while (rest.len > 0 or line_no == 1) {
        const nl = std.mem.findScalar(u8, rest, '\n');
        const line = if (nl) |i| rest[0..i] else rest;
        try ctx.w("<span class=\"code-line");
        if (lineHighlighted(opts.highlight, line_no)) try ctx.w(" is-hl");
        if (opts.focus.len > 0 and lineHighlighted(opts.focus, line_no)) try ctx.w(" is-focus");
        if (line_no <= parts.marks.len) switch (parts.marks[line_no - 1]) {
            '+' => try ctx.w(" is-add"),
            '-' => try ctx.w(" is-del"),
            else => {},
        };
        try ctx.w("\">");
        if (opts.lines) try ctx.f("<span class=\"ln\">{d}</span><span>", .{line_no});
        // Spans never nest, so one that crosses a line break is closed and opened again.
        try ctx.w(open);
        try writeBoxLines(ctx, line);
        if (std.mem.findScalarLast(u8, line, '<')) |at| {
            open = if (line[at + 1] == '/') "" else line[at .. (std.mem.findScalarPos(u8, line, at, '>') orelse line.len - 1) + 1];
        }
        if (open.len > 0) try ctx.w("</span>");
        if (opts.lines) try ctx.w("</span>");
        // Each line is a block, so the newline sits inside it: text copied from
        // the page keeps its breaks and no empty row shows between lines.
        try ctx.w("\n</span>");
        if (nl == null) break;
        rest = rest[nl.? + 1 ..];
        line_no += 1;
        if (rest.len == 0) break;
    }
    try ctx.w("</code></pre>");
    if (beside and !opts.nocopy) try writeCopy(ctx, uid, "Copy code", "Copy");
    if (opts.expandable) try ctx.w("<button type=\"button\" class=\"code-expand\" aria-expanded=\"false\">Expand</button>");
    try ctx.w("</figure>\n");
}

const Diff = struct {
    /// The code without its diff comments.
    view: []const u8,
    /// What the copy button copies: `view` without the removed lines.
    copy: []const u8,
    /// One of `+`, `-` or a space per line.
    marks: []const u8,
};

/// Reads the `[!code ++]` and `[!code --]` comments at the end of code lines.
fn readDiff(alloc: std.mem.Allocator, code: []const u8) std.mem.Allocator.Error!Diff {
    if (std.mem.find(u8, code, "[!code ") == null) return .{ .view = code, .copy = code, .marks = "" };
    var view: std.ArrayList(u8) = .empty;
    var copy: std.ArrayList(u8) = .empty;
    var marks: std.ArrayList(u8) = .empty;
    var sign: u8 = ' ';
    var left: usize = 0;
    var it = std.mem.splitScalar(u8, code, '\n');
    while (it.next()) |raw| {
        var line = raw;
        if (diffComment(raw)) |found| {
            line = raw[0..found.at];
            sign = found.sign;
            left = found.count;
        }
        const mark: u8 = if (left > 0) sign else ' ';
        left -|= 1;
        if (marks.items.len > 0) try view.append(alloc, '\n');
        try view.appendSlice(alloc, line);
        try marks.append(alloc, mark);
        if (mark == '-') continue;
        try copy.appendSlice(alloc, line);
        try copy.append(alloc, '\n');
    }
    return .{ .view = view.items, .copy = std.mem.trimEnd(u8, copy.items, "\n"), .marks = marks.items };
}

fn diffComment(line: []const u8) ?struct { at: usize, sign: u8, count: usize } {
    const start = std.mem.findLast(u8, line, "[!code ") orelse return null;
    const end = std.mem.findScalarPos(u8, line, start, ']') orelse return null;
    const spec = line[start + "[!code ".len .. end];
    if (!util.starts(spec, "++") and !util.starts(spec, "--")) return null;
    var count: usize = 1;
    if (spec.len > 2) {
        if (spec[2] != ':') return null;
        count = std.fmt.parseInt(usize, spec[3..], 10) catch return null;
    }
    const tail = util.trim(line[end + 1 ..]);
    if (tail.len > 0 and !util.eql(tail, "-->") and !util.eql(tail, "*/") and !util.eql(tail, "*/}")) return null;
    const head = std.mem.trimEnd(u8, line[0..start], " \t");
    // Longest first: `<!--` also ends in `--`.
    for ([_][]const u8{ "<!--", "{/*", "/*", "//", "--", "#" }) |opener| if (util.ends(head, opener)) {
        return .{ .at = std.mem.trimEnd(u8, head[0 .. head.len - opener.len], " \t").len, .sign = spec[0], .count = count };
    };
    return null;
}

fn writeCopy(ctx: *Ctx, uid: []const u8, label: []const u8, text: []const u8) std.mem.Allocator.Error!void {
    try ctx.f("<button type=\"button\" class=\"copy\" data-copy=\"{s}\" aria-label=\"{s}\">", .{ uid, label });
    try writeIcon(ctx, "clipboard");
    try ctx.f("<span class=\"copy-text\" data-copy-label>{s}</span></button>", .{text});
}

fn writeMermaid(ctx: *Ctx, chart: []const u8, title: []const u8, actions: bool, class: ?[]const u8) std.mem.Allocator.Error!void {
    try ctx.w("<div class=\"diagram");
    if (class) |c| {
        try ctx.w(" ");
        try ctx.esc(c);
    }
    try ctx.w("\" data-component-item=\"mermaid\">");
    if (actions or title.len > 0) {
        try ctx.w("<div class=\"diagram-head\"><span class=\"diagram-title\">");
        try ctx.esc(title);
        try ctx.w("</span>");
        if (actions) {
            const buttons = [_][3][]const u8{ .{ "out", "Zoom out", "zoom-out" }, .{ "in", "Zoom in", "zoom-in" }, .{ "full", "Full screen", "maximize" } };
            for (buttons) |b| {
                try ctx.f("<button type=\"button\" class=\"tool\" data-zoom=\"{s}\" aria-label=\"{s}\">", .{ b[0], b[1] });
                try writeIcon(ctx, b[2]);
                try ctx.w("</button>");
            }
        }
        try ctx.w("</div>");
    }
    try ctx.w("<div class=\"diagram-canvas\" role=\"img\" aria-label=\"");
    try ctx.esc(if (title.len > 0) title else "Diagram");
    try ctx.w("\"><pre class=\"mermaid\">");
    try ctx.esc(chart);
    try ctx.w("</pre></div></div>\n");
}

fn renderTagAt(ctx: *Ctx, src: []const u8, line_at: usize) std.mem.Allocator.Error!usize {
    const col = std.mem.find(u8, src[line_at..], "<") orelse 0;
    const abs = line_at + col;
    const tag = (try parseOpenTag(ctx.alloc, src[abs..])) orelse {
        return renderParagraph(ctx, src, line_at);
    };
    const kind = classify(tag.name);
    if (kind == .update) {
        var updates: std.ArrayList(OpenTagAndInner) = .empty;
        var at = abs;
        while (at < src.len) {
            const next = std.mem.findNonePos(u8, src, at, " \t\r\n") orelse break;
            const entry = (try parseOpenTag(ctx.alloc, src[next..])) orelse break;
            if (classify(entry.name) != .update) break;
            const body = src[next + entry.after ..];
            if (entry.self_close) {
                try updates.append(ctx.alloc, .{ .name = entry.name, .attrs = entry.attrs, .inner = "" });
                at = next + entry.after;
                continue;
            }
            const close = findClose(body, entry.name) orelse break;
            try updates.append(ctx.alloc, .{ .name = entry.name, .attrs = entry.attrs, .inner = body[0..close.inner_end] });
            at = next + entry.after + close.after;
        }
        if (updates.items.len > 0) {
            try renderChangelog(ctx, updates.items);
            return at;
        }
    }
    if (util.eql(tag.name, "img")) {
        try writeImage(ctx, tag.attrs, true);
        return abs + tag.after;
    }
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

pub fn isVoid(name: []const u8) bool {
    const voids = [_][]const u8{ "br", "hr", "img", "input", "meta", "link", "source", "wbr", "col", "area", "base" };
    for (voids) |v| if (util.eql(name, v)) return true;
    return false;
}

const Close = struct { inner_end: usize, after: usize };

pub fn findClose(src: []const u8, name: []const u8) ?Close {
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

pub const OpenTagAndInner = struct {
    name: []const u8,
    attrs: []Attr,
    inner: []const u8,
};

pub fn splitPieces(alloc: std.mem.Allocator, src: []const u8) std.mem.Allocator.Error![]Piece {
    var pieces: std.ArrayList(Piece) = .empty;
    var i: usize = 0;
    var text_start: usize = 0;
    while (i < src.len) {
        if (src[i] == '<') {
            if (parseOpenTag(alloc, src[i..]) catch null) |tag| {
                const kind = classify(tag.name);
                const interesting = kind != .html and kind != .unknown or (kind == .unknown and tag.name.len > 0 and std.ascii.isUpper(tag.name[0]));
                if (interesting) {
                    if (i > text_start) try pieces.append(alloc, .{ .text = src[text_start..i] });
                    if (tag.self_close) {
                        try pieces.append(alloc, .{ .tag = .{ .name = tag.name, .attrs = tag.attrs, .inner = "" } });
                        i += tag.after;
                        text_start = i;
                        continue;
                    }
                    const inner_src = src[i + tag.after ..];
                    if (findClose(inner_src, tag.name)) |close| {
                        try pieces.append(alloc, .{ .tag = .{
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
    if (text_start < src.len) try pieces.append(alloc, .{ .text = src[text_start..] });
    return pieces.items;
}

fn renderComponent(ctx: *Ctx, kind: Kind, name: []const u8, attrs: []const Attr, inner: []const u8) std.mem.Allocator.Error!void {
    switch (kind) {
        .note, .info, .warning, .check, .danger, .tip, .callout => try renderCallout(ctx, kind, attrs, inner),
        .tile => try renderTile(ctx, attrs, inner),
        .views => try renderTabs(ctx, .view, " views", attrs, inner),
        .view, .tab, .mdx => try renderBlocks(ctx, inner),
        .color_item => try renderColorItem(ctx, attrs),
        .color_row => {
            try ctx.w("<div class=\"color-row\" data-component-item=\"color-palette-row\"><div class=\"color-row-title\" data-component-item=\"color-palette-title\">");
            if (attr(attrs, "title")) |title| try renderInline(ctx, title);
            try ctx.w("</div><div class=\"color-row-items\">\n");
            try renderBlocks(ctx, inner);
            try ctx.w("</div></div>\n");
        },
        .property, .param_field => try renderField(ctx, attrs, inner, false),
        .response_field => try renderField(ctx, attrs, inner, true),
        .card => try renderCard(ctx, attrs, inner),
        .columns, .card_group => {
            const cols = std.fmt.parseInt(u8, attr(attrs, "cols") orelse "2", 10) catch 2;
            try openClass(ctx, "div", "cols", attrs);
            try ctx.f(" style=\"--cols:{d}\" data-component-item=\"card-group\"", .{std.math.clamp(cols, 1, 4)});
            const joined = flagged(attrs, "joined");
            if (joined) try ctx.w(" data-joined");
            try ctx.f(" data-variant=\"{s}\">\n", .{if (joined) "background" else cardVariant(attrs)});
            const previous = ctx.card_variant;
            ctx.card_variant = if (joined) "background" else if (attr(attrs, "variant") != null) cardVariant(attrs) else null;
            try renderBlocks(ctx, inner);
            ctx.card_variant = previous;
            try ctx.w("</div>\n");
        },
        .column => {
            try openClass(ctx, "div", "col flow", attrs);
            try ctx.w(">\n");
            try renderBlocks(ctx, inner);
            try ctx.w("</div>\n");
        },
        .steps => try renderSteps(ctx, attrs, inner),
        .step => try renderStep(ctx, attrs, inner, 1, "p", false),
        .tabs => try renderTabs(ctx, .tab, "", attrs, inner),
        .accordion_group => try renderAccordions(ctx, attrs, inner),
        .accordion => try renderAccordion(ctx, attrs, inner),
        .code_group => try renderCodeGroup(ctx, attrs, inner),
        .code_block => {
            const lang = attr(attrs, "language") orelse attr(attrs, "lang") orelse "";
            const code = try codeText(ctx.alloc, inner);
            try writeCode(ctx, code, .{
                .lang = lang,
                .filename = attr(attrs, "filename") orelse attr(attrs, "title") orelse "",
                .icon = attr(attrs, "icon") orelse "",
                .lines = flagged(attrs, "lines"),
                .wrap = flagged(attrs, "wrap"),
                .expandable = flagged(attrs, "expandable"),
                .highlight = std.mem.trim(u8, attr(attrs, "highlight") orelse "", "[]"),
                .focus = std.mem.trim(u8, attr(attrs, "focus") orelse "", "[]"),
                .nocopy = flagged(attrs, "nocopy"),
                .beside = flagged(attrs, "inline"),
            });
        },
        .frame => {
            if (attr(attrs, "hint") orelse attr(attrs, "title")) |hint| {
                try ctx.w("<p class=\"frame-hint\" data-component-item=\"frame-hint\">");
                try renderInline(ctx, hint);
                try ctx.w("</p>\n");
            }
            try ctx.w("<figure class=\"frame\" data-component-item=\"frame\"><div class=\"frame-content");
            if (attr(attrs, "className")) |c| {
                try ctx.w(" ");
                try ctx.esc(c);
            }
            try ctx.w("\" data-component-item=\"frame-content\">");
            try renderBlocks(ctx, inner);
            try ctx.w("</div>");
            if (attr(attrs, "caption") orelse attr(attrs, "description")) |cap| {
                try ctx.w("<figcaption data-component-item=\"frame-caption\">");
                try renderInline(ctx, cap);
                try ctx.w("</figcaption>");
            }
            try ctx.w("</figure>\n");
        },
        .expandable => try renderExpandable(ctx, attrs, inner),
        // A lone update that did not go through the block scanner.
        .update => try renderChangelog(ctx, &.{.{ .name = name, .attrs = @constCast(attrs), .inner = inner }}),
        .badge => try renderBadge(ctx, attrs, inner),
        .request_example, .response_example => {
            const slot = if (kind == .request_example) &ctx.rail.request else &ctx.rail.response;
            // Inside a Panel the examples stay where the author put them.
            const target = if (ctx.in_panel) ctx.out else slot;
            const previous = ctx.out;
            ctx.out = target;
            defer ctx.out = previous;
            try ctx.f("<div class=\"example\" data-component-item=\"api-examples\" data-example=\"{s}\">\n", .{if (kind == .request_example) "request" else "response"});
            try renderCodeGroup(ctx, attrs, inner);
            try ctx.w("</div>\n");
        },
        .tooltip => try renderTooltip(ctx, attrs, inner),
        .tree => try renderTree(ctx, attrs, inner),
        .tree_folder => try writeTreeNode(ctx, .{
            .name = attr(attrs, "name") orelse "folder",
            .folder = true,
            .open = flagged(attrs, "defaultOpen") or flagged(attrs, "open"),
            .openable = !isFalse(attrs, "openable"),
            .highlight = flagged(attrs, "highlight"),
        }, inner, &.{}),
        .tree_file => try writeTreeNode(ctx, .{
            .name = attr(attrs, "name") orelse "file",
            .highlight = flagged(attrs, "highlight"),
        }, "", &.{}),
        .color => {
            const table = util.eql(attr(attrs, "variant") orelse "compact", "table");
            const class = if (table) "colors variant-table" else "colors variant-compact";
            if (util.trim(inner).len > 0) {
                try openClass(ctx, "div", class, attrs);
                try ctx.f(" data-component-item=\"color-palette\" data-variant=\"{s}\">\n", .{if (table) "table" else "compact"});
                try renderBlocks(ctx, inner);
                try ctx.w("</div>\n");
            } else {
                const value = attr(attrs, "value") orelse attr(attrs, "hex") orelse "#000000";
                const item = [_]Attr{
                    .{ .name = "value", .value = value, .flag = false },
                    .{ .name = "name", .value = attr(attrs, "name") orelse "", .flag = false },
                };
                try renderColorItem(ctx, &item);
            }
        },
        .mermaid => try writeMermaid(ctx, util.trim(attr(attrs, "chart") orelse inner), attr(attrs, "title") orelse "", !isFalse(attrs, "actions"), attr(attrs, "className")),
        .prompt => try renderPrompt(ctx, attrs, inner),
        .panel => {
            const previous = ctx.out;
            const headings = ctx.headings.items.len;
            ctx.out = &ctx.rail.panel;
            ctx.in_panel = true;
            defer {
                ctx.out = previous;
                ctx.in_panel = false;
                // The panel replaces the table of contents, so its headings are not listed.
                ctx.headings.items.len = headings;
            }
            try openClass(ctx, "div", "panel flow", attrs);
            try ctx.w(" data-layout-item=\"panel\">");
            try renderBlocks(ctx, inner);
            try ctx.w("</div>\n");
        },
        .visibility => if (visibleOnWeb(attrs)) try renderBlocks(ctx, inner),
        .quote => {
            const variant = attr(attrs, "variant") orelse "rule";
            const known = util.eql(variant, "card") or util.eql(variant, "plain");
            try openClass(ctx, "blockquote", "quote", attrs);
            try ctx.f(" data-component-item=\"quote\" data-variant=\"{s}\">", .{if (known) variant else "rule"});
            if (attr(attrs, "icon")) |icon| try writeIcon(ctx, try authorIcon(ctx, icon, attrs));
            const split = splitAttribution(inner);
            try ctx.w("<div class=\"flow\" data-component-item=\"quote-text\">");
            try renderBlocks(ctx, split.text);
            try ctx.w("</div>");
            try writeAttribution(ctx, attr(attrs, "author") orelse split.author, attr(attrs, "img"));
            try ctx.w("</blockquote>\n");
        },
        .list => {
            const previous = ctx.list_marker;
            const marker = attr(attrs, "marker") orelse "";
            const known = util.eql(marker, "dot") or util.eql(marker, "number") or util.eql(marker, "box");
            ctx.list_marker = if (known) marker else null;
            ctx.list_start = std.fmt.parseInt(u32, attr(attrs, "start") orelse "", 10) catch null;
            try renderBlocks(ctx, inner);
            ctx.list_marker = previous;
            ctx.list_start = null;
        },
        .table => {
            const grid = util.eql(attr(attrs, "variant") orelse "minimal", "grid");
            const auto = util.eql(attr(attrs, "layout") orelse "equal", "auto");
            if (std.mem.find(u8, inner, "<Table.") == null) {
                // A Markdown table inside the wrapper takes the wrapper's style.
                const previous = ctx.table_class;
                ctx.table_class = if (grid) " is-grid" else "";
                try renderBlocks(ctx, inner);
                ctx.table_class = previous;
                return;
            }
            try openClass(ctx, "div", if (grid) "table-wrap is-grid" else "table-wrap", attrs);
            try ctx.f(" data-component-item=\"docs-table\">{s}<table data-component-item=\"docs-table-content\" data-layout=\"{s}\"", .{ tableScroller(ctx), if (auto) "auto" else "equal" });
            if (attr(attrs, "aria-label")) |label| {
                try ctx.w(" aria-label=\"");
                try ctx.esc(label);
                try ctx.w("\"");
            }
            try ctx.w(">\n");
            try renderBlocks(ctx, inner);
            try ctx.w(if (ctx.version != 1) "</table></div></div>\n" else "</table></div>\n");
        },
        .table_header => try wrapBlocks(ctx, "thead", inner),
        .table_body => try wrapBlocks(ctx, "tbody", inner),
        .table_row => try wrapBlocks(ctx, "tr", inner),
        .table_header_cell, .table_row_header, .table_cell => {
            const tag = if (kind == .table_cell) "td" else "th";
            const hook = if (kind == .table_header_cell) "docs-table-header-cell" else if (kind == .table_row_header) "docs-table-row-header" else "docs-table-cell";
            try ctx.f("<{s} data-component-item=\"{s}\"", .{ tag, hook });
            if (kind == .table_header_cell) try ctx.w(" scope=\"col\"");
            if (kind == .table_row_header) try ctx.w(" scope=\"row\"");
            if (attr(attrs, "align")) |a| if (util.eql(a, "center") or util.eql(a, "end")) try ctx.f(" style=\"text-align:{s}\"", .{a});
            if (attr(attrs, "variant")) |v| if (util.eql(v, "subtle") or util.eql(v, "strong")) try ctx.f(" data-variant=\"{s}\"", .{v});
            try ctx.w(">");
            try renderInline(ctx, util.trim(inner));
            try ctx.f("</{s}>", .{tag});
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
        .icon => {
            const source = try authorIcon(ctx, attr(attrs, "src") orelse attr(attrs, "icon") orelse attr(attrs, "name") orelse "", attrs);
            var css: std.ArrayList(u8) = .empty;
            if (attr(attrs, "size")) |size| if (std.fmt.parseInt(u16, size, 10)) |n| {
                try css.print(ctx.alloc, "--ico:{d}px;", .{n});
            } else |_| {};
            if (attr(attrs, "color")) |color| if (cssColor(color)) |c| try css.print(ctx.alloc, "color:{s};", .{c});
            try writeIconStyled(ctx, source, css.items, attr(attrs, "className"));
        },
        .github => {
            try ctx.warn("<{s}> is not supported; use <Card icon=\"github\" href=\"...\">", .{name});
            try renderBlocks(ctx, inner);
        },
        .api_playground => try ctx.warn("<{s}> shows nothing; generate the playground from an OpenAPI file", .{name}),
        .popup, .popup_trigger => try ctx.warn("<{s}> shows nothing; use <Tooltip>", .{name}),
        .html => try renderHtml(ctx, name, attrs, inner),
        .unknown => {
            try ctx.f("<div class=\"unknown flow\" data-component=\"{s}\">", .{name});
            try renderBlocks(ctx, inner);
            try ctx.w("</div>\n");
            try ctx.warn("unknown component <{s}>", .{name});
        },
    }
}

pub fn oneOfNames(name: []const u8, names: []const []const u8) bool {
    for (names) |n| if (util.eql(n, name)) return true;
    return false;
}

pub fn isPhrasing(name: []const u8) bool {
    return oneOfNames(name, &.{ "a", "abbr", "b", "cite", "code", "del", "em", "i", "ins", "kbd", "mark", "q", "s", "samp", "small", "span", "strong", "sub", "sup", "u", "var" });
}

fn renderHtml(ctx: *Ctx, name: []const u8, attrs: []const Attr, inner: []const u8) std.mem.Allocator.Error!void {
    if (util.eql(name, "img")) return writeImage(ctx, attrs, false);
    if (util.eql(name, "video")) return writeVideo(ctx, attrs, inner);
    if (util.eql(name, "iframe")) return writeIframe(ctx, attrs);
    if (util.eql(name, "mark")) return writeMark(ctx, attrs, inner);
    try ctx.f("<{s}", .{name});
    try writeAttrs(ctx, attrs, &.{});
    try ctx.w(">");
    if (isVoid(name)) return;
    const own_text = oneOfNames(name, &.{ "p", "h1", "h2", "h3", "h4", "h5", "h6", "summary", "figcaption", "button", "label", "dt" });
    if (oneOfNames(name, &.{ "pre", "script", "style", "svg", "textarea", "math", "object", "select" })) {
        try ctx.w(inner);
    } else if (isPhrasing(name) or own_text or std.mem.findScalar(u8, inner, '\n') == null) {
        const linked = ctx.in_link;
        if (util.eql(name, "a")) ctx.in_link = true;
        try renderInline(ctx, try joinLines(ctx.alloc, inner));
        ctx.in_link = linked;
    } else try renderBlocks(ctx, inner);
    try ctx.f("</{s}>", .{name});
}

fn joinLines(alloc: std.mem.Allocator, src: []const u8) std.mem.Allocator.Error![]const u8 {
    if (std.mem.findScalar(u8, src, '\n') == null) return src;
    var out: std.ArrayList(u8) = .empty;
    var it = std.mem.tokenizeScalar(u8, src, '\n');
    while (it.next()) |line| {
        const text = util.trim(line);
        if (text.len == 0) continue;
        if (out.items.len > 0) try out.append(alloc, ' ');
        try out.appendSlice(alloc, text);
    }
    return out.items;
}

/// Writes JSX attributes as HTML ones, except the names in `skip`.
fn writeAttrs(ctx: *Ctx, attrs: []const Attr, skip: []const []const u8) std.mem.Allocator.Error!void {
    for (attrs) |a| {
        if (oneOfNames(a.name, skip)) continue;
        // A handler is a JavaScript expression, which a static page cannot run.
        if (a.name.len > 2 and util.starts(a.name, "on") and std.ascii.isUpper(a.name[2])) continue;
        const text = util.starts(a.name, "aria-") or util.starts(a.name, "data-");
        if (!text and util.eql(a.value, "false")) continue;
        try ctx.f(" {s}", .{if (util.eql(a.name, "className")) "class" else if (util.eql(a.name, "htmlFor")) "for" else a.name});
        if (a.flag or (!text and util.eql(a.value, "true"))) continue;
        try ctx.w("=\"");
        try ctx.esc(if (util.eql(a.name, "style") and util.starts(a.value, "{")) try styleText(ctx.alloc, a.value) else a.value);
        try ctx.w("\"");
    }
}

/// `{ maxWidth: 200, color: "red" }` as `max-width:200px;color:red;`.
fn styleText(alloc: std.mem.Allocator, object: []const u8) std.mem.Allocator.Error![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    const body = std.mem.trim(u8, object, "{} \t\r\n");
    var i: usize = 0;
    while (i < body.len) {
        const start = i;
        var quote: u8 = 0;
        while (i < body.len) : (i += 1) {
            if (quote != 0) {
                if (body[i] == quote) quote = 0;
            } else if (body[i] == '"' or body[i] == '\'') {
                quote = body[i];
            } else if (body[i] == ',') break;
        }
        const pair = body[start..i];
        i += 1;
        const colon = std.mem.findScalar(u8, pair, ':') orelse continue;
        const key = std.mem.trim(u8, pair[0..colon], " \t\r\n\"'");
        const value = std.mem.trim(u8, pair[colon + 1 ..], " \t\r\n\"'");
        for (key) |c| {
            if (std.ascii.isUpper(c)) try out.append(alloc, '-');
            try out.append(alloc, std.ascii.toLower(c));
        }
        try out.print(alloc, ":{s}", .{value});
        const unitless = oneOfNames(key, &.{ "opacity", "zIndex", "lineHeight", "flex", "flexGrow", "flexShrink", "fontWeight", "order", "zoom", "scale", "aspectRatio" });
        if (!unitless and !util.eql(value, "0")) if (std.fmt.parseFloat(f64, value)) |_| try out.appendSlice(alloc, "px") else |_| {};
        try out.append(alloc, ';');
    }
    return out.items;
}

pub fn hasClass(attrs: []const Attr, class: []const u8) bool {
    var it = std.mem.tokenizeAny(u8, attr(attrs, "className") orelse attr(attrs, "class") orelse return false, " \t\n");
    while (it.next()) |c| if (util.eql(c, class)) return true;
    return false;
}

/// `block` is an image alone on its line: it gets a wrapper and opens larger on click.
fn writeImage(ctx: *Ctx, attrs: []const Attr, block: bool) std.mem.Allocator.Error!void {
    const wrapped = block and ctx.version != 1 and !ctx.in_link;
    if (wrapped) {
        try ctx.w("<figure class=\"image\" data-component-item=\"image\"");
        if (!flagged(attrs, "noZoom") and attr(attrs, "aria-hidden") == null and !hasClass(attrs, "pointer-events-none")) try ctx.w(" data-zoomable");
        try ctx.w(">");
    }
    try ctx.w("<img");
    if (flagged(attrs, "priority")) {
        try ctx.w(" loading=\"eager\" fetchpriority=\"high\"");
    } else if (attr(attrs, "loading") == null and attr(attrs, "decoding") == null) try ctx.w(" loading=\"lazy\"");
    try ctx.w(" data-component-item=\"image-media\"");
    try writeAttrs(ctx, attrs, &.{ "noZoom", "priority", "actions", "actionsPlacement" });
    try ctx.w(">");
    if (!wrapped) return;
    if (attr(attrs, "actions")) |list| if (!util.eql(list, "false")) {
        const both = list.len == 0 or util.eql(list, "true");
        const places = [_][]const u8{ "bottom-center", "bottom-left", "bottom-right", "top-center", "top-left", "top-right" };
        try ctx.f("<span class=\"image-actions\" data-placement=\"{s}\">", .{oneOf(attr(attrs, "actionsPlacement"), &places)});
        for ([_][3][]const u8{ .{ "copy", "Copy image", "clipboard" }, .{ "download", "Download image", "download" } }) |action| {
            if (!both and std.mem.find(u8, list, action[0]) == null) continue;
            try ctx.f("<button type=\"button\" class=\"tool\" data-image-action=\"{s}\" aria-label=\"{s}\">", .{ action[0], action[1] });
            try writeIcon(ctx, action[2]);
            try ctx.w("</button>");
        }
        try ctx.w("</span>");
    };
    try ctx.w("</figure>\n");
}

/// `autoPlay` without `controls` is a silent loop. The script plays it while it is on screen.
fn writeVideo(ctx: *Ctx, attrs: []const Attr, inner: []const u8) std.mem.Allocator.Error!void {
    const loop = flagged(attrs, "autoPlay") and !flagged(attrs, "controls");
    try ctx.f("<div class=\"video{s}\" data-component-item=\"{s}\"><video", .{ if (hasClass(attrs, "aspect-video")) " is-wide" else "", if (loop) "video-loop" else "video" });
    try writeAttrs(ctx, attrs, &.{ "style", "className", "class", "autoPlay", "controls", "muted", "loop", "playsInline", "preload" });
    if (loop) {
        try ctx.w(" muted loop playsinline preload=\"metadata\">");
    } else {
        try ctx.w(" controls playsinline preload=\"metadata\"");
        if (flagged(attrs, "autoPlay")) try ctx.w(" autoplay");
        if (flagged(attrs, "muted")) try ctx.w(" muted");
        if (flagged(attrs, "loop")) try ctx.w(" loop");
        try ctx.w(">");
    }
    try renderInline(ctx, try joinLines(ctx.alloc, inner));
    try ctx.w("</video>");
    if (loop) {
        try ctx.w("<button type=\"button\" class=\"tool video-toggle\" data-video-toggle aria-label=\"Pause video\">");
        try writeIcon(ctx, "pause");
        try writeIcon(ctx, "play");
        try ctx.w("</button>");
    }
    try ctx.w("</div>\n");
}

fn writeIframe(ctx: *Ctx, attrs: []const Attr) std.mem.Allocator.Error!void {
    const src = attr(attrs, "src") orelse "";
    const inline_doc = attr(attrs, "srcDoc") != null;
    const remote = util.starts(src, "https://") or util.starts(src, "http://") or util.starts(src, "//");
    if (!remote) if (std.mem.findScalar(u8, src, ':')) |colon| if (std.mem.findAny(u8, src[0..colon], "/?#") == null) {
        try ctx.warn("skipped an iframe whose src is not http, https or a path", .{});
        return;
    };
    const provider: ?[]const u8 = for ([_][]const u8{ "youtube.com/embed/", "youtube-nocookie.com/embed/", "player.vimeo.com/video/", "loom.com/embed/" }) |p| {
        if (std.mem.find(u8, src, p) != null) break p;
    } else null;
    const plain = ctx.version == 1 or inline_doc or hasClass(attrs, "absolute") or std.mem.find(u8, src, "autoplay=1") != null or
        std.mem.find(u8, src, "controls=0") != null or std.mem.find(u8, src, "enablejsapi=1") != null;
    const title = attr(attrs, "title") orelse "";
    if (provider != null and !plain) {
        // The provider's player, and its cookies, load only after a click.
        try ctx.w("<a class=\"embed\" data-component-item=\"video-embed\" target=\"_blank\" rel=\"noreferrer\" href=\"");
        try ctx.esc(src);
        try ctx.w("\" data-title=\"");
        try ctx.esc(title);
        try ctx.w("\" aria-label=\"Play video");
        if (title.len > 0) {
            try ctx.w(": ");
            try ctx.esc(title);
        }
        try ctx.w("\">");
        if (util.starts(provider.?, "youtube")) {
            const at = std.mem.find(u8, src, provider.?).? + provider.?.len;
            const id = src[at .. std.mem.findAnyPos(u8, src, at, "?&/#") orelse src.len];
            try ctx.w("<img alt=\"\" loading=\"lazy\" referrerpolicy=\"no-referrer\" src=\"https://i.ytimg.com/vi/");
            try ctx.esc(id);
            try ctx.w("/hqdefault.jpg\">");
        }
        try ctx.w("<span class=\"embed-play\">");
        try writeIcon(ctx, "play");
        try ctx.w("</span></a>\n");
        return;
    }
    try ctx.w("<iframe");
    if (provider == null and attr(attrs, "loading") == null) try ctx.w(" loading=\"lazy\"");
    if (inline_doc or !remote) try ctx.w(" sandbox=\"allow-scripts allow-forms allow-popups\"");
    try writeAttrs(ctx, attrs, if (inline_doc or !remote) &.{"sandbox"} else &.{});
    try ctx.w("></iframe>\n");
}

fn writeMark(ctx: *Ctx, attrs: []const Attr, inner: []const u8) std.mem.Allocator.Error!void {
    const tones = [_][]const u8{ "red", "orange", "green", "blue", "violet", "plum" };
    const color = attr(attrs, "color") orelse "";
    const background = attr(attrs, "background") orelse "";
    const has_color = oneOfNames(color, &tones);
    const has_background = oneOfNames(background, &tones) or util.eql(background, "gray");
    try ctx.w("<mark data-component-item=\"highlight\"");
    if (has_color) try ctx.f(" data-color=\"{s}\"", .{color});
    if (has_background) try ctx.f(" data-background=\"{s}\"", .{background});
    // Coloured text alone is not a highlight, so it is not announced as one.
    if (has_color and !has_background) try ctx.w(" role=\"presentation\"") else if (!has_background) try ctx.w(" data-background=\"orange\"");
    try ctx.w(">");
    try renderInline(ctx, try joinLines(ctx.alloc, inner));
    try ctx.w("</mark>");
}

fn wrapBlocks(ctx: *Ctx, tag: []const u8, inner: []const u8) std.mem.Allocator.Error!void {
    try ctx.f("<{s}>", .{tag});
    try renderBlocks(ctx, inner);
    try ctx.f("</{s}>\n", .{tag});
}

fn isFalse(attrs: []const Attr, name: []const u8) bool {
    return util.eql(attr(attrs, name) orelse return false, "false");
}

/// A static site has no reader session, so a rule that needs one hides its
/// content. The text is left out of the HTML, not hidden with CSS.
fn visibleOnWeb(attrs: []const Attr) bool {
    const rule = util.trim(attr(attrs, "for") orelse return false);
    if (util.eql(rule, "humans") or util.eql(rule, "signed-out")) return true;
    // An excludes-only group rule shows to everyone outside those groups.
    return util.starts(rule, "{") and std.mem.find(u8, rule, "excludes") != null and std.mem.find(u8, rule, "includes") == null;
}

/// Markdown is the same for every reader, so text behind a sign-in or a group
/// is never written out, and neither is text under a rule that cannot be read.
pub fn visibleInMarkdown(attrs: []const Attr) bool {
    const rule = util.trim(attr(attrs, "for") orelse return false);
    return util.eql(rule, "agents") or util.eql(rule, "signed-out");
}

/// A string field of an object prop: `title` in `{ title: "Big", date: "2026" }`.
pub fn objectField(object: []const u8, name: []const u8) ?[]const u8 {
    if (!util.starts(object, "{")) return null;
    var i: usize = 1;
    while (i < object.len) {
        i = std.mem.findNonePos(u8, object, i, " \t\r\n,}") orelse return null;
        const colon = std.mem.findScalarPos(u8, object, i, ':') orelse return null;
        const key = std.mem.trim(u8, object[i..colon], " \t\r\n\"'");
        i = std.mem.findNonePos(u8, object, colon + 1, " \t\r\n") orelse return null;
        const quote = object[i];
        if (quote != '"' and quote != '\'' and quote != '`') {
            i = std.mem.findScalarPos(u8, object, i, ',') orelse return null;
            continue;
        }
        const end = std.mem.findScalarPos(u8, object, i + 1, quote) orelse return null;
        if (util.eql(key, name)) return object[i + 1 .. end];
        i = end + 1;
    }
    return null;
}

/// The code inside a `CodeBlock`: plain text, a string, or a template literal.
pub fn codeText(alloc: std.mem.Allocator, inner: []const u8) std.mem.Allocator.Error![]const u8 {
    return std.mem.trim(u8, unquote(stripBraces(try dedent(alloc, inner))), "\n`");
}

/// The end of an `import` or `export` statement, which can span many lines.
pub fn skipStatement(src: []const u8, start: usize) usize {
    var depth: isize = 0;
    var i = start;
    while (i < src.len) {
        const line = util.trim(lineSlice(src, i));
        for (line) |c| switch (c) {
            '(', '[', '{' => depth += 1,
            ')', ']', '}' => depth -= 1,
            else => {},
        };
        i = nextLine(src, i);
        if (depth <= 0 and !util.ends(line, "=>") and !util.ends(line, "=")) return i;
    }
    // Brackets that never balance: drop the first line only.
    return nextLine(src, start);
}

/// Colours end up in a style attribute; anything that could close the
/// declaration makes the value invalid.
fn cssColor(value: []const u8) ?[]const u8 {
    if (value.len == 0 or value.len > 80) return null;
    for (value) |c| if (!(std.ascii.isAlphanumeric(c) or std.mem.findScalar(u8, "#(),.%/ -", c) != null)) return null;
    return value;
}

fn stripBraces(s: []const u8) []const u8 {
    const t = util.trim(s);
    return if (t.len > 1 and t[0] == '{' and t[t.len - 1] == '}') util.trim(t[1 .. t.len - 1]) else std.mem.trim(u8, s, "\n");
}

/// Removes the indentation shared by every non-empty line.
pub fn dedent(alloc: std.mem.Allocator, src: []const u8) std.mem.Allocator.Error![]const u8 {
    var shared: usize = std.math.maxInt(usize);
    var it = std.mem.splitScalar(u8, src, '\n');
    var first = true;
    while (it.next()) |line| {
        defer first = false;
        if (util.trim(line).len == 0) continue;
        // Text that starts right after the tag has no indentation to share.
        if (first and indentOf(line) == 0) continue;
        shared = @min(shared, indentOf(line));
    }
    var out: std.ArrayList(u8) = .empty;
    it.reset();
    while (it.next()) |line| {
        try out.appendSlice(alloc, stripIndent(line, shared));
        if (it.peek() != null) try out.append(alloc, '\n');
    }
    return std.mem.trimEnd(u8, std.mem.trimStart(u8, out.items, "\r\n"), " \t\r\n");
}

fn stripIndent(line: []const u8, n: usize) []const u8 {
    var i: usize = 0;
    var seen: usize = 0;
    while (i < line.len and seen < n) : (i += 1) {
        if (line[i] == ' ') seen += 1 else if (line[i] == '\t') seen += 2 else break;
    }
    return line[i..];
}

fn uniqueId(ctx: *Ctx, text: []const u8) std.mem.Allocator.Error![]const u8 {
    const slug = try util.headingSlug(ctx.alloc, text);
    const seen = ctx.ids.get(slug) orelse 0;
    try ctx.ids.put(slug, seen + 1);
    return if (seen == 0) slug else try std.fmt.allocPrint(ctx.alloc, "{s}-{d}", .{ slug, seen + 1 });
}

fn renderCallout(ctx: *Ctx, kind: Kind, attrs: []const Attr, inner: []const u8) std.mem.Allocator.Error!void {
    const name: []const u8 = switch (kind) {
        .info => "info",
        .warning => "warning",
        .check => "check",
        .danger => "danger",
        .tip => "tip",
        .callout => cssToken(attr(attrs, "variant") orelse if (ctx.version == 1) "info" else "default", "default"),
        else => "note",
    };
    const variant: []const u8 = if (util.eql(name, "warning")) "warning" else if (util.eql(name, "danger")) "destructive" else if (util.eql(name, "check") or util.eql(name, "tip")) "success" else if (util.eql(name, "default")) "default" else "info";
    const preset: []const u8 = if (ctx.version == 1) switch (kind) {
        .warning => "alert-triangle",
        .danger => "alert-circle",
        .check => "check",
        .tip => "lightbulb",
        .callout => if (util.eql(name, "warning")) "alert-triangle" else if (util.eql(name, "danger")) "alert-circle" else if (util.eql(name, "check") or util.eql(name, "tip")) "check" else "info",
        else => "info",
    } else calloutIcon(name);
    const icon = if (attr(attrs, "icon")) |own| try authorIcon(ctx, own, attrs) else preset;
    // Version 2 titles a typed callout with its type.
    const title = attr(attrs, "title") orelse if (ctx.version == 1) null else switch (kind) {
        .note => "Note",
        .info => "Info",
        .warning => "Warning",
        .check => "Check",
        .danger => "Danger",
        .tip => "Tip",
        else => null,
    };
    try ctx.f("<div class=\"callout callout-{s}", .{name});
    if (attr(attrs, "className")) |c| {
        try ctx.w(" ");
        try ctx.esc(c);
    }
    try ctx.f("\" data-component-item=\"alert\" data-variant=\"{s}\" role=\"note\">", .{variant});
    if (icon.len > 0) {
        try ctx.w("<span class=\"callout-icon\" data-component-part=\"callout-icon\" data-component-item=\"alert-icon\">");
        try writeIcon(ctx, icon);
        try ctx.w("</span>");
    }
    try ctx.w("<div class=\"callout-body flow\" data-component-item=\"alert-content\">");
    if (title) |text| {
        try ctx.w("<p class=\"callout-title\" data-component-item=\"alert-title\">");
        try renderInline(ctx, text);
        try ctx.w("</p>");
    }
    try renderBlocks(ctx, inner);
    try ctx.w("</div></div>\n");
}

/// Each type has its own icon, so types that share a variant can be told apart.
fn calloutIcon(name: []const u8) []const u8 {
    if (util.eql(name, "default")) return "";
    if (util.eql(name, "note")) return "callout-note";
    if (util.eql(name, "warning")) return "callout-warning";
    if (util.eql(name, "danger")) return "callout-danger";
    if (util.eql(name, "check")) return "callout-check";
    if (util.eql(name, "tip")) return "callout-tip";
    return "callout-info";
}

fn alertIcon(variant: []const u8) []const u8 {
    if (util.eql(variant, "warning")) return "alert-warning-fill";
    if (util.eql(variant, "destructive")) return "alert-danger-fill";
    if (util.eql(variant, "success")) return "alert-check-fill";
    return "alert-info-fill";
}

fn renderBadge(ctx: *Ctx, attrs: []const Attr, inner: []const u8) std.mem.Allocator.Error!void {
    const color = cssToken(attr(attrs, "color") orelse "gray", "gray");
    const alert = util.eql(color, "info") or util.eql(color, "success") or util.eql(color, "warning") or util.eql(color, "destructive");
    const neutral = [_][]const u8{ "gray", "violet", "sky", "teal", "plum", "crimson" };
    var tinted = true;
    for (neutral) |n| if (util.eql(n, color)) {
        tinted = false;
    };
    if (attr(attrs, "type")) |t| tinted = util.eql(t, "color");
    const shape = cssToken(attr(attrs, "shape") orelse "rounded", "rounded");
    const size = cssToken(attr(attrs, "size") orelse if (ctx.version == 1) "md" else "inline", "inline");
    const href = attr(attrs, "href");
    try ctx.w(if (href != null) "<a" else "<span");
    try ctx.f(" class=\"badge badge-{s} shape-{s} size-{s}", .{ color, shape, size });
    if (attr(attrs, "className")) |c| {
        try ctx.w(" ");
        try ctx.esc(c);
    }
    try ctx.f("\" data-component-item=\"badge\" data-type=\"{s}\"", .{if (tinted) "color" else "default"});
    if (href) |link| {
        try ctx.w(" href=\"");
        try ctx.esc(link);
        try ctx.w("\"");
    }
    try ctx.w(">");
    if (attr(attrs, "icon")) |icon| try writeIcon(ctx, try authorIcon(ctx, icon, attrs)) else if (alert) try writeIcon(ctx, alertIcon(color));
    try ctx.w("<span data-component-item=\"badge-label\">");
    try renderInline(ctx, inner);
    try ctx.w("</span>");
    try ctx.w(if (href != null) "</a>" else "</span>");
}

fn renderTooltip(ctx: *Ctx, attrs: []const Attr, inner: []const u8) std.mem.Allocator.Error!void {
    const body = util.trim(inner);
    const link = body.len > 0 and body[0] == '[' and body[body.len - 1] == ')' and std.mem.findScalar(u8, body[1..], '[') == null;
    // Text mixed with a link gives no single trigger, so there is no tooltip.
    if (!link and hasLink(body)) return renderInline(ctx, body);
    const position = attr(attrs, "iconPosition") orelse "right";
    const icon = !link and !util.eql(position, "none");
    try ctx.w("<span class=\"tip");
    if (link) try ctx.w(" is-link");
    if (attr(attrs, "className")) |c| {
        try ctx.w(" ");
        try ctx.esc(c);
    }
    try ctx.w("\" data-component-item=\"tooltip-trigger\"");
    if (!link) try ctx.w(" tabindex=\"0\"");
    const uid = try ctx.id("tip");
    try ctx.f(" aria-describedby=\"{s}\">", .{uid});
    if (icon and util.eql(position, "left")) try writeTipIcon(ctx);
    try ctx.w("<span class=\"tip-label\">");
    try renderInline(ctx, body);
    try ctx.w("</span>");
    if (icon and !util.eql(position, "left")) try writeTipIcon(ctx);
    try ctx.f("<span class=\"tip-bubble\" role=\"tooltip\" id=\"{s}\" data-component-item=\"tooltip-popup\">", .{uid});
    if (attr(attrs, "headline") orelse attr(attrs, "title")) |headline| {
        try ctx.w("<strong>");
        try ctx.esc(headline);
        try ctx.w("</strong>");
    }
    try ctx.w("<span>");
    try ctx.esc(attr(attrs, "tip") orelse attr(attrs, "description") orelse "");
    try ctx.w("</span>");
    // Version 1 tooltips may carry a link.
    if (attr(attrs, "cta")) |cta| {
        try ctx.w("<a class=\"tip-cta\" href=\"");
        try ctx.esc(attr(attrs, "href") orelse "#");
        try ctx.w("\">");
        try ctx.esc(cta);
        try ctx.w("</a>");
    }
    try ctx.w("</span></span>");
}

fn hasLink(src: []const u8) bool {
    if (std.mem.find(u8, src, "<a ") != null) return true;
    for (src, 0..) |c, i| if (c == '[' and readLink(src, i) != null) return true;
    return false;
}

fn writeTipIcon(ctx: *Ctx) std.mem.Allocator.Error!void {
    if (ctx.version == 1) return;
    try ctx.w("<span class=\"tip-icon\" data-component-item=\"tooltip-trigger-icon\">");
    try writeIcon(ctx, "alert-info-fill");
    try ctx.w("</span>");
}

const TreeNode = struct {
    name: []const u8,
    folder: bool = false,
    open: bool = false,
    openable: bool = true,
    highlight: bool = false,
};

/// A line of the Markdown list form: `- docs/` or `- index.mdx`.
const TreeLine = struct { indent: usize, name: []const u8, folder: bool };

fn renderTree(ctx: *Ctx, attrs: []const Attr, inner: []const u8) std.mem.Allocator.Error!void {
    try openClass(ctx, "ul", "tree", attrs);
    try ctx.w(" data-component-item=\"tree\">\n");
    if (std.mem.find(u8, inner, "<Tree.") != null) {
        try renderBlocks(ctx, inner);
    } else {
        var lines: std.ArrayList(TreeLine) = .empty;
        var it = std.mem.splitScalar(u8, inner, '\n');
        while (it.next()) |line| {
            const marker = listMarker(line) orelse continue;
            var name: std.ArrayList(u8) = .empty;
            for (util.trim(marker.content)) |c| if (c != '`' and c != '*') try name.append(ctx.alloc, c);
            const plain = std.mem.trim(u8, name.items, "_");
            // `__init__.py` keeps its underscores; `_italic_` loses them.
            const label = if (name.items.len == plain.len + 2) plain else name.items;
            const folder = util.ends(label, "/");
            try lines.append(ctx.alloc, .{ .indent = indentOf(line), .name = if (folder) label[0 .. label.len - 1] else label, .folder = folder });
        }
        try renderTreeLines(ctx, lines.items);
    }
    try ctx.w("</ul>\n");
}

fn renderTreeLines(ctx: *Ctx, lines: []const TreeLine) std.mem.Allocator.Error!void {
    var i: usize = 0;
    while (i < lines.len) {
        var end = i + 1;
        while (end < lines.len and lines[end].indent > lines[i].indent) end += 1;
        const nested = end > i + 1;
        try writeTreeNode(ctx, .{ .name = lines[i].name, .folder = nested or lines[i].folder, .open = nested }, "", lines[i + 1 .. end]);
        i = end;
    }
}

fn writeTreeNode(ctx: *Ctx, node: TreeNode, inner: []const u8, lines: []const TreeLine) std.mem.Allocator.Error!void {
    const toggles = node.folder and node.openable;
    try ctx.f("<li class=\"tree-{s}{s}\" data-component-item=\"tree-item\">", .{ if (node.folder) "folder" else "file", if (node.highlight) " is-highlighted" else "" });
    if (toggles) {
        try ctx.f("<details{s}><summary class=\"tree-row\" data-component-item=\"tree-row\">", .{if (node.open) " open" else ""});
    } else try ctx.w("<div class=\"tree-row\" data-component-item=\"tree-row\" tabindex=\"0\">");
    if (node.folder) {
        try ctx.w("<span class=\"tree-ico\" data-component-item=\"tree-folder-icon\"><span class=\"when-closed\">");
        try writeIcon(ctx, "folder");
        try ctx.w("</span><span class=\"when-open\">");
        try writeIcon(ctx, "folder-open");
        try ctx.w("</span></span>");
    } else {
        try ctx.w("<span class=\"tree-ico\" data-component-item=\"tree-file-icon\">");
        try writeIcon(ctx, "file");
        try ctx.w("</span>");
    }
    try ctx.w("<span data-component-item=\"tree-label\">");
    try ctx.esc(node.name);
    try ctx.w("</span>");
    if (node.highlight) try ctx.w("<span class=\"sr-only\">(highlighted)</span>");
    try ctx.w(if (toggles) "</summary>" else "</div>");
    if (node.folder) {
        try ctx.w("<ul>\n");
        if (lines.len > 0) try renderTreeLines(ctx, lines) else try renderBlocks(ctx, inner);
        try ctx.w("</ul>");
    }
    try ctx.w(if (toggles) "</details></li>\n" else "</li>\n");
}

fn renderPrompt(ctx: *Ctx, attrs: []const Attr, inner: []const u8) std.mem.Allocator.Error!void {
    const uid = try ctx.id("prompt");
    const text = try dedent(ctx.alloc, inner);
    try openClass(ctx, "div", "prompt", attrs);
    try ctx.w(" data-component-item=\"prompt\"><div class=\"prompt-top\"><span class=\"prompt-title\" data-component-item=\"prompt-title\">");
    if (attr(attrs, "icon")) |icon| try writeIcon(ctx, try authorIcon(ctx, icon, attrs));
    try renderInline(ctx, attr(attrs, "description") orelse "Prompt");
    try ctx.w("</span><span class=\"split\">");
    try writeCopy(ctx, uid, "Copy prompt", if (ctx.version == 1) "Copy" else "Copy prompt");
    if (std.mem.find(u8, attr(attrs, "actions") orelse "", "cursor") != null) {
        const query = try percentEncode(ctx.alloc, text);
        try ctx.w("<details class=\"menu\"><summary aria-label=\"Open in\">");
        try writeIcon(ctx, "chevrons-up-down");
        try ctx.w("</summary><div class=\"menu-popup\">");
        const targets = [_][2][]const u8{
            .{ "Open in Claude", "https://claude.ai/new?q=" },
            .{ "Open in ChatGPT", "https://chatgpt.com/?prompt=" },
            .{ "Open in Cursor", "cursor://anysphere.cursor-deeplink/prompt?text=" },
        };
        for (targets) |target| try ctx.f("<a href=\"{s}{s}\" target=\"_blank\" rel=\"noreferrer\">{s}</a>", .{ target[1], query, target[0] });
        try ctx.w("</div></details>");
    }
    try ctx.f("</span></div><pre id=\"{s}\" class=\"code-raw prompt-body\" data-component-item=\"prompt-body\">", .{uid});
    try ctx.esc(text);
    try ctx.w("</pre>");
    // Four lines show at first. The script removes the button when the text fits.
    if (ctx.version != 1) {
        try ctx.w("<button type=\"button\" class=\"prompt-more\" aria-expanded=\"false\">");
        try writeIcon(ctx, "plus");
        try ctx.w("<span>Show all</span></button>");
    }
    try ctx.w("</div>\n");
}

pub fn percentEncode(alloc: std.mem.Allocator, s: []const u8) std.mem.Allocator.Error![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    for (s) |c| {
        if (std.ascii.isAlphanumeric(c) or c == '-' or c == '_' or c == '.' or c == '~') try out.append(alloc, c) else try out.print(alloc, "%{X:0>2}", .{c});
    }
    return out.items;
}

fn renderExpandable(ctx: *Ctx, attrs: []const Attr, inner: []const u8) std.mem.Allocator.Error!void {
    // Outside a field an expandable is an accordion with the same title.
    if (ctx.version != 1 and ctx.field_depth == 0) return renderAccordion(ctx, attrs, inner);
    var children: usize = 0;
    for (try splitPieces(ctx.alloc, inner)) |piece| switch (piece) {
        .tag => |tag| switch (classify(tag.name)) {
            .param_field, .response_field, .property => children += 1,
            else => {},
        },
        .text => {},
    };
    const what = attr(attrs, "title") orelse if (children == 0) "details" else try std.fmt.allocPrint(ctx.alloc, "{d} {s}", .{ children, if (children == 1) "child" else "children" });
    const closed = attr(attrs, "closedText") orelse if (ctx.version == 1) what else try std.fmt.allocPrint(ctx.alloc, "Show {s}", .{what});
    const opened = attr(attrs, "openedText") orelse if (ctx.version == 1) what else try std.fmt.allocPrint(ctx.alloc, "Hide {s}", .{what});
    try openClass(ctx, "details", "expandable", attrs);
    if (flagged(attrs, "defaultOpen")) try ctx.w(" open");
    try ctx.w("><summary>");
    if (ctx.version != 1) try writeIcon(ctx, "chevron-right");
    try ctx.w("<span class=\"when-closed\">");
    try renderInline(ctx, closed);
    try ctx.w("</span><span class=\"when-open\">");
    try renderInline(ctx, opened);
    try ctx.w("</span></summary><div class=\"flow\">");
    try renderBlocks(ctx, inner);
    try ctx.w("</div></details>\n");
}

const YearMonth = struct { year: u16, month: u8 };

/// Reads `2026-10-21`, `2026-10`, `October 2026`, `Oct 2026` and `October 21, 2026`.
fn parseMonth(label: []const u8) ?YearMonth {
    const text = util.trim(label);
    if (text.len >= 7 and text[4] == '-') {
        const year = std.fmt.parseInt(u16, text[0..4], 10) catch return null;
        const month = std.fmt.parseInt(u8, text[5..7], 10) catch return null;
        if (month < 1 or month > 12 or (text.len > 7 and std.ascii.isAlphanumeric(text[7]))) return null;
        return .{ .year = year, .month = month };
    }
    const names = [_][]const u8{ "jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec" };
    var words = std.mem.tokenizeAny(u8, text, " ,");
    const first = words.next() orelse return null;
    if (first.len < 3) return null;
    const month: u8 = for (names, 1..) |name, n| {
        if (util.eqlIgnore(first[0..3], name)) break @intCast(n);
    } else return null;
    for (first) |c| if (!std.ascii.isAlphabetic(c) and c != '.') return null;
    var word = words.next() orelse return null;
    if (word.len <= 2) word = words.next() orelse return null;
    if (word.len != 4) return null;
    return .{ .year = std.fmt.parseInt(u16, word, 10) catch return null, .month = month };
}

/// `v2.4.0` and `1.2` are versions; other descriptions are titles.
fn isVersion(text: []const u8) bool {
    const t = if (text.len > 0 and (text[0] == 'v' or text[0] == 'V')) text[1..] else text;
    if (t.len == 0 or !std.ascii.isDigit(t[0]) or std.mem.findScalar(u8, t, '.') == null) return false;
    for (t) |c| if (c == ' ') return false;
    return true;
}

fn tagIterator(tags: []const u8) std.mem.TokenIterator(u8, .any) {
    return std.mem.tokenizeAny(u8, tags, ",[]\"'\n");
}

fn renderChangelog(ctx: *Ctx, updates: []const OpenTagAndInner) std.mem.Allocator.Error!void {
    var dated = true;
    for (updates) |u| if (parseMonth(attr(u.attrs, "label") orelse "") == null) {
        dated = false;
    };
    try ctx.f("<div class=\"changelog{s}\" data-component-item=\"changelog\" data-per-page=\"{d}\" data-tag-match=\"{s}\">\n", .{
        if (dated) " is-dated" else "",
        ctx.options.updates_per_page,
        if (ctx.options.filter_match_all) "all" else "any",
    });
    const ids = try ctx.alloc.alloc([]const u8, updates.len);
    for (updates, ids) |u, *id| {
        const label = attr(u.attrs, "label") orelse "";
        id.* = attr(u.attrs, "id") orelse try uniqueId(ctx, if (label.len > 0) label else "update");
    }
    const tools = updates.len > 1 and !ctx.has_changelog and ctx.version != 1;
    if (tools) try writeChangelogTools(ctx, updates, ids, dated);
    ctx.has_changelog = true;
    var previous: ?YearMonth = null;
    for (updates, 0..) |u, index| {
        const label = attr(u.attrs, "label") orelse "";
        const month = if (dated) parseMonth(label) else null;
        const id = ids[index];
        if (label.len > 0) try ctx.headings.append(ctx.alloc, .{ .level = 2, .id = id, .text = label });
        const own_headings = ctx.headings.items.len;
        const desc = attr(u.attrs, "description");
        const version = desc != null and isVersion(desc.?);
        try openClass(ctx, "article", "update", u.attrs);
        try ctx.w(" id=\"");
        try ctx.esc(id);
        try ctx.w("\" data-component-item=\"changelog-entry\" data-tags=\"");
        var names = tagIterator(attr(u.attrs, "tags") orelse "");
        while (names.next()) |tag| if (util.trim(tag).len > 0) {
            try ctx.w("|");
            try ctx.esc(util.trim(tag));
            try ctx.w("|");
        };
        try ctx.w("\"");
        if (month) |m| try ctx.f(" data-month=\"{d:0>4}-{d:0>2}\"", .{ m.year, m.month });
        if (version) {
            try ctx.w(" data-version=\"");
            try ctx.esc(desc.?);
            try ctx.w("\"");
        }
        try ctx.w("><header>");
        if (month) |m| if (previous == null or previous.?.month != m.month or previous.?.year != m.year) {
            var count: usize = 0;
            for (updates[index..]) |other| {
                const o = parseMonth(attr(other.attrs, "label") orelse "").?;
                if (o.month != m.month or o.year != m.year) break;
                count += 1;
            }
            try ctx.f("<span class=\"update-count\" title=\"{d} {s} this month\">{d}</span>", .{ count, if (count == 1) "update" else "updates", count });
        };
        previous = month;
        try ctx.w("<a class=\"update-label\" data-component-item=\"changelog-date\" href=\"#");
        try ctx.esc(id);
        try ctx.w("\">");
        try ctx.esc(label);
        try ctx.w("</a>");
        var tags = tagIterator(attr(u.attrs, "tags") orelse "");
        const has_tags = tags.peek() != null;
        // Version 1 lists the tags and the description in the date column.
        if (ctx.version == 1) {
            if (has_tags) try writeUpdateTags(ctx, &tags);
            if (desc) |d| {
                try ctx.w("<p>");
                try renderInline(ctx, d);
                try ctx.w("</p>");
            }
        }
        try ctx.w("</header><div class=\"update-body flow\" data-component-item=\"changelog-body\">");
        if (ctx.version != 1 and (desc != null or has_tags)) {
            try ctx.w("<div class=\"update-head\" data-component-item=\"changelog-header\">");
            if (desc) |d| {
                try ctx.f("<span class=\"{s}\" data-component-item=\"{s}\">", .{ if (version) "update-version" else "update-title", if (version) "changelog-version" else "changelog-title" });
                try renderInline(ctx, d);
                try ctx.w("</span>");
            }
            if (has_tags) try writeUpdateTags(ctx, &tags);
            try ctx.w("</div>\n");
        }
        try renderBlocks(ctx, u.inner);
        try ctx.w("</div></article>\n");
        try addFeedEntries(ctx, u, id, ctx.headings.items[own_headings..]);
    }
    if (tools) try ctx.f("<p class=\"log-status\" role=\"status\" data-changelog-status>Showing {d} of {d} updates</p>\n", .{ updates.len, updates.len });
    try ctx.w("</div>\n");
}

fn writeUpdateTags(ctx: *Ctx, tags: *std.mem.TokenIterator(u8, .any)) std.mem.Allocator.Error!void {
    try ctx.w("<span class=\"update-tags\" data-component-item=\"changelog-tags\">");
    while (tags.next()) |tag| {
        const item = util.trim(tag);
        if (item.len == 0) continue;
        if (ctx.version == 1) try ctx.w("<span>") else try ctx.w("<span class=\"badge badge-gray\" data-component-item=\"badge\">");
        try ctx.esc(item);
        try ctx.w("</span>");
    }
    try ctx.w("</span>");
}

/// `rss` gives the one entry of an update. Without it every heading is an
/// entry, and an update without headings is one entry named by its label.
fn addFeedEntries(ctx: *Ctx, update: OpenTagAndInner, id: []const u8, headings: []const Heading) std.mem.Allocator.Error!void {
    const label = attr(update.attrs, "label") orelse "";
    const rss = attr(update.attrs, "rss") orelse "";
    const own_date = objectField(rss, "date") orelse "";
    const date = if (feed.parseDate(own_date) != null) own_date else try labelDate(ctx.alloc, label);
    const title = objectField(rss, "title");
    const description = objectField(rss, "description");
    if (title != null or description != null) return ctx.feed.append(ctx.alloc, .{ .id = id, .title = title orelse label, .description = description orelse "", .date = date });

    var text: std.ArrayList(u8) = .empty;
    var entry: ?FeedEntry = null;
    var next: usize = 0;
    var it = std.mem.splitScalar(u8, try feedText(ctx.alloc, update.inner), '\n');
    while (it.next()) |raw| {
        const line = util.trim(raw);
        const hashes = std.mem.findNone(u8, line, "#") orelse 0;
        const heading = if (hashes > 0 and hashes <= 6 and line[hashes] == ' ') util.trim(line[hashes..]) else {
            try text.appendSlice(ctx.alloc, raw);
            try text.append(ctx.alloc, '\n');
            continue;
        };
        // Text above the first heading goes with that heading.
        if (entry) |*done| {
            done.description = util.trim(text.items);
            try ctx.feed.append(ctx.alloc, done.*);
            text = .empty;
        }
        entry = .{ .id = id, .title = heading, .date = date };
        while (next < headings.len) {
            next += 1;
            if (util.eql(try plainText(ctx.alloc, headings[next - 1].text), try plainText(ctx.alloc, heading))) {
                entry.?.id = headings[next - 1].id;
                break;
            }
        }
        entry.?.title = try plainText(ctx.alloc, heading);
    }
    var last = entry orelse FeedEntry{ .id = id, .title = label, .date = date };
    last.description = util.trim(text.items);
    try ctx.feed.append(ctx.alloc, last);
}

/// Feed text is Markdown only: components, HTML, code blocks and inline code are left out.
fn feedText(alloc: std.mem.Allocator, src: []const u8) std.mem.Allocator.Error![]const u8 {
    const text = try dedent(alloc, src);
    var out: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    var line_start = true;
    while (i < text.len) {
        if (line_start) if (fenceAt(lineSlice(text, i))) |open| {
            i = nextLine(text, i);
            while (i < text.len) {
                const close = fenceAt(lineSlice(text, i));
                i = nextLine(text, i);
                if (close) |c| if (c.mark == open.mark and c.len >= open.len and c.info.len == 0) break;
            }
            continue;
        };
        line_start = text[i] == '\n';
        if (text[i] == '`') {
            const from = std.mem.findNonePos(u8, text, i, "`") orelse text.len;
            if (std.mem.findPos(u8, text, from, text[i..from])) |end| {
                i = end + (from - i);
                continue;
            }
        }
        if (text[i] == '<') if (try parseOpenTag(alloc, text[i..])) |tag| {
            i += tag.after;
            if (!tag.self_close and !isVoid(tag.name)) if (findClose(text[i..], tag.name)) |close| {
                i += close.after;
            };
            continue;
        };
        try out.append(alloc, text[i]);
        i += 1;
    }
    return out.items;
}

/// The date in a label as `YYYY-MM-DD`, or `YYYY-MM` when it names no day.
fn labelDate(alloc: std.mem.Allocator, label: []const u8) std.mem.Allocator.Error![]const u8 {
    const month = parseMonth(label) orelse return "";
    const text = util.trim(label);
    if (text[4] == '-') return if (text.len >= 10 and feed.parseDate(text[0..10]) != null) text[0..10] else text[0..7];
    var words = std.mem.tokenizeAny(u8, text, " ,");
    _ = words.next();
    const day = std.fmt.parseInt(u8, words.next() orelse "", 10) catch 0;
    if (day > 0) {
        const full = try std.fmt.allocPrint(alloc, "{d:0>4}-{d:0>2}-{d:0>2}", .{ month.year, month.month, day });
        if (feed.parseDate(full) != null) return full;
    }
    return std.fmt.allocPrint(alloc, "{d:0>4}-{d:0>2}", .{ month.year, month.month });
}

fn writeFilterBoxes(ctx: *Ctx, title: []const u8, name: []const u8, values: []const []const u8) std.mem.Allocator.Error!void {
    if (values.len == 0) return;
    try ctx.f("<fieldset><legend>{s}</legend>", .{title});
    for (values) |value| {
        try ctx.f("<label><input type=\"checkbox\" name=\"{s}\" value=\"", .{name});
        try ctx.esc(value);
        try ctx.w("\"> ");
        try ctx.esc(value);
        try ctx.w("</label>");
    }
    try ctx.w("</fieldset>");
}

/// Search, filters and, without months to filter by, a list to jump from.
/// Hidden until the script that drives them runs.
fn writeChangelogTools(ctx: *Ctx, updates: []const OpenTagAndInner, ids: []const []const u8, dated: bool) std.mem.Allocator.Error!void {
    var seen: std.ArrayList([]const u8) = .empty;
    var versions: std.ArrayList([]const u8) = .empty;
    var months: std.ArrayList(YearMonth) = .empty;
    next: for (updates) |u| {
        var tags = tagIterator(attr(u.attrs, "tags") orelse "");
        while (tags.next()) |raw| {
            const tag = util.trim(raw);
            if (tag.len > 0 and !oneOfNames(tag, seen.items)) try seen.append(ctx.alloc, tag);
        }
        const desc = attr(u.attrs, "description") orelse "";
        if (isVersion(desc) and !oneOfNames(desc, versions.items)) try versions.append(ctx.alloc, desc);
        if (dated) {
            const month = parseMonth(attr(u.attrs, "label") orelse "").?;
            for (months.items) |m| if (m.year == month.year and m.month == month.month) continue :next;
            try months.append(ctx.alloc, month);
        }
    }
    try ctx.w("<div class=\"log-tools\" data-changelog-tools hidden><label class=\"log-search\"><input type=\"search\" placeholder=\"Search changelog\" aria-label=\"Search changelog\">");
    try writeIcon(ctx, "search");
    try ctx.w("</label>");
    if (!dated) {
        try ctx.w("<label class=\"btn log-jump\"><select aria-label=\"Jump to an update\"><option value=\"\">Jump to</option>");
        for (updates, ids) |u, id| {
            try ctx.w("<option value=\"");
            try ctx.esc(id);
            try ctx.w("\">");
            try ctx.esc(attr(u.attrs, "label") orelse id);
            try ctx.w("</option>");
        }
        try ctx.w("</select>");
        try writeIcon(ctx, "chevrons-up-down");
        try ctx.w("</label>");
    }
    if (seen.items.len + versions.items.len + months.items.len > 0) {
        try ctx.w("<details class=\"menu\"><summary class=\"btn\">");
        try writeIcon(ctx, "filter");
        try ctx.w("<span>Filter</span></summary><div class=\"menu-popup\">");
        try writeFilterBoxes(ctx, "Tags", "tag", seen.items);
        try writeFilterBoxes(ctx, "Version", "version", versions.items);
        if (months.items.len > 0) {
            const names = [_][]const u8{ "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" };
            try ctx.w("<fieldset><legend>Date</legend><label><input type=\"radio\" name=\"month\" value=\"\" checked> Any month</label>");
            for (months.items) |m| try ctx.f("<label><input type=\"radio\" name=\"month\" value=\"{d:0>4}-{d:0>2}\"> {s} {d}</label>", .{ m.year, m.month, names[m.month - 1], m.year });
            try ctx.w("</fieldset>");
        }
        try ctx.w("</div></details>");
    }
    try ctx.w("</div>\n");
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

fn renderColorItem(ctx: *Ctx, attrs: []const Attr) std.mem.Allocator.Error!void {
    const value = attr(attrs, "value") orelse "";
    try ctx.w("<button type=\"button\" class=\"color-item\" data-component-item=\"color-palette-item\" data-copy-text=\"");
    try ctx.esc(value);
    try ctx.w("\" title=\"Copy value\"");
    // An invalid colour leaves an empty tile.
    if (cssColor(value)) |c| try ctx.f(" style=\"--c:{s}\"", .{c});
    try ctx.w("><span class=\"color-chip\"></span>");
    if (attr(attrs, "name")) |n| if (n.len > 0) {
        try ctx.w("<span class=\"color-name\">");
        try ctx.esc(n);
        try ctx.w("</span>");
    };
    try ctx.w("<code>");
    try ctx.esc(value);
    try ctx.w("</code></button>\n");
}

fn cssToken(s: []const u8, fallback: []const u8) []const u8 {
    if (s.len == 0 or s.len > 32) return fallback;
    for (s) |c| if (!(std.ascii.isAlphanumeric(c) or c == '-')) return fallback;
    return s;
}

fn cardVariant(attrs: []const Attr) []const u8 {
    const v = attr(attrs, "variant") orelse return "background";
    if (util.eql(v, "plain")) return "plain";
    if (util.eql(v, "separator")) return "separator";
    return "background";
}

fn renderCard(ctx: *Ctx, attrs: []const Attr, inner: []const u8) std.mem.Allocator.Error!void {
    const href = attr(attrs, "href");
    const cta = attr(attrs, "cta");
    const linked = href != null and cta == null;
    const external = if (href) |h| util.starts(h, "http://") or util.starts(h, "https://") else false;
    const horizontal = flagged(attrs, "horizontal");
    try ctx.w(if (linked) "<a" else "<div");
    try ctx.w(" class=\"card");
    if (horizontal) try ctx.w(" horizontal");
    const img = attr(attrs, "img");
    if (img != null) try ctx.w(" has-img");
    if (attr(attrs, "className")) |c| {
        try ctx.w(" ");
        try ctx.esc(c);
    }
    try ctx.f("\" data-component-item=\"card\" data-variant=\"{s}\"", .{ctx.card_variant orelse cardVariant(attrs)});
    if (linked) {
        try ctx.w(" href=\"");
        try ctx.esc(href.?);
        try ctx.w("\"");
        if (external) try ctx.w(" target=\"_blank\" rel=\"noreferrer\"");
    }
    try ctx.w(">");
    if (img) |src| {
        try ctx.w("<img class=\"card-img\" alt=\"\" src=\"");
        try ctx.esc(src);
        try ctx.w("\">");
    } else if (attr(attrs, "icon")) |icon| {
        try ctx.w("<span class=\"card-icon\" data-component-item=\"card-icon\"");
        if (attr(attrs, "color")) |color| if (cssColor(color)) |c| try ctx.f(" style=\"color:{s}\"", .{c});
        try ctx.w(">");
        try writeIcon(ctx, try authorIcon(ctx, icon, attrs));
        try ctx.w("</span>");
    }
    try ctx.w("<div class=\"card-body\" data-component-item=\"card-content\">");
    if (attr(attrs, "title")) |title| {
        try ctx.w("<div class=\"card-title\" data-component-item=\"card-title\">");
        try renderInline(ctx, title);
        try ctx.w("</div>");
    }
    if (util.trim(inner).len > 0) {
        try ctx.w("<div class=\"card-copy flow\" data-component-item=\"card-description\">");
        // A linked card is one anchor, and anchors cannot nest.
        const nested = ctx.in_link;
        ctx.in_link = linked;
        try renderBlocks(ctx, inner);
        ctx.in_link = nested;
        try ctx.w("</div>");
    }
    if (cta) |label| {
        try ctx.w("<div class=\"card-cta\" data-component-item=\"card-footer\">");
        if (href) |h| {
            try ctx.w("<a href=\"");
            try ctx.esc(h);
            try ctx.w(if (external) "\" target=\"_blank\" rel=\"noreferrer\"><span class=\"link-label\">" else "\"><span class=\"link-label\">");
            try ctx.esc(label);
            try ctx.w("</span>");
            if (ctx.version != 1) try writeIcon(ctx, if (external) "arrow-up-right" else "chevron-right");
            try ctx.w("</a>");
        } else try ctx.esc(label);
        try ctx.w("</div>");
    }
    try ctx.w(if (linked) "</div></a>\n" else "</div></div>\n");
}

fn oneOf(value: ?[]const u8, choices: []const []const u8) []const u8 {
    if (value) |v| for (choices) |c| if (util.eql(c, v)) return c;
    return choices[0];
}

fn renderSteps(ctx: *Ctx, attrs: []const Attr, inner: []const u8) std.mem.Allocator.Error!void {
    const pieces = try splitPieces(ctx.alloc, inner);
    const variant = oneOf(attr(attrs, "variant"), &.{ "timeline", "divided" });
    const divided = util.eql(variant, "divided");
    try openClass(ctx, "ol", "steps", attrs);
    try ctx.f(" data-component-item=\"steps\" data-variant=\"{s}\" data-marker=\"{s}\" data-line=\"{s}\"", .{
        variant,
        oneOf(attr(attrs, "marker"), &.{ "box", "circle", "dot", "number" }),
        oneOf(attr(attrs, "line"), &.{ "solid", "dashed" }),
    });
    if (divided and flagged(attrs, "background")) try ctx.w(" data-background");
    try ctx.w(">\n");
    const size = attr(attrs, "titleSize") orelse "p";
    var n: usize = std.fmt.parseInt(usize, attr(attrs, "start") orelse "1", 10) catch 1;
    var any = false;
    for (pieces) |piece| switch (piece) {
        .tag => |tag| if (classify(tag.name) == .step) {
            any = true;
            try renderStep(ctx, tag.attrs, tag.inner, n, size, divided);
            n += 1;
        },
        .text => {},
    };
    if (!any) try renderStep(ctx, &.{}, inner, n, size, divided);
    try ctx.w("</ol>\n");
}

fn renderStep(ctx: *Ctx, attrs: []const Attr, inner: []const u8, n: usize, size: []const u8, padded: bool) std.mem.Allocator.Error!void {
    const title = attr(attrs, "title");
    const id = if (attr(attrs, "id")) |custom| custom else if (title) |t| try uniqueId(ctx, try plainText(ctx.alloc, t)) else null;
    try openClass(ctx, "li", "step", attrs);
    if (id) |value| {
        try ctx.w(" id=\"");
        try ctx.esc(value);
        try ctx.w("\"");
    }
    try ctx.w(" data-component-item=\"steps-item\"><span class=\"step-index\" data-component-item=\"steps-marker\">");
    if (attr(attrs, "icon")) |icon| {
        try writeIcon(ctx, try authorIcon(ctx, icon, attrs));
    } else {
        const number = if (attr(attrs, "stepNumber")) |num| std.fmt.parseInt(usize, num, 10) catch n else n;
        if (padded and number < 10) try ctx.w("0");
        try ctx.f("{d}", .{number});
    }
    try ctx.w("</span><div class=\"step-body flow\" data-component-item=\"steps-content\">");
    if (title) |text| {
        const chosen = oneOf(attr(attrs, "titleSize") orelse size, &.{ "p", "h2", "h3", "h4" });
        // Version 1 always titles a step with an h3.
        const tag = if (ctx.version == 1 and util.eql(chosen, "p")) "h3" else chosen;
        if (chosen[0] == 'h') if (id) |value| {
            try ctx.headings.append(ctx.alloc, .{ .level = chosen[1] - '0', .id = value, .text = try plainText(ctx.alloc, text) });
        };
        try ctx.f("<{s} class=\"step-title\" data-component-item=\"steps-title\">", .{tag});
        try renderInline(ctx, text);
        if (id) |value| if (!flagged(attrs, "noAnchor") and ctx.version != 1) {
            try ctx.w("<a class=\"anchor\" data-component-item=\"steps-anchor\" aria-label=\"Link to this step\" href=\"#");
            try ctx.esc(value);
            try ctx.w("\">#</a>");
        };
        try ctx.f("</{s}>", .{tag});
    }
    if (attr(attrs, "description")) |desc| {
        try ctx.w("<p class=\"step-desc\">");
        try renderInline(ctx, desc);
        try ctx.w("</p>");
    }
    try renderBlocks(ctx, inner);
    try ctx.w("</div></li>\n");
}

/// Inline Markdown without its markers, for ids and the table of contents.
pub fn plainText(alloc: std.mem.Allocator, src: []const u8) std.mem.Allocator.Error![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    while (i < src.len) : (i += 1) {
        if (src[i] == '*' or src[i] == '`') continue;
        if (src[i] == '[') if (readLink(src, i)) |link| {
            try out.appendSlice(alloc, try plainText(alloc, link.text));
            i = link.after - 1;
            continue;
        };
        try out.append(alloc, src[i]);
    }
    return out.items;
}

fn renderTabs(ctx: *Ctx, child: Kind, class: []const u8, attrs: []const Attr, inner: []const u8) std.mem.Allocator.Error!void {
    var tabs: std.ArrayList(OpenTagAndInner) = .empty;
    for (try splitPieces(ctx.alloc, inner)) |piece| switch (piece) {
        .tag => |tag| if (classify(tag.name) == child) try tabs.append(ctx.alloc, tag),
        .text => {},
    };
    if (tabs.items.len == 0) return;
    const chosen = @min(std.fmt.parseInt(usize, attr(attrs, "defaultTabIndex") orelse "0", 10) catch 0, tabs.items.len - 1);
    const gid = try ctx.id("tabs");
    try openClass(ctx, "div", try std.fmt.allocPrint(ctx.alloc, "tabs{s}", .{class}), attrs);
    try ctx.f(" data-component-item=\"tabs\" data-tabs=\"{s}\"", .{gid});
    if (isFalse(attrs, "sync")) try ctx.w(" data-sync=\"false\"");
    if (flagged(attrs, "borderBottom")) try ctx.w(" data-border");
    try ctx.w("><div class=\"tab-bar\" role=\"tablist\" data-component-item=\"tabs-list\">");
    for (tabs.items, 0..) |tab, index| {
        const title = attr(tab.attrs, "title") orelse "Tab";
        const label = try plainText(ctx.alloc, title);
        try writeTabButton(ctx, gid, index, index == chosen, label, attr(tab.attrs, "id") orelse try util.headingSlug(ctx.alloc, label));
        if (attr(tab.attrs, "icon")) |icon| try writeIcon(ctx, try authorIcon(ctx, icon, tab.attrs));
        try ctx.w("<span>");
        try renderInline(ctx, title);
        try ctx.w("</span></button>");
    }
    try ctx.w("</div>");
    for (tabs.items, 0..) |tab, index| {
        try writeTabPanel(ctx, gid, index, index == chosen, attr(tab.attrs, "className"));
        try renderBlocks(ctx, tab.inner);
        try ctx.w("</div>");
    }
    try ctx.w("</div>\n");
}

fn writeTabButton(ctx: *Ctx, gid: []const u8, index: usize, on: bool, label: []const u8, hash: []const u8) std.mem.Allocator.Error!void {
    try ctx.f("<button type=\"button\" role=\"tab\" id=\"{s}-t{d}\" aria-controls=\"{s}-p{d}\" aria-selected=\"{s}\" tabindex=\"{s}\" data-tab=\"{d}\" class=\"{s}\" data-component-item=\"tabs-tab\" data-label=\"", .{ gid, index, gid, index, if (on) "true" else "false", if (on) "0" else "-1", index, if (on) "is-active" else "" });
    try ctx.esc(label);
    try ctx.w("\" data-hash=\"");
    try ctx.esc(hash);
    try ctx.w("\">");
}

fn writeTabPanel(ctx: *Ctx, gid: []const u8, index: usize, on: bool, class: ?[]const u8) std.mem.Allocator.Error!void {
    try ctx.f("<div role=\"tabpanel\" id=\"{s}-p{d}\" aria-labelledby=\"{s}-t{d}\" data-panel=\"{d}\" data-component-item=\"tabs-panel\" class=\"tab-panel flow{s}", .{ gid, index, gid, index, index, if (on) " is-active" else "" });
    if (class) |c| {
        try ctx.w(" ");
        try ctx.esc(c);
    }
    try ctx.w("\">\n");
}

fn renderAccordions(ctx: *Ctx, attrs: []const Attr, inner: []const u8) std.mem.Allocator.Error!void {
    try openClass(ctx, "div", "accordions", attrs);
    try ctx.w(" data-component-item=\"accordion\">\n");
    for (try splitPieces(ctx.alloc, inner)) |piece| switch (piece) {
        .tag => |tag| if (classify(tag.name) == .accordion) try renderAccordion(ctx, tag.attrs, tag.inner),
        .text => {},
    };
    try ctx.w("</div>\n");
}

fn renderAccordion(ctx: *Ctx, attrs: []const Attr, inner: []const u8) std.mem.Allocator.Error!void {
    const title = attr(attrs, "title") orelse "Details";
    const id = attr(attrs, "id") orelse try uniqueId(ctx, try plainText(ctx.alloc, title));
    try openClass(ctx, "details", "accordion", attrs);
    try ctx.w(" id=\"");
    try ctx.esc(id);
    try ctx.w("\" data-component-item=\"accordion-item\"");
    if (flagged(attrs, "defaultOpen")) try ctx.w(" open");
    try ctx.w("><summary data-component-item=\"accordion-trigger\">");
    if (ctx.version != 1) {
        try ctx.w("<span class=\"accordion-mark\">");
        try writeIcon(ctx, "chevron-right");
        try ctx.w("</span>");
    }
    if (attr(attrs, "icon")) |icon| try writeIcon(ctx, try authorIcon(ctx, icon, attrs));
    try ctx.w("<span data-component-item=\"accordion-title\">");
    try renderInline(ctx, title);
    if (attr(attrs, "description")) |desc| {
        try ctx.w("<small class=\"accordion-desc\" data-component-item=\"accordion-description\">");
        try ctx.esc(desc);
        try ctx.w("</small>");
    }
    try ctx.w("</span></summary><div class=\"flow\" data-component-item=\"accordion-panel\">");
    // Fields inside an accordion start a new nesting of their own.
    const depth = ctx.field_depth;
    ctx.field_depth = 0;
    try renderBlocks(ctx, inner);
    ctx.field_depth = depth;
    try ctx.w("</div></details>\n");
}

fn renderCodeGroup(ctx: *Ctx, attrs: []const Attr, inner: []const u8) std.mem.Allocator.Error!void {
    var fences: std.ArrayList(struct { opts: FenceOpts, code: []const u8 }) = .empty;
    var i: usize = 0;
    while (i < inner.len) {
        i = skipBlank(inner, i);
        if (i >= inner.len) break;
        if (fenceAt(lineSlice(inner, i)) == null) {
            i = nextLine(inner, i);
            continue;
        }
        const fence = try readFence(ctx, inner, i);
        i = fence.after;
        try fences.append(ctx.alloc, .{ .opts = try parseFenceInfo(ctx.alloc, fence.info), .code = fence.body });
    }
    if (fences.items.len == 0) return renderBlocks(ctx, inner);
    // One block needs no tabs.
    if (fences.items.len == 1 and ctx.version != 1) return writeCode(ctx, fences.items[0].code, fences.items[0].opts);
    const gid = try ctx.id("cg");
    const dropdown = flagged(attrs, "dropdown");
    try openClass(ctx, "div", if (dropdown) "tabs code-group is-dropdown" else "tabs code-group", attrs);
    try ctx.f(" data-component-item=\"code-block\" data-tabs=\"{s}\">", .{gid});
    if (dropdown) {
        try ctx.w("<label class=\"code-select\"><select aria-label=\"Language\">");
        for (fences.items, 0..) |fence, idx| {
            try ctx.f("<option value=\"{d}\">", .{idx});
            try ctx.esc(if (fence.opts.lang.len > 0) languageName(fence.opts.lang) else fenceLabel(fence.opts));
            try ctx.w("</option>");
        }
        try ctx.w("</select>");
        try writeIcon(ctx, "chevrons-up-down");
        try ctx.w("</label>");
    }
    try ctx.f("<div class=\"tab-bar\" role=\"tablist\"{s}>", .{if (dropdown) " hidden" else ""});
    for (fences.items, 0..) |fence, idx| {
        const label = fenceLabel(fence.opts);
        try writeTabButton(ctx, gid, idx, idx == 0, label, "");
        if (fence.opts.icon.len > 0) try writeIcon(ctx, try authorIcon(ctx, fence.opts.icon, &.{}));
        try ctx.w("<span>");
        try ctx.esc(label);
        try ctx.w("</span></button>");
    }
    try ctx.w("</div>");
    for (fences.items, 0..) |fence, idx| {
        try writeTabPanel(ctx, gid, idx, idx == 0, null);
        var opts = fence.opts;
        opts.beside = false;
        try writeCode(ctx, fence.code, opts);
        try ctx.w("</div>");
    }
    try ctx.w("</div>\n");
}

fn languageName(lang: []const u8) []const u8 {
    const names = [_][2][]const u8{
        .{ "curl", "cURL" },     .{ "bash", "Bash" }, .{ "sh", "Shell" },              .{ "javascript", "JavaScript" }, .{ "js", "JavaScript" },
        .{ "python", "Python" }, .{ "py", "Python" }, .{ "typescript", "TypeScript" }, .{ "ts", "TypeScript" },         .{ "json", "JSON" },
        .{ "go", "Go" },         .{ "rust", "Rust" }, .{ "ruby", "Ruby" },             .{ "php", "PHP" },               .{ "java", "Java" },
        .{ "zig", "Zig" },       .{ "yaml", "YAML" },
    };
    for (names) |name| if (util.eqlIgnore(name[0], lang)) return name[1];
    return lang;
}

fn fenceLabel(opts: FenceOpts) []const u8 {
    return if (opts.filename.len > 0) opts.filename else if (opts.lang.len > 0) opts.lang else "text";
}

fn renderField(ctx: *Ctx, attrs: []const Attr, inner: []const u8, response: bool) std.mem.Allocator.Error!void {
    var field = Field{
        .name = attr(attrs, "name") orelse "",
        .type = attr(attrs, "type") orelse "",
        .required = flagged(attrs, "required"),
        .deprecated = flagged(attrs, "deprecated"),
        .default = attr(attrs, "default"),
        .pre = attr(attrs, "pre") orelse "",
        .post = attr(attrs, "post") orelse "",
    };
    if (!response) {
        const locations = [_][]const u8{ "path", "query", "body", "header" };
        for (locations) |key| if (attr(attrs, key)) |value| if (value.len > 0) {
            field.location = key;
            field.name = value;
        };
        if (attr(attrs, "location")) |location| field.location = cssToken(location, "");
    }
    try openClass(ctx, "div", if (response) "field response" else "field", attrs);
    try ctx.w(" data-component-item=\"api-field\">");
    try writeFieldHead(ctx.out, ctx.alloc, field);
    if (util.trim(inner).len > 0) {
        try ctx.w("<div class=\"field-body flow\">");
        ctx.field_depth += 1;
        try renderBlocks(ctx, inner);
        ctx.field_depth -= 1;
        try ctx.w("</div>");
    }
    try ctx.w("</div>\n");
}

/// The name row of a parameter or response field. API reference pages use it too.
pub const Field = struct {
    name: []const u8,
    type: []const u8 = "",
    location: []const u8 = "",
    required: bool = false,
    deprecated: bool = false,
    default: ?[]const u8 = null,
    pre: []const u8 = "",
    post: []const u8 = "",
};

pub fn writeFieldHead(out: *std.ArrayList(u8), alloc: std.mem.Allocator, field: Field) std.mem.Allocator.Error!void {
    try out.appendSlice(alloc, "<div class=\"field-head\">");
    try writePills(out, alloc, field.pre);
    try out.appendSlice(alloc, "<code class=\"field-name\" data-component-item=\"field-name\">");
    try util.appendEscaped(out, alloc, field.name);
    try out.appendSlice(alloc, "</code>");
    try writePills(out, alloc, field.post);
    if (field.type.len > 0) {
        try out.appendSlice(alloc, "<span class=\"field-type\">");
        try util.appendEscaped(out, alloc, field.type);
        try out.appendSlice(alloc, "</span>");
    }
    if (field.location.len > 0) {
        try out.appendSlice(alloc, "<span class=\"field-loc\">");
        try util.appendEscaped(out, alloc, field.location);
        try out.appendSlice(alloc, "</span>");
    }
    if (field.required) try out.appendSlice(alloc, "<span class=\"field-flag\">required</span>");
    if (field.deprecated) try out.appendSlice(alloc, "<span class=\"field-flag deprecated\">deprecated</span>");
    if (field.default) |d| {
        try out.appendSlice(alloc, "<span class=\"field-default\">");
        try util.appendEscaped(out, alloc, d);
        try out.appendSlice(alloc, "</span>");
    }
    try out.appendSlice(alloc, "</div>");
}

fn writePills(out: *std.ArrayList(u8), alloc: std.mem.Allocator, list: []const u8) std.mem.Allocator.Error!void {
    var it = tagIterator(list);
    while (it.next()) |pill| {
        const item = util.trim(pill);
        if (item.len == 0) continue;
        try out.appendSlice(alloc, "<span class=\"field-pill\">");
        try util.appendEscaped(out, alloc, item);
        try out.appendSlice(alloc, "</span>");
    }
}

fn openClass(ctx: *Ctx, tag: []const u8, class: []const u8, attrs: []const Attr) std.mem.Allocator.Error!void {
    try ctx.f("<{s} class=\"{s}", .{ tag, class });
    if (attr(attrs, "className")) |c| {
        try ctx.w(" ");
        try ctx.esc(c);
    }
    try ctx.w("\"");
}

/// An icon an author chose, from the library of the site. The names OpenMint
/// uses for its own controls go to `writeIcon` directly.
fn authorIcon(ctx: *Ctx, value: []const u8, attrs: []const Attr) std.mem.Allocator.Error![]const u8 {
    if (value.len == 0) return "";
    const found = try icons.resolve(ctx.alloc, ctx.options.icon_library, value, attr(attrs, "iconType") orelse "");
    if (!found.known) try ctx.warn("no icon named \"{s}\"", .{value});
    return found.value;
}

fn writeIcon(ctx: *Ctx, name: []const u8) std.mem.Allocator.Error!void {
    try writeIconStyled(ctx, name, "", null);
}

fn writeIconStyled(ctx: *Ctx, name: []const u8, css: []const u8, class: ?[]const u8) std.mem.Allocator.Error!void {
    if (name.len == 0) return;
    try ctx.w("<span class=\"ico");
    if (class) |c| {
        try ctx.w(" ");
        try ctx.esc(c);
    }
    try ctx.w("\" data-component-item=\"icon\" aria-hidden=\"true\"");
    if (css.len > 0) try ctx.f(" style=\"{s}\"", .{css});
    try ctx.w(">");
    try icons.write(ctx.out, ctx.alloc, name);
    try ctx.w("</span>");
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
        if (src[i] == '$') if (formulaEnd(src, i)) |end| {
            try ctx.w("<span data-component-item=\"formula-inline\">");
            try ctx.esc(src[i + 1 .. end]);
            try ctx.w("</span>");
            try ctx.text(src[i + 1 .. end]);
            i = end + 1;
            continue;
        };
        if (src[i] == '<') {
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
                try writeImage(ctx, &.{ .{ .name = "alt", .value = link.text, .flag = false }, .{ .name = "src", .value = link.href, .flag = false } }, false);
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
    if (ctx.in_link) return renderInline(ctx, text);
    const external = util.starts(href, "http://") or util.starts(href, "https://");
    try ctx.w("<a class=\"link\" data-component-item=\"link\" href=\"");
    try ctx.esc(href);
    try ctx.w("\"");
    if (external) try ctx.w(" target=\"_blank\" rel=\"noreferrer\"");
    try ctx.w("><span class=\"link-label\" data-component-item=\"link-label\">");
    if (inline_text) {
        ctx.in_link = true;
        defer ctx.in_link = false;
        try renderInline(ctx, text);
    } else {
        try ctx.esc(text);
        try ctx.text(text);
    }
    try ctx.w("</span>");
    if (external and ctx.version != 1) {
        try ctx.w("<span class=\"link-end\" data-component-item=\"link-end-icon\">");
        try writeIcon(ctx, "arrow-up-right");
        try ctx.w("</span>");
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

pub fn normalizeSnippet(path: []const u8) []const u8 {
    var s = path;
    if (util.starts(s, "/")) s = s[1..];
    if (util.starts(s, "./")) s = s[2..];
    return s;
}

pub fn preprocess(alloc: std.mem.Allocator, src: []const u8, variables: []const Variable) ![]u8 {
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

fn expectHas(hay: []const u8, needle: []const u8) !void {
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
    try expectHas(doc.html, "id=\"install-openmint\"");
    try expectHas(doc.html, "data-component-item=\"list-item\"");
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

test "changelog" {
    const gpa = std.testing.allocator;
    var doc = try render(gpa,
        \\<Update label="October 21, 2026 · 10:00" description="v2.0" tags={["API", "CLI"]}>
        \\  Intro with `code`.
        \\
        \\  ## First **thing**
        \\
        \\  Text. <Badge>New</Badge>
        \\
        \\  ```sh
        \\  # not a heading
        \\  ```
        \\
        \\  ## Second
        \\</Update>
        \\
        \\<Update label="2026-09" rss={{ title: "Big, bold", description: "All new", date: "2026-09-04" }}>
        \\  ## Hidden from the feed
        \\</Update>
    , .{ .updates_per_page = 1, .filter_match_all = true });
    defer doc.deinit(gpa);
    for ([_][]const u8{ "data-per-page=\"1\" data-tag-match=\"all\"", "data-month=\"2026-10\" data-version=\"v2.0\"", "value=\"2026-09\"> September 2026", "name=\"version\" value=\"v2.0\"" }) |part| try expectHas(doc.html, part);
    try expectLacks(doc.html, "log-jump");
    try std.testing.expectEqualStrings("October 21, 2026 · 10:00", doc.headings[0].text);
    try std.testing.expectEqual(@as(usize, 3), doc.feed.len);
    try std.testing.expectEqualStrings("First thing", doc.feed[0].title);
    try std.testing.expectEqualStrings("first-thing", doc.feed[0].id);
    try std.testing.expectEqualStrings("2026-10-21", doc.feed[0].date);
    try expectHas(doc.feed[0].description, "Intro with .");
    try expectLacks(doc.feed[0].description, "New");
    try std.testing.expectEqualStrings("Second", doc.feed[1].title);
    try std.testing.expectEqualStrings("Big, bold", doc.feed[2].title);
    try std.testing.expectEqualStrings("2026-09-04", doc.feed[2].date);

    try expectHtml("<Update label=\"v2\">A</Update>\n\n<Update label=\"v1\">B</Update>", &.{ "log-jump", "<option value=\"v2\">v2</option>" }, &.{ "data-month", "type=\"radio\"" });
}

test "icons of components" {
    const gpa = std.testing.allocator;
    try expectHtml("<Card title=\"A\" icon=\"bell\" iconType=\"regular\" />", &.{"overflow=\"visible\""}, &.{});
    try expectHtml("<Tooltip tip=\"t\">x</Tooltip>", &.{}, &.{"overflow"});
    for ([_][]const u8{
        "<Accordion title=\"A\" icon=\"bell\">x</Accordion>",      "<Badge icon=\"bell\">x</Badge>", "<Callout icon=\"bell\">x</Callout>",
        "<Steps><Step title=\"A\" icon=\"bell\">x</Step></Steps>", "<Icon icon=\"bell\" />",         "<Tabs><Tab title=\"A\" icon=\"bell\">x</Tab></Tabs>",
        "```js a.js icon=\"bell\"\n1\n```",                        "<Quote icon=\"bell\">x</Quote>",
    }) |src| {
        try expectHtml(src, &.{"overflow=\"visible\""}, &.{});
        var lucide = try render(gpa, src, .{ .icon_library = .lucide });
        defer lucide.deinit(gpa);
        try expectLacks(lucide.html, "overflow");
    }
    var doc = try render(gpa, "<Icon icon=\"no-such-icon\" /> <Icon icon=\"🚀\" /> <Icon src=\"img/a.png\" />", .{});
    defer doc.deinit(gpa);
    try std.testing.expectEqual(@as(usize, 1), doc.warnings.len);
    try expectHas(doc.html, "🚀");
    try expectHas(doc.html, "src=\"/img/a.png\"");
}

test "removed components" {
    try expectHtml("<SnippetGroup>\n```js a.js\n1\n```\n```js b.js\n2\n```\n</SnippetGroup>", &.{ "code-group", "b.js" }, &.{});
    try expectHtml("<Param query=\"q\" type=\"string\">Text</Param>", &.{ "data-component-item=\"api-field\"", ">q</code>" }, &.{});
    try expectHtml("A <Popup><PopupTrigger>b</PopupTrigger><PopupContent>c</PopupContent></Popup>d <ApiPlayground />", &.{"d"}, &.{ "b</", ">c", "unknown" });
    try expectHtml("<GitHub>\n  Kept\n</GitHub>", &.{"Kept"}, &.{"unknown"});
}

test "tooltip triggers" {
    try expectHtml("<Tooltip tip=\"T\">word</Tooltip>", &.{"role=\"tooltip\""}, &.{});
    try expectHtml("<Tooltip tip=\"T\">[a](/a)</Tooltip>", &.{ "role=\"tooltip\"", "is-link" }, &.{});
    try expectHtml("<Tooltip tip=\"T\">see [a](/a)</Tooltip>", &.{ "see", "href=\"/a\"" }, &.{"tooltip"});
}

test "module code is not page text" {
    try expectHtml("export const A = () => {\n  return (\n    <b>x</b>\n  )\n}\n\nText", &.{"<p>Text</p>"}, &.{"<b>x</b>"});
}

fn expectLacks(hay: []const u8, needle: []const u8) !void {
    if (std.mem.find(u8, hay, needle) == null) return;
    std.debug.print("unexpected `{s}` in:\n{s}\n", .{ needle, hay });
    return error.TestExpectedEqual;
}

fn expectHtml(src: []const u8, present: []const []const u8, absent: []const []const u8) !void {
    const gpa = std.testing.allocator;
    var doc = try render(gpa, src, .{});
    defer doc.deinit(gpa);
    for (present) |needle| try expectHas(doc.html, needle);
    for (absent) |needle| try expectLacks(doc.html, needle);
}

test "fence options" {
    try expectHtml("```js focus={2} nocopy\na\nb\n```", &.{ "has-focus", "is-focus" }, &.{ "data-copy=", "code-raw" });
    try expectHtml("```js nocopy=\"false\"\na\n```", &.{"data-copy="}, &.{});
    try expectHtml("```sh inline\nls\n```", &.{ "is-beside", "data-copy=" }, &.{"figcaption"});
    try expectHtml("```js An inline title inline\na\n```", &.{"An inline title</span>"}, &.{"is-beside"});
    try expectHtml("```ts twoslash\nlet a = 1\n```", &.{"is-lang"}, &.{"twoslash"});
}

test "box-drawing characters are drawn at row height" {
    try expectHtml("```text\ndocs/\n├── a.mdx\n└── b.mdx\n```", &.{
        "is-beside",
        "<span class=\"bx\" data-arms=\"urd\">├</span><span class=\"bx\" data-arms=\"rl\">─</span>",
        "data-arms=\"ur\">└</span>",
        "├── a.mdx\n└── b.mdx", // the copy source stays plain
    }, &.{"figcaption"});
    try expectHtml("```text Layout\n└── b\n```", &.{ "Layout</span>", "class=\"bx\"" }, &.{"is-beside"});
    try expectHtml("```text\nplain ▼ …\n```", &.{"plain ▼ …"}, &.{ "class=\"bx\"", "is-beside" });
}

test "diff markers" {
    const parts = try readDiff(std.testing.allocator, "keep");
    try std.testing.expectEqualStrings("keep", parts.copy);
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const js = try readDiff(arena.allocator(), "a(); // [!code --]\nb(); // [!code ++:2]\nc();\nd();");
    try std.testing.expectEqualStrings("a();\nb();\nc();\nd();", js.view);
    try std.testing.expectEqualStrings("b();\nc();\nd();", js.copy);
    try std.testing.expectEqualStrings("-++ ", js.marks);
    for ([_][]const u8{ "x # [!code ++]", "x <!-- [!code ++] -->", "x /* [!code ++] */", "x -- [!code ++]" }) |line| {
        const one = try readDiff(arena.allocator(), line);
        try std.testing.expectEqualStrings("x", one.view);
        try std.testing.expectEqualStrings("+", one.marks);
    }
    try expectHtml("```js\na(); // [!code --]\n```", &.{"code-line is-del"}, &.{"[!code"});
}

test "math" {
    try expectHtml("Area $\\pi r^2$ here.", &.{"formula-inline\">\\pi r^2</span> here"}, &.{});
    try expectHtml("It costs $5 to $10, or \\$3.", &.{"$5 to $10, or $3."}, &.{"formula"});
    try expectHtml("$$\nE = mc^2\n$$\n\nAfter", &.{ "formula-block\">E = mc^2</div>", "<p>After</p>" }, &.{});
}

test "images, video and embeds" {
    try expectHtml("![Shot](/a.png)", &.{ "data-component-item=\"image\" data-zoomable", "alt=\"Shot\"" }, &.{"<p>"});
    try expectHtml("See ![Shot](/a.png) here", &.{"<p>See <img"}, &.{"<figure"});
    try expectHtml("<img src=\"/a.png\" noZoom actions=\"copy\" actionsPlacement=\"top-left\" priority />", &.{ "data-image-action=\"copy\"", "top-left", "fetchpriority" }, &.{ "data-zoomable", "noZoom", "\"download\"", "lazy" });
    try expectHtml("<a href=\"/x\">\n  <img src=\"/a.png\" />\n</a>", &.{"<a href=\"/x\"><img"}, &.{"<figure"});
    try expectHtml("<video src=\"/a.mp4\" autoPlay onPlay={go} />", &.{ "video-loop", " muted loop playsinline" }, &.{ "autoPlay", "onPlay", " controls" });
    try expectHtml("<video controls src=\"/a.mp4\"></video>", &.{ "data-component-item=\"video\"", " controls" }, &.{"video-loop"});
    try expectHtml("<iframe src=\"https://www.youtube.com/embed/abc?x=1\" title=\"Tour\" />", &.{ "video-embed", "/vi/abc/hqdefault.jpg", "Play video: Tour" }, &.{"<iframe"});
    try expectHtml("<iframe src=\"https://www.youtube.com/embed/abc?autoplay=1\"></iframe>", &.{"<iframe"}, &.{"video-embed"});
    try expectHtml("<iframe src=\"/demo.html\" allowFullScreen></iframe>", &.{ "sandbox=", "loading=\"lazy\"", " allowFullScreen" }, &.{"allow-same-origin"});
    try expectHtml("<iframe src=\"javascript:alert(1)\"></iframe>", &.{}, &.{"javascript"});
}

test "html elements hold Markdown" {
    try expectHtml("<div style={{ maxWidth: 200, color: \"red\" }}>\n\n**Bold**\n\n</div>", &.{ "style=\"max-width:200px;color:red;\"", "<strong>Bold</strong>" }, &.{});
    try expectHtml("<kbd>A</kbd> starts a sentence.", &.{"<p><kbd>A</kbd> starts"}, &.{});
    try expectHtml("Use <mark>this</mark>, <mark color=\"blue\">that</mark> or <mark background=\"pink\">it</mark>.", &.{ "data-background=\"orange\">this", "data-color=\"blue\" role=\"presentation\">that" }, &.{"pink"});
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
