//! `broken-links`: finds the links in source files and resolves them against
//! the built site.
const std = @import("std");
const util = @import("util.zig");
const config = @import("config.zig");
const document = @import("document.zig");
const markdown = @import("markdown.zig");
const pipeline = @import("pipeline.zig");
const project_mod = @import("project.zig");

const Allocator = std.mem.Allocator;
const Project = project_mod.Project;
const Source = project_mod.Source;

pub const Link = struct {
    source: *const Source,
    offset: usize,
    target: []const u8,
    form: enum { inline_link, definition, attribute },
};

pub const Status = union(enum) {
    ok,
    external,
    /// Why the link does not lead anywhere.
    broken: []const u8,
};

pub fn collect(arena: Allocator, source: *const Source) ![]Link {
    var out: std.ArrayList(Link) = .empty;
    const m = source.masked;
    var i: usize = 0;
    while (i < m.len) : (i += 1) {
        const line_start = i == 0 or m[i - 1] == '\n';
        if (line_start) if (definition(markdown.lineSlice(m, i))) |span| {
            try out.append(arena, .{ .source = source, .offset = i + span[0], .target = source.text[i + span[0] .. i + span[1]], .form = .definition });
        };
        if (util.starts(m[i..], "](")) {
            if (inlineTarget(m, i + 2)) |span| {
                try out.append(arena, .{ .source = source, .offset = span[0], .target = source.text[span[0]..span[1]], .form = .inline_link });
            }
        } else if (m[i] == '<') {
            const tag = try markdown.parseOpenTag(arena, m[i..]) orelse continue;
            for (tag.attrs) |attr| {
                const wanted = util.eql(attr.name, "href") or
                    (util.eql(attr.name, "src") and markdown.oneOfNames(tag.name, &.{ "img", "source", "video" }));
                if (!wanted or attr.value.len == 0) continue;
                const offset = @intFromPtr(attr.value.ptr) - @intFromPtr(m.ptr);
                // Only a quoted value is fixed; `href={url}` is computed.
                if (m[offset - 1] != '"' and m[offset - 1] != '\'') continue;
                try out.append(arena, .{ .source = source, .offset = offset, .target = attr.value, .form = .attribute });
            }
        }
    }
    return out.items;
}

/// `[id]: target` on a line of its own.
fn definition(line: []const u8) ?[2]usize {
    var i: usize = 0;
    while (i < line.len and i < 4 and line[i] == ' ') i += 1;
    if (i >= line.len or line[i] != '[') return null;
    if (i + 1 < line.len and line[i + 1] == '^') return null;
    const close = std.mem.findPos(u8, line, i, "]:") orelse return null;
    if (std.mem.findScalar(u8, line[i..close], '(') != null) return null;
    var from = close + 2;
    while (from < line.len and line[from] == ' ') from += 1;
    if (from == line.len) return null;
    const to = std.mem.findScalarPos(u8, line, from, ' ') orelse line.len;
    return .{ from, to };
}

fn inlineTarget(m: []const u8, start: usize) ?[2]usize {
    var i = start;
    while (i < m.len and m[i] == ' ') i += 1;
    if (i < m.len and m[i] == '<') {
        const end = std.mem.findAnyPos(u8, m, i, ">\n") orelse return null;
        return if (m[end] == '>') .{ i + 1, end } else null;
    }
    const from = i;
    var depth: usize = 0;
    while (i < m.len) : (i += 1) switch (m[i]) {
        '(' => depth += 1,
        ')' => {
            if (depth == 0) return if (i > from) .{ from, i } else null;
            depth -= 1;
        },
        ' ', '\n' => return if (i > from) .{ from, i } else null,
        else => {},
    };
    return null;
}

pub const Checker = struct {
    project: *const Project,
    /// Every address that answers, with its page when it has one.
    addresses: std.StringHashMap(?*const document.Page),
    anchors: bool = false,

    pub fn init(project: *const Project) !Checker {
        const arena = project.arena();
        var addresses: std.StringHashMap(?*const document.Page) = .init(arena);
        for (project.sources) |source| if (!source.snippet) try addresses.put(source.href, null);
        for (project.site.pages) |*page| {
            // A page made from an ignored file counts as missing.
            if (page.source.len > 0 and project.source(page.source) == null) continue;
            try addresses.put(page.href, page);
        }
        return .{ .project = project, .addresses = addresses };
    }

    pub fn check(self: *const Checker, link: Link) !Status {
        const arena = self.project.arena();
        const target = link.target;
        if (hasScheme(target) or util.starts(target, "//")) return .external;
        if (std.mem.find(u8, target, "{{") != null) return .ok;
        const path = pipeline.cutSuffix(target);
        const fragment = if (std.mem.findScalar(u8, target, '#')) |i| target[i + 1 ..] else "";

        // A snippet's own address means nothing: these resolve in the pages
        // that render it.
        if (link.source.snippet and !util.starts(path, "/")) return .ok;
        if (path.len == 0) {
            if (!self.anchors or fragment.len == 0) return .ok;
            return self.checkAnchor(link.source.page, fragment);
        }
        if (isPageFile(path) and (util.starts(path, "/") or link.form == .definition))
            return .{ .broken = "page links must not have a file extension" };

        const absolute = try self.toAbsolute(link.source, path);
        if (util.isAssetExt(absolute)) {
            const rel = std.mem.trimStart(u8, absolute, "/");
            if (self.project.site.files.contains(rel) or self.project.fileExists(rel)) return .ok;
            return .{ .broken = "no such file" };
        }
        const href = try project_mod.hrefOf(arena, absolute);
        if (self.addresses.get(href)) |page| {
            if (!self.anchors or fragment.len == 0) return .ok;
            return self.checkAnchor(page, fragment);
        }
        // The search page exists in the output only.
        const out = try std.fmt.allocPrint(arena, "{s}/index.html", .{std.mem.trim(u8, href, "/")});
        if (util.eql(href, "/search/") and self.project.site.files.contains(out)) return .ok;
        if (self.redirected(href)) return .ok;
        return .{ .broken = "no such page" };
    }

    /// Browsers resolve a relative link against the folder of the address.
    pub fn toAbsolute(self: *const Checker, source: *const Source, path: []const u8) ![]const u8 {
        if (util.starts(path, "/")) return path;
        const address = std.mem.trimEnd(u8, source.href, "/");
        const folder = std.fs.path.dirname(address) orelse "/";
        return std.fs.path.resolvePosix(self.project.arena(), &.{ "/", folder, path });
    }

    fn checkAnchor(self: *const Checker, page: ?*const document.Page, fragment: []const u8) !Status {
        const built = page orelse return .ok;
        // Endpoint pages name their sections while rendering.
        if (built.source.len == 0) return .ok;
        const arena = self.project.arena();
        const needle = try std.fmt.allocPrint(arena, "id=\"{s}\"", .{fragment});
        if (std.mem.find(u8, built.html, needle) != null) return .ok;
        return .{ .broken = "no such section" };
    }

    fn redirected(self: *const Checker, href: []const u8) bool {
        const cfg = self.project.site.config orelse return false;
        for (cfg.redirects) |rule| if (redirectMatches(rule.source, href)) return true;
        return false;
    }

    /// Redirects of docs.json whose destination leads nowhere.
    pub fn deadRedirects(self: *const Checker) ![]config.Redirect {
        const arena = self.project.arena();
        var out: std.ArrayList(config.Redirect) = .empty;
        const cfg = self.project.site.config orelse return &.{};
        for (cfg.redirects) |rule| {
            const path = pipeline.cutSuffix(rule.destination);
            if (hasScheme(path) or std.mem.findAny(u8, path, ":*") != null) continue;
            if (util.isAssetExt(path)) {
                if (self.project.fileExists(path)) continue;
            } else if (self.addresses.contains(try project_mod.hrefOf(arena, path))) continue;
            try out.append(arena, rule);
        }
        return out.items;
    }

    /// Whether `link` leads to `path`, and to `fragment` when one is given.
    pub fn leadsTo(self: *const Checker, link: Link, path: []const u8, fragment: []const u8) !bool {
        if (hasScheme(link.target) or util.starts(link.target, "//")) return false;
        const cut = pipeline.cutSuffix(link.target);
        const own = if (std.mem.findScalar(u8, link.target, '#')) |i| link.target[i + 1 ..] else "";
        if (fragment.len > 0 and !util.eql(own, fragment)) return false;
        const arena = self.project.arena();
        const href = if (cut.len == 0) link.source.href else try project_mod.hrefOf(arena, try self.toAbsolute(link.source, cut));
        return util.eql(href, try project_mod.hrefOf(arena, path));
    }
};

fn isPageFile(path: []const u8) bool {
    return util.ends(path, ".mdx") or util.ends(path, ".md");
}

pub fn hasScheme(target: []const u8) bool {
    for (target, 0..) |c, i| {
        if (c == ':') return i > 0;
        if (!std.ascii.isAlphanumeric(c) and c != '+' and c != '-' and c != '.') return false;
    }
    return false;
}

/// `:name` stands for one segment; `*` at the end of a segment for the rest.
fn redirectMatches(pattern: []const u8, href: []const u8) bool {
    var want = std.mem.tokenizeScalar(u8, pipeline.cutSuffix(pattern), '/');
    var have = std.mem.tokenizeScalar(u8, href, '/');
    while (want.next()) |segment| {
        if (util.ends(segment, "*")) return true;
        const got = have.next() orelse return false;
        if (segment[0] != ':' and !util.eql(segment, got)) return false;
    }
    return have.next() == null;
}

test "redirect sources" {
    const t = std.testing;
    try t.expect(redirectMatches("/old", "/old/"));
    try t.expect(redirectMatches("/old/:slug*", "/old/a/b/"));
    try t.expect(redirectMatches("/old/:id/x", "/old/7/x/"));
    try t.expect(!redirectMatches("/old/:id", "/old/7/x/"));
    try t.expect(!redirectMatches("/old", "/older/"));
}

test "links in source" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const text =
        \\[a](/a) ![b](b.png "t") `[no](/no)` [c][id]
        \\<Card title="x" href="/card" /> <a href={"/braces"}>y</a> <a href={computed}>z</a>
        \\<img src="/i.svg" />
        \\
        \\[id]: ./c.mdx
        \\[^1]: note
        \\- [`code`](/code) and [p](/p_(q))
    ;
    const source: Source = .{ .path = "x.mdx", .text = text, .masked = try project_mod.mask(arena, text), .snippet = false, .href = "/x/" };
    const found = try collect(arena, &source);
    const want = [_][]const u8{ "/a", "b.png", "/card", "/braces", "/i.svg", "./c.mdx", "/code", "/p_(q)" };
    try std.testing.expectEqual(want.len, found.len);
    for (want, found) |w, f| try std.testing.expectEqualStrings(w, f.target);
    try std.testing.expectEqual(5, source.at(found[5].offset).line);
}
