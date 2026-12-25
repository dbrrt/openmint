//! `validate`: the rules, their fixes, and the report.
//! Rule ids and groups follow `cli.md` section 5.1.
const std = @import("std");
const util = @import("util.zig");
const glob = @import("glob.zig");
const config = @import("config.zig");
const markdown = @import("markdown.zig");
const project_mod = @import("project.zig");

const Allocator = std.mem.Allocator;
const Project = project_mod.Project;
const Source = project_mod.Source;
pub const Severity = config.Severity;

pub const Rule = struct {
    id: []const u8,
    group: []const u8,
    /// Reported while building the site, so `--no-build` skips it.
    build: bool = false,
};

pub const rules = [_]Rule{
    .{ .id = "parse-error", .group = "content" },
    .{ .id = "void-tags", .group = "content" },
    .{ .id = "duplicate-h1", .group = "content" },
    .{ .id = "unknown-component", .group = "content" },
    .{ .id = "removed-component", .group = "content" },
    .{ .id = "undefined-variable", .group = "content" },
    .{ .id = "missing-snippet", .group = "content" },
    .{ .id = "missing-file", .group = "content" },
    .{ .id = "foreign-syntax", .group = "content" },
    .{ .id = "component", .group = "content", .build = true },
    .{ .id = "unknown-icon", .group = "content", .build = true },
    .{ .id = "missing-nav-page", .group = "nav", .build = true },
    .{ .id = "broken-link", .group = "nav", .build = true },
    .{ .id = "openapi-spec", .group = "openapi" },
    .{ .id = "openapi-build", .group = "openapi", .build = true },
    .{ .id = "build-failed", .group = "config", .build = true },
};

pub fn ruleOf(id: []const u8) ?Rule {
    for (rules) |rule| if (util.eql(rule.id, id)) return rule;
    return null;
}

const Edit = struct { start: usize, end: usize, text: []const u8 };

pub const Finding = struct {
    rule: []const u8,
    severity: Severity,
    file: []const u8,
    /// Zero when the place in the file is not known.
    line: usize = 0,
    column: usize = 0,
    message: []const u8,
    /// Applied together, or not at all.
    edits: []const Edit = &.{},
};

pub const Selection = struct {
    /// Rule ids, group names or `all`.
    enable: []const []const u8 = &.{},
    disable: []const []const u8 = &.{},
    build: bool = true,

    pub fn has(self: Selection, id: []const u8) bool {
        if (util.eql(id, "parse-error")) return true;
        const rule = ruleOf(id) orelse return true;
        if (rule.build and !self.build) return false;
        // A rule named by itself beats its group, and a group beats `all`.
        const on = strength(self.enable, rule);
        const off = strength(self.disable, rule);
        return off == 0 or on > off;
    }

    fn strength(names: []const []const u8, rule: Rule) u8 {
        var best: u8 = 0;
        for (names) |name| {
            if (util.eql(name, rule.id)) best = 3;
            if (util.eql(name, rule.group)) best = @max(best, 2);
            if (util.eql(name, "all")) best = @max(best, 1);
        }
        return best;
    }

    /// The first name that is neither a rule, a group nor `all`.
    pub fn unknown(self: Selection) ?[]const u8 {
        for ([_][]const []const u8{ self.enable, self.disable }) |names| for (names) |name| {
            if (util.eql(name, "all")) continue;
            for (rules) |rule| {
                if (util.eql(rule.id, name) or util.eql(rule.group, name)) break;
            } else return name;
        };
        return null;
    }
};

/// Everything the selected rules report, sorted by file and place. `files`
/// limits the page checks; empty means every page.
pub fn check(project: *const Project, selection: Selection, files: []const []const u8) ![]Finding {
    const arena = project.arena();
    var out: std.ArrayList(Finding) = .empty;
    for (project.sources) |*source| {
        if (!selected(files, source.path)) continue;
        for (try checkSource(arena, project, source)) |finding| {
            if (selection.has(finding.rule)) try out.append(arena, finding);
        }
    }
    for (project.site.diagnostics) |item| {
        if (!selection.has(item.rule)) continue;
        if (item.file.len > 0 and util.ends(item.file, ".mdx") and !selected(files, item.file)) continue;
        // The source rules already report these, with a line number.
        if (util.eql(item.rule, "component") and
            (std.mem.find(u8, item.message, "unknown component") != null or
                std.mem.find(u8, item.message, "missing snippet") != null or
                std.mem.find(u8, item.message, "unclosed <") != null)) continue;
        try out.append(arena, .{
            .rule = item.rule,
            .severity = item.severity,
            .file = if (item.file.len > 0) item.file else "docs.json",
            .message = item.message,
        });
    }
    std.mem.sort(Finding, out.items, {}, before);
    return out.items;
}

fn before(_: void, a: Finding, b: Finding) bool {
    return switch (std.mem.order(u8, a.file, b.file)) {
        .lt => true,
        .gt => false,
        .eq => if (a.line != b.line) a.line < b.line else a.column < b.column,
    };
}

pub fn selected(files: []const []const u8, path: []const u8) bool {
    if (files.len == 0) return true;
    for (files) |pattern| if (glob.selects(pattern, path)) return true;
    return false;
}

const Page = struct {
    arena: Allocator,
    source: *const Source,
    out: std.ArrayList(Finding) = .empty,

    fn add(self: *Page, rule: []const u8, severity: Severity, offset: usize, edits: []const Edit, comptime fmt: []const u8, args: anytype) !void {
        const at = self.source.at(offset);
        try self.out.append(self.arena, .{
            .rule = rule,
            .severity = severity,
            .file = self.source.path,
            .line = at.line,
            .column = at.column,
            .message = try std.fmt.allocPrint(self.arena, fmt, args),
            .edits = edits,
        });
    }
};

fn checkSource(arena: Allocator, project: *const Project, source: *const Source) ![]Finding {
    var page: Page = .{ .arena = arena, .source = source };
    try foreignSyntax(&page);
    const tags = try scanTags(&page);
    for (page.out.items) |finding| if (util.eql(finding.rule, "parse-error")) return page.out.items;

    const declared = try imports(&page, project);
    for (tags) |tag| try checkTag(&page, project, tag, declared);
    try duplicateHeading(&page);
    try undefinedVariables(&page, project.variables());
    return page.out.items;
}

const Tag = struct {
    open: markdown.OpenTag,
    offset: usize,
    /// Offset of the name in the closing tag.
    close_name: ?usize = null,
};

fn isComponent(name: []const u8) bool {
    return name.len > 0 and std.ascii.isUpper(name[0]);
}

/// Every opening tag, with component tags matched to their closing ones.
fn scanTags(page: *Page) ![]Tag {
    const m = page.source.masked;
    var tags: std.ArrayList(Tag) = .empty;
    var open: std.ArrayList(usize) = .empty;
    var i: usize = 0;
    while (std.mem.findScalarPos(u8, m, i, '<')) |at| {
        i = at + 1;
        if (i < m.len and m[i] == '/') {
            var end = i + 1;
            while (end < m.len and (std.ascii.isAlphanumeric(m[end]) or m[end] == '.')) end += 1;
            const name = m[i + 1 .. end];
            if (!isComponent(name)) continue;
            const top = open.pop() orelse {
                try page.add("parse-error", .@"error", at, &.{}, "</{s}> has no opening tag", .{name});
                return tags.items;
            };
            const expected = tags.items[top].open.name;
            if (!util.eql(expected, name)) {
                try page.add("parse-error", .@"error", at, &.{}, "expected </{s}> before </{s}>", .{ expected, name });
                return tags.items;
            }
            tags.items[top].close_name = i + 1;
            i = end;
            continue;
        }
        const tag = try markdown.parseOpenTag(page.arena, m[at..]) orelse {
            if (i < m.len and std.ascii.isUpper(m[i])) {
                try page.add("parse-error", .@"error", at, &.{}, "malformed tag", .{});
                return tags.items;
            }
            continue;
        };
        try tags.append(page.arena, .{ .open = tag, .offset = at });
        if (isComponent(tag.name) and !tag.self_close) try open.append(page.arena, tags.items.len - 1);
        i = at + tag.after;
    }
    if (open.items.len > 0) {
        const tag = tags.items[open.items[open.items.len - 1]];
        try page.add("parse-error", .@"error", tag.offset, &.{}, "<{s}> is never closed", .{tag.open.name});
    }
    return tags.items;
}

fn checkTag(page: *Page, project: *const Project, tag: Tag, declared: []const []const u8) !void {
    const name = tag.open.name;
    const end = tag.offset + tag.open.after;
    if (markdown.isVoid(name) and !tag.open.self_close) {
        if (util.starts(page.source.masked[end..], "</")) return;
        const edits = try page.arena.dupe(Edit, &.{.{ .start = end - 1, .end = end, .text = " />" }});
        return page.add("void-tags", .@"error", tag.offset, edits, "<{s}> must close itself: <{s} />", .{ name, name });
    }
    if (util.eql(name, "Snippet")) {
        const file = markdown.attr(tag.open.attrs, "file") orelse return;
        if (std.mem.find(u8, file, "{{") != null) return;
        const nested = try util.join(page.arena, &.{ "snippets", file });
        if (!project.fileExists(nested) and !project.fileExists(file))
            try page.add("missing-snippet", .@"error", tag.offset, &.{}, "no snippet at {s}", .{nested});
        return;
    }
    if (!isComponent(name)) return;
    if (markdown.oneOfNames(name, declared)) return;
    if (markdown.classify(name) == .unknown) {
        const root = name[0 .. std.mem.findScalar(u8, name, '.') orelse name.len];
        if (markdown.oneOfNames(root, declared)) return;
        return page.add("unknown-component", .@"error", tag.offset, &.{}, "<{s}> is not a component", .{name});
    }
    if (project.themeVersion() == 1) return;
    const replacement: ?[]const u8 = if (util.eql(name, "Tip"))
        "Check"
    else if (util.eql(name, "CardGroup"))
        "Columns"
    else if (markdown.oneOfNames(name, &.{ "Tile", "View", "GitHub" }))
        null
    else
        return;
    const to = replacement orelse
        return page.add("removed-component", .warning, tag.offset, &.{}, "<{s}> was removed in theme version 2", .{name});
    var edits: std.ArrayList(Edit) = .empty;
    try edits.append(page.arena, .{ .start = tag.offset + 1, .end = tag.offset + 1 + name.len, .text = to });
    if (tag.close_name) |at| try edits.append(page.arena, .{ .start = at, .end = at + name.len, .text = to });
    try page.add("removed-component", .warning, tag.offset, edits.items, "<{s}> was removed in theme version 2; use <{s}>", .{ name, to });
}

/// Names a page imports or exports. Reports local imports without a file.
fn imports(page: *Page, project: *const Project) ![]const []const u8 {
    var names: std.ArrayList([]const u8) = .empty;
    const m = page.source.masked;
    var i: usize = 0;
    while (i < m.len) : (i = markdown.nextLine(m, i)) {
        const line = markdown.lineSlice(m, i);
        const import = util.starts(line, "import ");
        if (!import and !util.starts(line, "export ")) continue;
        const from = std.mem.find(u8, line, " from ");
        const head = line[7..if (import) from orelse line.len else line.len];
        var words = std.mem.tokenizeAny(u8, head, " ,{}=(:");
        while (words.next()) |word| {
            if (isComponent(word)) try names.append(page.arena, word);
        }
        if (!import) continue;
        const rest = util.trim(line[(from orelse continue) + 6 ..]);
        if (rest.len < 2 or (rest[0] != '"' and rest[0] != '\'')) continue;
        const end = std.mem.findScalarPos(u8, rest, 1, rest[0]) orelse continue;
        const target = rest[1..end];
        // Anything else names a package.
        if (target.len == 0 or (target[0] != '/' and target[0] != '.')) continue;
        const folder = std.fs.path.dirname(page.source.path) orelse "";
        const path = if (target[0] == '/') target else try std.fs.path.resolvePosix(page.arena, &.{ "/", folder, target });
        if (!project.fileExists(path))
            try page.add("missing-file", .@"error", i, &.{}, "imports {s}, which does not exist", .{target});
    }
    return names.items;
}

/// The page title already is the first heading.
fn duplicateHeading(page: *Page) !void {
    if (page.source.snippet) return;
    const meta = page.source.meta();
    const title = meta.title orelse return;
    if (meta.mode) |mode| if (markdown.oneOfNames(mode, &.{ "custom", "frame" })) return;
    const m = page.source.masked;
    var i: usize = 0;
    while (i < m.len) : (i = markdown.nextLine(m, i)) {
        if (m[i] != '#') continue;
        if (!util.starts(m[i..], "# ")) return;
        const line = markdown.lineSlice(page.source.text, i);
        if (!util.eql(util.trim(line[2..]), title)) return;
        var end = markdown.nextLine(m, i);
        if (end < m.len and m[end] == '\n') end += 1;
        const edits = try page.arena.dupe(Edit, &.{.{ .start = i, .end = end, .text = "" }});
        return page.add("duplicate-h1", .warning, i, edits, "the heading repeats the page title", .{});
    }
}

fn undefinedVariables(page: *Page, variables: []const markdown.Variable) !void {
    const m = page.source.masked;
    var i: usize = 0;
    while (std.mem.findPos(u8, m, i, "{{")) |at| {
        i = at + 2;
        const end = std.mem.findPos(u8, m, i, "}}") orelse return;
        const name = util.trim(m[i..end]);
        if (name.len == 0) continue;
        for (name) |c| {
            if (!std.ascii.isAlphanumeric(c) and c != '-' and c != '_' and c != '.') break;
        } else {
            i = end + 2;
            for (variables) |variable| {
                if (util.eql(variable.name, name)) break;
            } else try page.add("undefined-variable", .@"error", at, &.{}, "{{{{{s}}}}} is not in docs.json variables", .{name});
        }
    }
}

fn foreignSyntax(page: *Page) !void {
    const m = page.source.masked;
    var i: usize = 0;
    while (i < m.len) : (i = markdown.nextLine(m, i)) {
        const line = markdown.lineSlice(m, i);
        const lead = markdown.indentOf(line);
        const text = std.mem.trimStart(u8, line, " \t");
        if (util.starts(text, ":::") and util.trim(text).len > 3)
            try page.add("foreign-syntax", .warning, i + @min(lead, line.len), &.{}, "::: admonition; use <Note>, <Warning> or another callout", .{});
        if (std.mem.find(u8, line, "{%")) |at|
            try page.add("foreign-syntax", .warning, i + at, &.{}, "Liquid tag; use a component", .{});
        if (std.mem.find(u8, line, "{{<") orelse std.mem.find(u8, line, "{{%")) |at|
            try page.add("foreign-syntax", .warning, i + at, &.{}, "Hugo shortcode; use a component", .{});
        if (std.mem.find(u8, line, "[[")) |at| if (std.mem.findPos(u8, line, at, "]]") != null)
            try page.add("foreign-syntax", .warning, i + at, &.{}, "wiki link; use [text](/page)", .{});
    }
}

pub const Fixed = struct {
    rule: []const u8,
    file: []const u8,
    line: usize,
    column: usize,
    before: []const u8,
    after: []const u8,
};

const max_passes = 5;

/// Applies the fixes of the selected rules to the files on disk. The caller
/// loads the project again to see the result. `out_arena` outlives `project`.
pub fn fix(out_arena: Allocator, project: *const Project, selection: Selection, files: []const []const u8) ![]Fixed {
    const arena = project.arena();
    var fixed: std.ArrayList(Fixed) = .empty;
    for (project.sources) |original| {
        if (!selected(files, original.path)) continue;
        var source = original;
        const kept = fixed.items.len;
        var pass: usize = 0;
        while (pass < max_passes) : (pass += 1) {
            const text = try applyOnce(out_arena, project, &source, selection, &fixed) orelse break;
            source.text = text;
            source.masked = try project_mod.mask(arena, text);
        }
        if (fixed.items.len == kept) continue;
        // Never trade a page that parses for one that does not.
        for (try checkSource(arena, project, &source)) |finding| {
            if (util.eql(finding.rule, "parse-error")) break;
        } else {
            try util.writeAll(project.io, try util.join(arena, &.{ project.root, source.path }), source.text);
            continue;
        }
        fixed.shrinkRetainingCapacity(kept);
    }
    return fixed.items;
}

fn applyOnce(out_arena: Allocator, project: *const Project, source: *const Source, selection: Selection, fixed: *std.ArrayList(Fixed)) !?[]const u8 {
    const arena = project.arena();
    var edits: std.ArrayList(Edit) = .empty;
    next: for (try checkSource(arena, project, source)) |finding| {
        if (finding.edits.len == 0 or !selection.has(finding.rule)) continue;
        for (finding.edits) |edit| for (edits.items) |taken| {
            if (edit.start < taken.end and taken.start < edit.end) continue :next;
        };
        try edits.appendSlice(arena, finding.edits);
        const first = finding.edits[0];
        try fixed.append(out_arena, .{
            .rule = finding.rule,
            .file = try out_arena.dupe(u8, finding.file),
            .line = finding.line,
            .column = finding.column,
            .before = try out_arena.dupe(u8, util.trim(source.text[first.start..first.end])),
            .after = try out_arena.dupe(u8, util.trim(first.text)),
        });
    }
    if (edits.items.len == 0) return null;
    std.mem.sort(Edit, edits.items, {}, struct {
        fn byStart(_: void, a: Edit, b: Edit) bool {
            return a.start < b.start;
        }
    }.byStart);
    var text: std.ArrayList(u8) = .empty;
    var at: usize = 0;
    for (edits.items) |edit| {
        try text.appendSlice(arena, source.text[at..edit.start]);
        try text.appendSlice(arena, edit.text);
        at = edit.end;
    }
    try text.appendSlice(arena, source.text[at..]);
    return text.items;
}

/// Where the checks above get a project in tests.
pub const Fixture = struct {
    tmp: std.testing.TmpDir,
    root: []const u8,

    pub const docs_json =
        \\{"theme":"mint","name":"T","colors":{"primary":"#0D9373"},"variables":{"v":"1"},"navigation":{"pages":["index"]}}
    ;

    /// `files` holds pairs of path and content. A docs.json is added when
    /// there is none.
    pub fn init(files: []const [2][]const u8) !Fixture {
        const io = std.testing.io;
        const gpa = std.testing.allocator;
        var tmp = std.testing.tmpDir(.{ .iterate = true });
        errdefer tmp.cleanup();
        const root = try std.fmt.allocPrint(gpa, ".zig-cache/tmp/{s}", .{&tmp.sub_path});
        errdefer gpa.free(root);
        var configured = false;
        for (files) |file| {
            const path = try util.join(gpa, &.{ root, file[0] });
            defer gpa.free(path);
            try util.writeAll(io, path, file[1]);
            if (util.eql(file[0], "docs.json")) configured = true;
        }
        if (!configured) try tmp.dir.writeFile(io, .{ .sub_path = "docs.json", .data = docs_json });
        return .{ .tmp = tmp, .root = root };
    }

    pub fn deinit(self: *Fixture) void {
        std.testing.allocator.free(self.root);
        self.tmp.cleanup();
    }

    pub fn load(self: Fixture) !Project {
        return Project.load(std.testing.io, std.testing.allocator, self.root);
    }
};

fn expectRules(body: []const u8, want: []const []const u8) !void {
    var fixture = try Fixture.init(&.{.{ "index.mdx", body }});
    defer fixture.deinit();
    var project = try fixture.load();
    defer project.deinit();
    const found = try check(&project, .{}, &.{});
    errdefer for (found) |f| std.debug.print("{s}:{d} {s} {s}\n", .{ f.file, f.line, f.rule, f.message });
    try std.testing.expectEqual(want.len, found.len);
    for (want, found) |id, finding| try std.testing.expectEqualStrings(id, finding.rule);
}

test "rules report what they are named after" {
    try expectRules("---\ntitle: A\n---\nFine <br /> {{v}} `<Nope>`\n", &.{});
    try expectRules("<Card title=\"x\">\n", &.{"parse-error"});
    try expectRules("<Steps><Step title=\"x\">a</Steps>\n", &.{"parse-error"});
    try expectRules("a<br>b\n", &.{"void-tags"});
    try expectRules("---\ntitle: A\n---\n# A\n", &.{"duplicate-h1"});
    try expectRules("<Nope />\n", &.{"unknown-component"});
    try expectRules("<Tip>a</Tip>\n", &.{"removed-component"});
    try expectRules("a {{nope}}\n", &.{"undefined-variable"});
    try expectRules("<Snippet file=\"no.mdx\" />\n", &.{"missing-snippet"});
    try expectRules(":::note\nhi\n:::\n", &.{"foreign-syntax"});
    try expectRules("import X from \"/snippets/x.mdx\"\n", &.{"missing-file"});
}

test "build problems carry their rule" {
    var fixture = try Fixture.init(&.{.{ "docs.json", "{\"theme\":\"mint\",\"name\":\"T\",\"colors\":{\"primary\":\"#0D9373\"},\"navigation\":{\"pages\":[\"gone\"]}}" }});
    defer fixture.deinit();
    var project = try fixture.load();
    defer project.deinit();
    const found = try check(&project, .{}, &.{});
    try std.testing.expectEqual(1, found.len);
    try std.testing.expectEqualStrings("missing-nav-page", found[0].rule);
    try std.testing.expectEqual(0, (try check(&project, .{ .build = false }, &.{})).len);
}

test "selecting rules" {
    const t = std.testing;
    const only: Selection = .{ .disable = &.{"all"}, .enable = &.{"void-tags"} };
    try t.expect(only.has("void-tags"));
    try t.expect(only.has("parse-error"));
    try t.expect(!only.has("openapi-spec"));
    const no_api: Selection = .{ .disable = &.{"openapi"} };
    try t.expect(!no_api.has("openapi-build"));
    try t.expect(no_api.has("void-tags"));
    try t.expectEqualStrings("nope", (Selection{ .disable = &.{ "nav", "nope" } }).unknown().?);
}

test "fixes rewrite the file" {
    var fixture = try Fixture.init(&.{.{ "index.mdx", "---\ntitle: A\n---\n# A\n\n<CardGroup cols={2}>\n<Tip>a<br>b</Tip>\n</CardGroup>\n`<br>`\n" }});
    defer fixture.deinit();
    var project = try fixture.load();
    defer project.deinit();
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const fixed = try fix(arena, &project, .{}, &.{});
    try std.testing.expectEqual(4, fixed.len);
    const text = try util.readAll(std.testing.io, arena, try util.join(arena, &.{ fixture.root, "index.mdx" }));
    try std.testing.expectEqualStrings("---\ntitle: A\n---\n<Columns cols={2}>\n<Check>a<br />b</Check>\n</Columns>\n`<br>`\n", text);
}
