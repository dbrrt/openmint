const std = @import("std");
const util = @import("util.zig");
const config = @import("config.zig");
const docs_ref = @import("docs_ref.zig");
const markdown = @import("markdown.zig");
const openapi = @import("openapi.zig");
const document = @import("document.zig");
const style = @import("style.zig");

pub const Site = struct {
    gpa: std.mem.Allocator,
    arena_impl: *std.heap.ArenaAllocator,
    files: std.StringHashMap([]const u8),
    diagnostics: []config.Diagnostic,
    stamp: u64,
    page_count: usize,
    name: []const u8,

    pub fn deinit(self: *Site) void {
        const gpa = self.gpa;
        self.files.deinit();
        self.arena_impl.deinit();
        gpa.destroy(self.arena_impl);
        gpa.destroy(self);
    }

    pub fn hasErrors(self: Site) bool {
        for (self.diagnostics) |item| if (item.severity == .@"error") return true;
        return false;
    }
};

/// Finds the docs root: `start` or `start/docs`, whichever holds docs.json.
/// A directory with only the deprecated mint.json gives `error.MintJsonOnly`.
pub fn discover(io: std.Io, gpa: std.mem.Allocator, start: []const u8) ![]u8 {
    const direct = try util.join(gpa, &.{ start, "docs.json" });
    defer gpa.free(direct);
    if (util.exists(io, direct)) return gpa.dupe(u8, start);
    const nested = try util.join(gpa, &.{ start, "docs", "docs.json" });
    defer gpa.free(nested);
    if (util.exists(io, nested)) return util.join(gpa, &.{ start, "docs" });
    const legacy = try util.join(gpa, &.{ start, "mint.json" });
    defer gpa.free(legacy);
    const legacy_nested = try util.join(gpa, &.{ start, "docs", "mint.json" });
    defer gpa.free(legacy_nested);
    if (util.exists(io, legacy) or util.exists(io, legacy_nested)) return error.MintJsonOnly;
    return error.DocsNotFound;
}

pub const mint_json_message =
    "found mint.json but no docs.json. mint.json is deprecated and OpenMint reads docs.json only. " ++
    "Create docs.json (the Mintlify CLI generates it from mint.json: install it with `npm i -g mint`, " ++
    "run `mint dev` in the project, review the generated docs.json) and delete mint.json.";

const RefReader = struct {
    io: std.Io,
    root: []const u8,

    fn read(ctx: *anyopaque, arena: std.mem.Allocator, path: []const u8) anyerror![]u8 {
        const self: *RefReader = @ptrCast(@alignCast(ctx));
        const full = try util.join(arena, &.{ self.root, path });
        return util.readAll(self.io, arena, full);
    }
};

pub fn sourceStamp(io: std.Io, gpa: std.mem.Allocator, root: []const u8) !u64 {
    var stamp: u64 = 0;
    mix(&stamp, root);
    var dir = std.Io.Dir.cwd().openDir(io, root, .{ .iterate = true }) catch return stamp;
    defer dir.close(io);
    var walker = try dir.walk(gpa);
    defer walker.deinit();
    while (try walker.next(io)) |entry| {
        if (entry.kind != .file) continue;
        if (skipDir(entry.path)) continue;
        const full = try util.join(gpa, &.{ root, entry.path });
        defer gpa.free(full);
        const ns = util.mtimeNs(io, full) catch continue;
        stamp ^= @as(u64, @truncate(@as(u96, @bitCast(ns))));
        mix(&stamp, entry.path);
    }
    return stamp;
}

pub fn build(io: std.Io, gpa: std.mem.Allocator, root: []const u8, dev: bool) !*Site {
    const site = try gpa.create(Site);
    errdefer gpa.destroy(site);
    const arena_impl = try gpa.create(std.heap.ArenaAllocator);
    arena_impl.* = .init(gpa);
    const arena = arena_impl.allocator();
    site.* = .{
        .gpa = gpa,
        .arena_impl = arena_impl,
        .files = std.StringHashMap([]const u8).init(gpa),
        .diagnostics = &.{},
        .stamp = sourceStamp(io, gpa, root) catch 0,
        .page_count = 0,
        .name = "Docs",
    };
    errdefer {
        site.files.deinit();
        arena_impl.deinit();
        gpa.destroy(arena_impl);
    }

    var ref_reader = RefReader{ .io = io, .root = root };
    var load_diags: std.ArrayList(config.Diagnostic) = .empty;
    const loaded = try docs_ref.load(arena, .{ .ctx = &ref_reader, .read = RefReader.read }, "docs.json", &load_diags);
    const assembled = loaded.value orelse {
        site.diagnostics = load_diags.items;
        return site;
    };
    var cfg = config.parseValue(arena, assembled, &load_diags) catch |err| {
        site.diagnostics = try oneDiag(arena, "could not parse docs.json: {s}", .{@errorName(err)});
        return site;
    };
    site.name = cfg.name;

    var diags: std.ArrayList(config.Diagnostic) = .empty;
    for (cfg.diagnostics) |item| try diags.append(arena, item);

    var builder = Builder{
        .io = io,
        .arena = arena,
        .root = root,
        .cfg = &cfg,
        .specs = std.StringHashMap([]const openapi.Operation).init(arena),
        .diags = &diags,
        .snippets = &.{},
        .pages = .empty,
        .paths = std.StringHashMap(usize).init(arena),
        .dev = dev,
    };
    builder.snippets = try loadSnippets(&builder);
    try loadSpecs(&builder, cfg.nav);
    if (cfg.openapi) |spec| try ensureSpec(&builder, spec);
    for (cfg.nav) |*node| try expand(&builder, node);
    try walk(&builder, cfg.nav, "", "");
    try pullHidden(&builder);
    try linkNeighbors(&builder);
    try checkLinks(&builder);
    try copyAssets(&builder, site);
    cfg.stylesheets = try stylesheets(arena, site);

    for (builder.pages.items) |page| {
        const full = try document.render(arena, cfg, page, builder.pages.items, dev);
        try site.files.put(page.out_path, full);
    }
    try site.files.put("search.json", try searchIndex(arena, builder.pages.items));
    try site.files.put("llms.txt", try llms(arena, cfg, builder.pages.items));
    try site.files.put("assets/site.css", style.css);
    try site.files.put("assets/site.js", style.js);
    try site.files.put("robots.txt", "User-agent: *\nAllow: /\n");
    if (cfg.favicon_light == null) try site.files.put("favicon.svg", try document.faviconSvg(arena, cfg));
    try writeRedirects(&builder, site);
    const missing = document.Page{
        .href = "/404.html",
        .out_path = "404.html",
        .title = "Page not found",
        .sidebar = "Page not found",
        .description = "That page is not in this site.",
        .group = "",
        .html = "<p>That page is not in this site.</p>\n<p><a href=\"/\">Go home</a></p>\n",
        .headings = &.{},
        .plain = "Page not found",
        .in_nav = false,
        .noindex = true,
    };
    try site.files.put("404.html", try document.render(arena, cfg, missing, builder.pages.items, dev));

    site.diagnostics = diags.items;
    site.page_count = builder.pages.items.len;
    return site;
}

pub fn emit(site: *Site, io: std.Io, out_dir: []const u8) !void {
    try std.Io.Dir.cwd().createDirPath(io, out_dir);
    var it = site.files.iterator();
    while (it.next()) |entry| {
        const dest = try util.join(site.gpa, &.{ out_dir, entry.key_ptr.* });
        defer site.gpa.free(dest);
        try util.writeAll(io, dest, entry.value_ptr.*);
    }
}

const Builder = struct {
    io: std.Io,
    arena: std.mem.Allocator,
    root: []const u8,
    cfg: *config.Config,
    specs: std.StringHashMap([]const openapi.Operation),
    diags: *std.ArrayList(config.Diagnostic),
    snippets: []markdown.Snippet,
    pages: std.ArrayList(document.Page),
    paths: std.StringHashMap(usize),
    dev: bool,

    fn diag(self: *Builder, severity: config.Severity, comptime fmt: []const u8, args: anytype) !void {
        try self.diags.append(self.arena, .{
            .severity = severity,
            .message = try std.fmt.allocPrint(self.arena, fmt, args),
        });
    }
};

fn oneDiag(arena: std.mem.Allocator, comptime fmt: []const u8, args: anytype) ![]config.Diagnostic {
    const items = try arena.alloc(config.Diagnostic, 1);
    items[0] = .{ .severity = .@"error", .message = try std.fmt.allocPrint(arena, fmt, args) };
    return items;
}

fn loadSnippets(self: *Builder) ![]markdown.Snippet {
    const dir_path = try util.join(self.arena, &.{ self.root, "snippets" });
    var dir = std.Io.Dir.cwd().openDir(self.io, dir_path, .{ .iterate = true }) catch return &.{};
    defer dir.close(self.io);
    var walker = try dir.walk(self.arena);
    defer walker.deinit();
    var out: std.ArrayList(markdown.Snippet) = .empty;
    while (try walker.next(self.io)) |entry| {
        if (entry.kind != .file) continue;
        if (!util.ends(entry.path, ".mdx") and !util.ends(entry.path, ".md")) continue;
        const full = try util.join(self.arena, &.{ dir_path, entry.path });
        const text = util.readAll(self.io, self.arena, full) catch continue;
        const body = markdown.splitFrontmatter(text).body;
        const rel = try std.fmt.allocPrint(self.arena, "snippets/{s}", .{entry.path});
        try out.append(self.arena, .{ .path = rel, .body = body });
    }
    return out.items;
}

fn loadSpecs(self: *Builder, nodes: []config.Nav) !void {
    for (nodes) |node| {
        if (node.openapi) |spec| try ensureSpec(self, spec);
        try loadSpecs(self, node.children);
    }
}

fn ensureSpec(self: *Builder, spec_path: []const u8) !void {
    if (self.specs.contains(spec_path)) return;
    if (util.ends(spec_path, ".yaml") or util.ends(spec_path, ".yml")) {
        try self.diag(.@"error", "{s} is YAML. OpenMint reads OpenAPI JSON.", .{spec_path});
        return;
    }
    const value = openapi.load(self.arena, self.io, self.root, spec_path) catch |err| {
        try self.diag(.@"error", "could not read OpenAPI spec {s}: {s}", .{ spec_path, @errorName(err) });
        return;
    };
    const ops = openapi.collect(self.arena, value) catch |err| {
        try self.diag(.@"error", "could not read operations from {s}: {s}", .{ spec_path, @errorName(err) });
        return;
    };
    try self.specs.put(spec_path, ops);
}

fn expand(self: *Builder, node: *config.Nav) !void {
    for (node.children) |*child| try expand(self, child);
    if (!node.generate_all) return;
    const spec_path = node.openapi orelse return;
    const ops = self.specs.get(spec_path) orelse return;
    var tags: std.ArrayList([]const u8) = .empty;
    for (ops) |op| {
        var seen = false;
        for (tags.items) |tag| if (util.eql(tag, op.tag)) {
            seen = true;
        };
        if (!seen) try tags.append(self.arena, op.tag);
    }
    var children: std.ArrayList(config.Nav) = .empty;
    if (tags.items.len <= 1) {
        for (ops) |op| try children.append(self.arena, endpointNode(spec_path, op));
    } else {
        for (tags.items) |tag| {
            var inner: std.ArrayList(config.Nav) = .empty;
            for (ops) |op| if (util.eql(op.tag, tag)) try inner.append(self.arena, endpointNode(spec_path, op));
            try children.append(self.arena, .{
                .kind = .group,
                .label = tag,
                .openapi = spec_path,
                .children = inner.items,
            });
        }
    }
    node.children = children.items;
    node.generate_all = false;
}

fn endpointNode(spec_path: []const u8, op: openapi.Operation) config.Nav {
    return .{
        .kind = .endpoint,
        .label = op.summary,
        .endpoint_method = op.method,
        .endpoint_path = op.path,
        .openapi = spec_path,
    };
}

fn crumbOf(arena: std.mem.Allocator, tab: []const u8, group: []const u8) ![]const u8 {
    if (tab.len > 0 and group.len > 0) return std.fmt.allocPrint(arena, "{s} › {s}", .{ tab, group });
    if (tab.len > 0) return tab;
    return group;
}

fn walk(self: *Builder, nodes: []config.Nav, group: []const u8, tab: []const u8) !void {
    for (nodes) |*node| switch (node.kind) {
        .page => try addPage(self, node, group, tab, true),
        .endpoint => try addEndpoint(self, node, group, tab),
        .group => {
            const label = if (node.label.len > 0) node.label else group;
            try walk(self, node.children, label, tab);
            if (node.page) |path| {
                if (self.paths.get(path)) |index| {
                    node.href = self.pages.items[index].href;
                } else try addPagePath(self, node, path, label, tab, true);
            }
        },
        .tab, .dropdown, .version, .language, .product => try walk(self, node.children, group, node.label),
        else => try walk(self, node.children, group, tab),
    };
}

fn addPage(self: *Builder, node: *config.Nav, group: []const u8, tab: []const u8, in_nav: bool) !void {
    const path = node.page orelse return;
    try addPagePath(self, node, path, group, tab, in_nav);
}

fn addPagePath(self: *Builder, node: *config.Nav, path: []const u8, group: []const u8, tab: []const u8, in_nav: bool) !void {
    if (self.paths.get(path)) |index| {
        node.href = self.pages.items[index].href;
        node.page_index = index;
        if (node.label.len == 0) node.label = self.pages.items[index].sidebar;
        return;
    }
    const file = try findSource(self, path) orelse {
        try self.diag(.@"error", "missing page {s}.mdx", .{path});
        return;
    };
    const text = util.readAll(self.io, self.arena, file) catch |err| {
        try self.diag(.@"error", "could not read {s}: {s}", .{ path, @errorName(err) });
        return;
    };
    const split = markdown.splitFrontmatter(text);
    const meta = markdown.parseFrontmatter(split.meta);
    const rendered = try markdown.render(self.arena, split.body, .{
        .snippets = self.snippets,
        .variables = self.cfg.variables,
    });
    for (rendered.warnings) |warning| try self.diag(.warning, "{s}: {s}", .{ path, warning });
    const title = meta.title orelse if (rendered.headings.len > 0) rendered.headings[0].text else path;
    const sidebar = meta.sidebar_title orelse if (node.label.len > 0) node.label else title;
    const href = try hrefFor(self.arena, path);
    const body = try rewriteHrefs(self.arena, rendered.html);
    var updated: ?[]const u8 = meta.last_updated;
    if (updated == null and self.cfg.timestamps) {
        if (util.mtimeNs(self.io, file)) |ns| {
            updated = try util.formatDate(self.arena, ns);
        } else |_| {}
    }
    const page = document.Page{
        .href = href,
        .out_path = try outPath(self.arena, href),
        .title = title,
        .sidebar = sidebar,
        .description = meta.description orelse "",
        .group = group,
        .crumb = try crumbOf(self.arena, tab, group),
        .html = body,
        .headings = rendered.headings,
        .plain = rendered.plain,
        .in_nav = in_nav,
        .wide = meta.mode != null and util.eql(meta.mode.?, "wide"),
        .updated = updated,
    };
    const index = self.pages.items.len;
    try self.pages.append(self.arena, page);
    try self.paths.put(path, index);
    node.href = href;
    node.page_index = index;
    if (node.kind != .group) {
        if (node.label.len == 0) node.label = sidebar;
        node.kind = .page;
        node.page = path;
    }
}

fn addEndpoint(self: *Builder, node: *config.Nav, group: []const u8, tab: []const u8) !void {
    const method = node.endpoint_method orelse return;
    const path = node.endpoint_path orelse return;
    const spec_path = node.openapi orelse self.cfg.openapi orelse {
        try self.diag(.@"error", "{s} {s} has no OpenAPI spec", .{ method, path });
        return;
    };
    const ops = self.specs.get(spec_path) orelse {
        try self.diag(.@"error", "OpenAPI spec {s} did not load", .{spec_path});
        return;
    };
    const op = openapi.find(ops, method, path) orelse {
        try self.diag(.@"error", "{s} {s} is not in {s}", .{ method, path, spec_path });
        return;
    };
    const tag_slug = try util.slugify(self.arena, op.tag);
    var href = try std.fmt.allocPrint(self.arena, "/reference/{s}/{s}/", .{ tag_slug, op.slug });
    var n: usize = 2;
    while (hrefTaken(self.pages.items, href)) : (n += 1) {
        href = try std.fmt.allocPrint(self.arena, "/reference/{s}/{s}-{d}/", .{ tag_slug, op.slug, n });
    }
    const key = href[1 .. href.len - 1];
    const page = document.Page{
        .href = href,
        .out_path = try outPath(self.arena, href),
        .title = op.summary,
        .sidebar = op.summary,
        .description = if (op.description.len > 0) op.description else op.summary,
        .group = if (group.len > 0) group else op.tag,
        .crumb = try crumbOf(self.arena, tab, if (group.len > 0) group else op.tag),
        .html = op.html,
        .headings = &.{},
        .plain = op.plain,
        .in_nav = true,
        .wide = true,
    };
    const index = self.pages.items.len;
    try self.pages.append(self.arena, page);
    try self.paths.put(key, index);
    node.href = href;
    node.page_index = index;
    node.label = op.summary;
}

fn hrefTaken(pages: []const document.Page, href: []const u8) bool {
    for (pages) |page| if (util.eql(page.href, href)) return true;
    return false;
}

fn pullHidden(self: *Builder) !void {
    var guard: usize = 0;
    while (guard < 6) : (guard += 1) {
        const before = self.pages.items.len;
        var found: std.ArrayList([]const u8) = .empty;
        for (self.pages.items) |page| try collectPageHrefs(self.arena, page.html, &found);
        for (found.items) |path| {
            if (self.paths.contains(path)) continue;
            if (try findSource(self, path) == null) continue;
            var node = config.Nav{ .kind = .page, .page = path };
            try addPagePath(self, &node, path, "", "", false);
            if (self.paths.get(path)) |index| self.pages.items[index].in_nav = false;
        }
        if (self.pages.items.len == before) break;
    }
}

fn linkNeighbors(self: *Builder) !void {
    var order: std.ArrayList(usize) = .empty;
    try flatten(self.cfg.nav, &order, self.arena);
    var previous: ?usize = null;
    for (order.items) |index| {
        if (!self.pages.items[index].in_nav) continue;
        if (previous) |prev| {
            self.pages.items[prev].next = index;
            self.pages.items[index].prev = prev;
        }
        previous = index;
    }
}

fn flatten(nodes: []const config.Nav, order: *std.ArrayList(usize), arena: std.mem.Allocator) !void {
    for (nodes) |node| {
        if (node.kind == .group) if (node.page_index) |index| try order.append(arena, index);
        if (node.page_index) |index| if (node.kind == .page or node.kind == .endpoint) try order.append(arena, index);
        try flatten(node.children, order, arena);
    }
}

fn checkLinks(self: *Builder) !void {
    var hrefs = std.StringHashMap(void).init(self.arena);
    for (self.pages.items) |page| try hrefs.put(page.href, {});
    for (self.pages.items) |page| {
        var links: std.ArrayList([]const u8) = .empty;
        try collectRawHrefs(self.arena, page.html, &links);
        for (links.items) |href| {
            if (href.len == 0 or href[0] == '#' or util.starts(href, "mailto:") or util.starts(href, "http://") or util.starts(href, "https://") or util.starts(href, "//")) continue;
            if (!util.starts(href, "/")) continue;
            const cut = cutSuffix(href);
            if (isAsset(cut)) {
                const rel = if (cut.len > 0 and cut[0] == '/') cut[1..] else cut;
                const full = try util.join(self.arena, &.{ self.root, rel });
                if (!util.exists(self.io, full) and !util.eql(rel, "favicon.svg") and !util.eql(rel, "assets/site.css") and !util.eql(rel, "assets/site.js")) {
                    try self.diag(.warning, "{s} links to missing file {s}", .{ page.href, cut });
                }
                continue;
            }
            const normalized = try hrefFor(self.arena, pageKey(cut));
            if (!hrefs.contains(normalized) and !util.eql(normalized, "/404.html")) {
                try self.diag(.warning, "{s} links to {s}, which is not a page", .{ page.href, href });
            }
        }
    }
}

fn findSource(self: *Builder, page: []const u8) !?[]u8 {
    const suffixes = [_][]const u8{ ".mdx", ".md", "/index.mdx", "/index.md" };
    for (suffixes) |suffix| {
        const rel = try std.fmt.allocPrint(self.arena, "{s}{s}", .{ page, suffix });
        const full = try util.join(self.arena, &.{ self.root, rel });
        if (util.exists(self.io, full)) return full;
    }
    return null;
}

fn hrefFor(arena: std.mem.Allocator, page: []const u8) ![]u8 {
    if (page.len == 0 or util.eql(page, "index")) return arena.dupe(u8, "/");
    return std.fmt.allocPrint(arena, "/{s}/", .{page});
}

fn outPath(arena: std.mem.Allocator, href: []const u8) ![]u8 {
    if (util.eql(href, "/")) return arena.dupe(u8, "index.html");
    const body = std.mem.trim(u8, href, "/");
    return std.fmt.allocPrint(arena, "{s}/index.html", .{body});
}

fn pageKey(href: []const u8) []const u8 {
    var s = href;
    if (s.len > 0 and s[0] == '/') s = s[1..];
    if (s.len > 0 and s[s.len - 1] == '/') s = s[0 .. s.len - 1];
    s = util.stripExt(s);
    if (util.ends(s, "/index")) s = s[0 .. s.len - 6];
    if (s.len == 0) return "index";
    return s;
}

fn cutSuffix(href: []const u8) []const u8 {
    var end = href.len;
    if (std.mem.findScalar(u8, href, '#')) |i| end = @min(end, i);
    if (std.mem.findScalar(u8, href, '?')) |i| end = @min(end, i);
    return href[0..end];
}

fn isAsset(path: []const u8) bool {
    return util.isAssetExt(path);
}

fn rewriteHrefs(arena: std.mem.Allocator, html: []const u8) ![]u8 {
    var buf: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    while (i < html.len) {
        if (std.mem.startsWith(u8, html[i..], "href=\"")) {
            try buf.appendSlice(arena, "href=\"");
            i += 6;
            const start = i;
            while (i < html.len and html[i] != '"') i += 1;
            const href = html[start..i];
            try buf.appendSlice(arena, try normalizeHref(arena, href));
            continue;
        }
        try buf.append(arena, html[i]);
        i += 1;
    }
    return buf.items;
}

fn normalizeHref(arena: std.mem.Allocator, href: []const u8) ![]const u8 {
    if (href.len == 0 or href[0] == '#' or util.starts(href, "mailto:") or util.starts(href, "http://") or util.starts(href, "https://") or util.starts(href, "//")) return href;
    if (!util.starts(href, "/")) return href;
    const hash = std.mem.findScalar(u8, href, '#') orelse href.len;
    const query = std.mem.findScalar(u8, href[0..hash], '?') orelse hash;
    const path = href[0..query];
    if (isAsset(path)) return href;
    const key = pageKey(path);
    const base = try hrefFor(arena, key);
    if (query == href.len) return base;
    return try std.fmt.allocPrint(arena, "{s}{s}", .{ base, href[query..] });
}

fn collectPageHrefs(arena: std.mem.Allocator, html: []const u8, out: *std.ArrayList([]const u8)) !void {
    var raw: std.ArrayList([]const u8) = .empty;
    try collectRawHrefs(arena, html, &raw);
    for (raw.items) |href| {
        if (!util.starts(href, "/")) continue;
        const path = cutSuffix(href);
        if (isAsset(path)) continue;
        try out.append(arena, pageKey(path));
    }
}

fn collectRawHrefs(arena: std.mem.Allocator, html: []const u8, out: *std.ArrayList([]const u8)) !void {
    var i: usize = 0;
    while (i + 6 < html.len) : (i += 1) {
        if (!std.mem.startsWith(u8, html[i..], "href=\"")) continue;
        i += 6;
        const start = i;
        while (i < html.len and html[i] != '"') i += 1;
        try out.append(arena, html[start..i]);
    }
}

fn searchIndex(arena: std.mem.Allocator, pages: []const document.Page) ![]u8 {
    var buf: std.ArrayList(u8) = .empty;
    try buf.append(arena, '[');
    var first = true;
    for (pages) |page| {
        try writeHit(&buf, arena, &first, page.title, page.href, if (page.description.len > 0) page.description else clip(page.plain, 180), page.crumb, "page");
        for (page.headings) |heading| if (heading.level == 2 or heading.level == 3) {
            const href = try std.fmt.allocPrint(arena, "{s}#{s}", .{ page.href, heading.id });
            const crumb = try std.fmt.allocPrint(arena, "{s} › {s}", .{ page.title, heading.text });
            try writeHit(&buf, arena, &first, heading.text, href, page.title, crumb, "heading");
        };
    }
    try buf.append(arena, ']');
    return buf.items;
}

fn writeHit(buf: *std.ArrayList(u8), arena: std.mem.Allocator, first: *bool, title: []const u8, href: []const u8, detail: []const u8, crumb: []const u8, kind: []const u8) !void {
    if (!first.*) try buf.append(arena, ',');
    first.* = false;
    try buf.appendSlice(arena, "{\"t\":");
    try jsonString(buf, arena, title);
    try buf.appendSlice(arena, ",\"h\":");
    try jsonString(buf, arena, href);
    try buf.appendSlice(arena, ",\"d\":");
    try jsonString(buf, arena, detail);
    try buf.appendSlice(arena, ",\"g\":");
    try jsonString(buf, arena, crumb);
    try buf.appendSlice(arena, ",\"k\":");
    try jsonString(buf, arena, kind);
    try buf.append(arena, '}');
}

fn jsonString(buf: *std.ArrayList(u8), arena: std.mem.Allocator, s: []const u8) !void {
    try buf.append(arena, '"');
    for (s) |c| switch (c) {
        '"' => try buf.appendSlice(arena, "\\\""),
        '\\' => try buf.appendSlice(arena, "\\\\"),
        '\n', '\r' => try buf.append(arena, ' '),
        else => if (c >= 0x20) try buf.append(arena, c),
    };
    try buf.append(arena, '"');
}

fn clip(s: []const u8, n: usize) []const u8 {
    if (s.len <= n) return s;
    return s[0..n];
}

fn llms(arena: std.mem.Allocator, cfg: config.Config, pages: []const document.Page) ![]u8 {
    var buf: std.ArrayList(u8) = .empty;
    try buf.print(arena, "# {s}\n\n", .{cfg.name});
    if (cfg.description.len > 0) try buf.print(arena, "> {s}\n\n", .{cfg.description});
    try buf.appendSlice(arena, "## Pages\n\n");
    for (pages) |page| {
        try buf.print(arena, "- [{s}]({s})", .{ page.title, page.href });
        if (page.description.len > 0) try buf.print(arena, ": {s}", .{page.description});
        try buf.append(arena, '\n');
    }
    return buf.items;
}

fn copyAssets(self: *Builder, site: *Site) !void {
    var dir = std.Io.Dir.cwd().openDir(self.io, self.root, .{ .iterate = true }) catch return;
    defer dir.close(self.io);
    var walker = try dir.walk(self.arena);
    defer walker.deinit();
    while (try walker.next(self.io)) |entry| {
        if (entry.kind != .file) continue;
        if (skipDir(entry.path)) continue;
        if (util.ends(entry.path, ".md") or util.ends(entry.path, ".mdx") or util.ends(entry.path, ".zig")) continue;
        const base = std.fs.path.basename(entry.path);
        if (util.eql(base, "docs.json") or util.eql(base, "build.zig") or util.eql(base, "build.zig.zon")) continue;
        const full = try util.join(self.arena, &.{ self.root, entry.path });
        const bytes = util.readAll(self.io, self.arena, full) catch continue;
        const key = try self.arena.dupe(u8, entry.path);
        try site.files.put(key, bytes);
    }
}

/// Every `.css` file in the project loads on every page, after the theme.
/// Mintlify does not document an order, so paths are sorted to keep builds stable.
fn stylesheets(arena: std.mem.Allocator, site: *Site) ![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    var it = site.files.keyIterator();
    while (it.next()) |key| if (util.ends(key.*, ".css")) try out.append(arena, key.*);
    std.mem.sort([]const u8, out.items, {}, struct {
        fn less(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.lessThan(u8, a, b);
        }
    }.less);
    return out.items;
}

fn writeRedirects(self: *Builder, site: *Site) !void {
    for (self.cfg.redirects) |redirect| {
        const dest = try outPath(self.arena, try normalizeHref(self.arena, redirect.source));
        var html: std.ArrayList(u8) = .empty;
        try html.appendSlice(self.arena, "<!DOCTYPE html><meta charset=\"utf-8\"><meta http-equiv=\"refresh\" content=\"0; url=");
        try util.appendEscaped(&html, self.arena, redirect.destination);
        try html.appendSlice(self.arena, "\"><title>Redirect</title><p><a href=\"");
        try util.appendEscaped(&html, self.arena, redirect.destination);
        try html.appendSlice(self.arena, "\">Continue</a></p>");
        try site.files.put(dest, html.items);
    }
}

fn skipDir(path: []const u8) bool {
    var start: usize = 0;
    while (start <= path.len) {
        const rel = std.mem.findScalarPos(u8, path, start, '/') orelse path.len;
        const part = path[start..rel];
        if (util.eql(part, ".git") or util.eql(part, ".zig-cache") or util.eql(part, "zig-out") or util.eql(part, "node_modules") or util.eql(part, ".openmint") or util.eql(part, "dist") or util.eql(part, "src")) return true;
        if (rel == path.len) break;
        start = rel + 1;
    }
    return false;
}

fn mix(h: *u64, bytes: []const u8) void {
    for (bytes) |c| {
        h.* ^= c;
        h.* *%= 1099511628211;
    }
}

test "build a one page site" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{ .iterate = true });
    defer tmp.cleanup();
    try tmp.dir.writeFile(io, .{
        .sub_path = "docs.json",
        .data =
        \\{"name":"T","colors":{"primary":"#0D9373"},"navigation":{"pages":["index"]}}
        ,
    });
    try tmp.dir.writeFile(io, .{
        .sub_path = "index.mdx",
        .data =
        \\---
        \\title: Hello
        \\---
        \\See [next](/missing) and **OpenMint**.
        ,
    });
    try tmp.dir.writeFile(io, .{ .sub_path = "b.css", .data = "p{}" });
    try tmp.dir.writeFile(io, .{ .sub_path = "a.css", .data = "p{}" });
    const cwd = try std.process.currentPathAlloc(io, gpa);
    defer gpa.free(cwd);
    const root = try std.fs.path.join(gpa, &.{ cwd, ".zig-cache", "tmp", &tmp.sub_path });
    defer gpa.free(root);
    var site = try build(io, gpa, root, false);
    defer site.deinit();
    try std.testing.expectEqual(@as(usize, 1), site.page_count);
    const home = site.files.get("index.html") orelse return error.TestExpectedEqual;
    try std.testing.expect(std.mem.find(u8, home, "Hello") != null);
    try std.testing.expect(std.mem.find(u8, home, "<strong>OpenMint</strong>") != null);
    try std.testing.expect(site.files.get("search.json") != null);
    try std.testing.expect(site.files.get("assets/site.css") != null);
    // Author stylesheets load on every page in a stable order.
    const first = std.mem.find(u8, home, "href=\"/a.css\"") orelse return error.TestExpectedEqual;
    const second = std.mem.find(u8, home, "href=\"/b.css\"") orelse return error.TestExpectedEqual;
    try std.testing.expect(first < second);
}
