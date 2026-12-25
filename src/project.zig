//! A docs folder as the checks and the terminal UI see it: the built site plus
//! every source file, with positions that survive masking.
const std = @import("std");
const util = @import("util.zig");
const glob = @import("glob.zig");
const config = @import("config.zig");
const document = @import("document.zig");
const markdown = @import("markdown.zig");
const pipeline = @import("pipeline.zig");

const Allocator = std.mem.Allocator;

pub const Source = struct {
    /// Relative to the docs root.
    path: []const u8,
    text: []const u8,
    /// `text` with frontmatter, code and comments blanked out, byte for byte
    /// as long, so an offset means the same place in both.
    masked: []const u8,
    /// Under `snippets/`: rendered inside pages, never a page itself.
    snippet: bool,
    /// Public address, with slashes on both ends.
    href: []const u8,
    /// Null when no navigation entry or link leads to the file.
    page: ?*const document.Page = null,

    pub fn meta(self: Source) markdown.Meta {
        return markdown.parseFrontmatter(markdown.splitFrontmatter(self.text).meta);
    }

    pub fn title(self: Source) []const u8 {
        if (self.page) |page| return page.title;
        return self.meta().title orelse self.path;
    }

    pub fn at(self: Source, offset: usize) Position {
        return position(self.text, offset);
    }
};

pub const Position = struct { line: usize, column: usize };

/// One-based line and column of a byte offset.
pub fn position(text: []const u8, offset: usize) Position {
    const before = text[0..@min(offset, text.len)];
    const line = std.mem.countScalar(u8, before, '\n') + 1;
    const start = if (std.mem.findScalarLast(u8, before, '\n')) |i| i + 1 else 0;
    return .{ .line = line, .column = before.len - start + 1 };
}

pub const Project = struct {
    gpa: Allocator,
    arena_state: *std.heap.ArenaAllocator,
    io: std.Io,
    root: []const u8,
    site: *pipeline.Site,
    /// Sorted by path. Files matched by `.mintignore` are left out.
    sources: []Source,

    pub fn load(io: std.Io, gpa: Allocator, root: []const u8) !Project {
        const site = try pipeline.build(io, gpa, root, false);
        errdefer site.deinit();
        const arena_state = try gpa.create(std.heap.ArenaAllocator);
        errdefer gpa.destroy(arena_state);
        arena_state.* = .init(gpa);
        errdefer arena_state.deinit();
        const alloc = arena_state.allocator();
        const own_root = try alloc.dupe(u8, root);
        return .{
            .gpa = gpa,
            .arena_state = arena_state,
            .io = io,
            .root = own_root,
            .site = site,
            .sources = try readSources(io, alloc, own_root, site),
        };
    }

    pub fn deinit(self: *Project) void {
        self.site.deinit();
        self.arena_state.deinit();
        self.gpa.destroy(self.arena_state);
        self.* = undefined;
    }

    /// Lives as long as the project.
    pub fn arena(self: *const Project) Allocator {
        return self.arena_state.allocator();
    }

    pub fn source(self: *const Project, path: []const u8) ?*const Source {
        for (self.sources) |*item| if (util.eql(item.path, path)) return item;
        return null;
    }

    pub fn fileExists(self: *const Project, rel: []const u8) bool {
        const full = util.join(self.arena(), &.{ self.root, std.mem.trimStart(u8, rel, "/") }) catch return false;
        return util.exists(self.io, full);
    }

    pub fn variables(self: *const Project) []const markdown.Variable {
        return if (self.site.config) |cfg| cfg.variables else &.{};
    }

    pub fn themeVersion(self: *const Project) i64 {
        return if (self.site.config) |cfg| cfg.theme_version else 2;
    }
};

fn readSources(io: std.Io, arena: Allocator, root: []const u8, site: *const pipeline.Site) ![]Source {
    const ignore = try glob.Ignore.load(io, arena, root);

    var dir = try std.Io.Dir.cwd().openDir(io, root, .{ .iterate = true });
    defer dir.close(io);
    var walker = try dir.walk(arena);
    defer walker.deinit();
    var out: std.ArrayList(Source) = .empty;
    while (try walker.next(io)) |entry| {
        if (entry.kind != .file) continue;
        if (!util.ends(entry.path, ".mdx") and !util.ends(entry.path, ".md")) continue;
        if (pipeline.skipDir(entry.path) or ignore.ignores(entry.path)) continue;
        if (!pipeline.isPageFile(entry.path) and !util.starts(entry.path, "snippets/")) continue;
        const path = try arena.dupe(u8, entry.path);
        const text = util.readAll(io, arena, try util.join(arena, &.{ root, path })) catch continue;
        var item: Source = .{
            .path = path,
            .text = text,
            .masked = try mask(arena, text),
            .snippet = util.starts(path, "snippets/"),
            .href = try hrefOf(arena, path),
        };
        for (site.pages) |*page| if (util.eql(page.source, path)) {
            item.page = page;
            item.href = page.href;
            break;
        };
        try out.append(arena, item);
    }
    std.mem.sort(Source, out.items, {}, struct {
        fn before(_: void, a: Source, b: Source) bool {
            return std.mem.lessThan(u8, a.path, b.path);
        }
    }.before);
    return out.items;
}

/// The address a page file gets: `guides/a.mdx` is `/guides/a/`.
pub fn hrefOf(arena: Allocator, path: []const u8) ![]const u8 {
    const key = pipeline.pageKey(path);
    if (util.eql(key, "index")) return "/";
    return std.fmt.allocPrint(arena, "/{s}/", .{key});
}

/// Replaces everything that is not prose or markup by spaces. Newlines stay.
pub fn mask(arena: Allocator, text: []const u8) ![]u8 {
    const out = try arena.dupe(u8, text);
    const body = markdown.splitFrontmatter(text).body;
    const start = text.len - body.len;
    blank(out[0..start]);

    var i = start;
    var fence: ?struct { mark: u8, len: usize } = null;
    while (i < text.len) {
        if (i == start or text[i - 1] == '\n') {
            const line = markdown.lineSlice(text, i);
            const next = markdown.nextLine(text, i);
            if (fence) |open| {
                if (markdown.fenceAt(line)) |f| {
                    if (f.mark == open.mark and f.len >= open.len and util.trim(line).len == f.len) fence = null;
                }
                blank(out[i..next]);
                i = next;
                continue;
            }
            if (markdown.fenceAt(line)) |f| {
                fence = .{ .mark = f.mark, .len = f.len };
                blank(out[i..next]);
                i = next;
                continue;
            }
        }
        const rest = text[i..];
        const end: ?usize = if (util.starts(rest, "{/*"))
            after(rest, 3, "*/}")
        else if (util.starts(rest, "<!--"))
            after(rest, 4, "-->")
        else if (util.starts(rest, "$$"))
            after(rest, 2, "$$")
        else if (rest[0] == '`')
            codeSpan(rest)
        else
            null;
        if (end) |n| {
            blank(out[i .. i + n]);
            i += n;
            continue;
        }
        if (rest[0] == '`') {
            while (i < text.len and text[i] == '`') i += 1;
            continue;
        }
        if (rest[0] == '\\' and rest.len > 1 and rest[1] != '\n') {
            blank(out[i .. i + 2]);
            i += 2;
            continue;
        }
        i += 1;
    }
    return out;
}

fn after(rest: []const u8, from: usize, close: []const u8) ?usize {
    return (std.mem.findPos(u8, rest, from, close) orelse return null) + close.len;
}

/// Length of the inline code at the start of `rest`, up to the next blank line.
fn codeSpan(rest: []const u8) ?usize {
    var ticks: usize = 0;
    while (ticks < rest.len and rest[ticks] == '`') ticks += 1;
    var i = ticks;
    while (i < rest.len) {
        if (util.starts(rest[i..], "\n\n")) return null;
        if (rest[i] != '`') {
            i += 1;
            continue;
        }
        const from = i;
        while (i < rest.len and rest[i] == '`') i += 1;
        if (i - from == ticks) return i;
    }
    return null;
}

fn blank(s: []u8) void {
    for (s) |*c| if (c.* != '\n') {
        c.* = ' ';
    };
}

test "masking keeps offsets and hides code" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const text = "---\ntitle: A\n---\nSee `<Foo>` and <Bar />.\n\n   ```md\n<Baz>\n   ```\n{/* <Qux> */}\n[x](/y)\n";
    const masked = try mask(arena_state.allocator(), text);
    try std.testing.expectEqual(text.len, masked.len);
    for ([_][]const u8{ "title", "Foo", "Baz", "Qux" }) |hidden|
        try std.testing.expect(std.mem.find(u8, masked, hidden) == null);
    try std.testing.expectEqual(std.mem.find(u8, text, "<Bar"), std.mem.find(u8, masked, "<Bar"));
    try std.testing.expectEqual(std.mem.find(u8, text, "(/y)"), std.mem.find(u8, masked, "(/y)"));
}

test "positions are one-based" {
    try std.testing.expectEqual(Position{ .line = 1, .column = 1 }, position("ab\ncd", 0));
    try std.testing.expectEqual(Position{ .line = 2, .column = 2 }, position("ab\ncd", 4));
}
