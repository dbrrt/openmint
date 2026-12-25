const std = @import("std");
const util = @import("util.zig");
const config = @import("config.zig");
const docs_ref = @import("docs_ref.zig");
const markdown = @import("markdown.zig");
const exporter = @import("export.zig");
const feed = @import("feed.zig");
const openapi = @import("openapi.zig");
const remote = @import("remote.zig");
const document = @import("document.zig");
const extra_pages = @import("extra_pages.zig");
const discovery = @import("discovery.zig");
const frontmatter = @import("frontmatter.zig");
const search_index = @import("search_index.zig");
const switchers = @import("switchers.zig");
const glob = @import("glob.zig");
const style = @import("style.zig");
const icons = @import("icons.zig");

pub const Site = struct {
    gpa: std.mem.Allocator,
    arena_impl: *std.heap.ArenaAllocator,
    files: std.StringHashMap([]const u8),
    diagnostics: []config.Diagnostic,
    stamp: u64,
    page_count: usize,
    name: []const u8,
    /// Every built page, the 404 and search pages excepted.
    pages: []const document.Page = &.{},
    /// Null when docs.json could not be read.
    config: ?config.Config = null,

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
    return buildCached(io, gpa, root, dev, null);
}

/// `build` for a server that builds often: `downloads` keeps remote files.
pub fn buildCached(io: std.Io, gpa: std.mem.Allocator, root: []const u8, dev: bool, downloads: ?*remote.Cache) !*Site {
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
        .gpa = gpa,
        .io = io,
        .arena = arena,
        .root = root,
        .cfg = &cfg,
        .specs = .init(arena),
        .api = apiOptions(arena, cfg),
        .diags = &diags,
        .snippets = &.{},
        .pages = .empty,
        .reach = .empty,
        .listed = try cloneNav(arena, cfg.nav),
        .paths = std.StringHashMap(usize).init(arena),
        .ignore = try glob.Ignore.load(io, arena, root),
        .dev = dev,
        .downloads = downloads,
    };
    builder.snippets = try loadSnippets(&builder);
    try loadSpecs(&builder, cfg.nav);
    if (cfg.openapi) |spec| try ensureSpec(&builder, spec.source);
    for (cfg.nav) |*node| try expand(&builder, node);
    try walk(&builder, cfg.nav, "", .{}, .{});
    try addUnlisted(&builder);
    settle(&builder);
    for (builder.pages.items) |*page| page.related = try relatedLinks(&builder, page.*);
    try linkNeighbors(&builder);
    try checkLinks(&builder);
    try copyAssets(&builder, site);
    cfg.stylesheets = try filesEnding(arena, site, ".css");
    cfg.scripts = try filesEnding(arena, site, ".js");

    const instructions = try discovery.instructions(arena, cfg);
    for (builder.pages.items) |*page| {
        // In navigation order, and only once every address is known.
        if (page.hasMarkdown()) page.markdown = try exporter.linkPages(arena, page.markdown, MarkdownLinks{ .builder = &builder });
    }
    for (builder.pages.items) |page| {
        const full = try document.render(arena, cfg, page, builder.pages.items, dev);
        try site.files.put(page.out_path, full);
        if (page.hasMarkdown()) {
            const text = try markdownFile(arena, page, instructions);
            try site.files.put((try document.markdownPath(arena, page.href))[1..], text);
        }
        if (page.feed.len > 0) {
            const xml = try feed.write(arena, .{
                .title = page.title,
                .description = page.description,
                .copyright = cfg.name,
                .base = cfg.address(arena),
                .href = page.href,
            }, page.feed);
            try site.files.put((try document.feedPath(arena, page.href))[1..], xml);
        }
    }
    try site.files.put("search.json", try search_index.write(arena, builder.pages.items));
    try writeDiscovery(&builder, site);
    try site.files.put("assets/site.css", try std.mem.concat(arena, u8, &.{ icons.credits, try style.css(arena, cfg.theme, cfg.theme_version) }));
    try site.files.put("assets/site.js", style.js);
    if (cfg.favicon_light == null) try site.files.put("favicon.svg", try document.faviconSvg(arena, cfg));
    try writeRedirects(&builder, site);
    try site.files.put("404.html", try document.render(arena, cfg, try extra_pages.missing(arena, cfg, builder.pages.items), builder.pages.items, dev));
    // An author's own `search` page wins over the generated one.
    if (cfg.theme_version != 1 and !site.files.contains("search/index.html")) {
        try site.files.put("search/index.html", try document.render(arena, cfg, try extra_pages.search(arena), builder.pages.items, dev));
    }

    site.diagnostics = diags.items;
    site.page_count = builder.pages.items.len;
    site.pages = builder.pages.items;
    site.config = cfg;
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
    gpa: std.mem.Allocator,
    io: std.Io,
    arena: std.mem.Allocator,
    root: []const u8,
    cfg: *config.Config,
    /// Null for a file that could not be read.
    specs: std.StringHashMap(?Loaded),
    api: openapi.Options,
    diags: *std.ArrayList(config.Diagnostic),
    snippets: []markdown.Snippet,
    pages: std.ArrayList(document.Page),
    /// How the navigation reaches each page; null for unlisted pages.
    reach: std.ArrayList(?Reach),
    /// The navigation as written, before specs add pages to it.
    listed: []const config.Nav,
    paths: std.StringHashMap(usize),
    ignore: glob.Ignore,
    /// Found when a page first asks for them.
    spec_files: ?[]const []const u8 = null,
    dev: bool,
    downloads: ?*remote.Cache,

    fn diag(self: *Builder, severity: config.Severity, rule: []const u8, file: []const u8, comptime fmt: []const u8, args: anytype) !void {
        try self.diags.append(self.arena, .{
            .severity = severity,
            .message = try std.fmt.allocPrint(self.arena, fmt, args),
            .rule = rule,
            .file = file,
        });
    }

    fn relative(self: *Builder, full: []const u8) []const u8 {
        if (!util.starts(full, self.root)) return full;
        return std.mem.trimStart(u8, full[self.root.len..], "/");
    }
};

/// What a page inherits from the navigation entries above it.
const Reach = struct {
    hidden: bool = false,
    /// Hidden, but `searchable: true` keeps it in search and the sitemap.
    admitted: bool = false,
    boost: f64 = 1,
    /// Under the default language and version.
    primary: bool = true,

    fn enter(self: Reach, node: config.Nav, is_default: bool) Reach {
        var out = self;
        if (node.hidden and !(self.hidden and self.admitted)) out.admitted = node.searchable;
        out.hidden = self.hidden or node.hidden;
        out.boost = node.boost orelse self.boost;
        if (node.kind == .language or node.kind == .version) out.primary = self.primary and is_default;
        return out;
    }

    /// A page listed twice is as visible as its most visible entry.
    fn merge(self: Reach, other: Reach) Reach {
        var out = self;
        if (self.hidden and !other.hidden) out = other;
        out.admitted = self.admitted or other.admitted;
        out.primary = self.primary or other.primary;
        return out;
    }
};

fn cloneNav(arena: std.mem.Allocator, nodes: []const config.Nav) std.mem.Allocator.Error![]const config.Nav {
    const out = try arena.dupe(config.Nav, nodes);
    for (out) |*node| node.children = @constCast(try cloneNav(arena, node.children));
    return out;
}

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
        if (node.openapi) |spec| if (node.kind == .endpoint or node.generate_all) try ensureSpec(self, spec.source);
        try loadSpecs(self, node.children);
    }
}

const Loaded = struct { value: std.json.Value, ops: []const openapi.Operation };

fn ensureSpec(self: *Builder, path: []const u8) !void {
    if (self.specs.contains(path)) return;
    var failure: openapi.Failure = .{};
    if (openapi.load(self.arena, self.io, self.root, path, self.downloads, &failure)) |value| {
        try self.specs.put(path, .{ .value = value, .ops = try openapi.collect(self.arena, value) });
    } else |err| {
        if (err == error.OutOfMemory) return err;
        try self.specs.put(path, null);
        try self.diag(.@"error", "openapi-spec", path, "cannot use the OpenAPI file {s}: {s}", .{ path, failure.message });
    }
}

/// The `api` settings that change how endpoint pages look.
fn apiOptions(arena: std.mem.Allocator, cfg: config.Config) openapi.Options {
    var out = openapi.Options{ .theme_version = cfg.theme_version };
    out.display = displayOf(textAt(arena, cfg, "api.playground.display")) orelse .interactive;
    out.required_only = util.eql(textAt(arena, cfg, "api.examples.defaults"), "required");
    if (cfg.get(arena, "api.examples.autogenerate")) |value| out.autogenerate = !(value == .bool and !value.bool);
    out.languages = strings(arena, cfg.get(arena, "api.examples.languages"));
    out.post = strings(arena, cfg.get(arena, "api.params.post"));
    return out;
}

/// `auth` needs readers who sign in, which a static site does not have.
fn displayOf(name: []const u8) ?openapi.Display {
    if (util.eql(name, "auth")) return .none;
    return std.meta.stringToEnum(openapi.Display, name);
}

fn textAt(arena: std.mem.Allocator, cfg: config.Config, path: []const u8) []const u8 {
    const value = cfg.get(arena, path) orelse return "";
    return if (value == .string) value.string else "";
}

fn strings(arena: std.mem.Allocator, value: ?std.json.Value) []const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    for (util.jsonArray(value orelse return &.{}) orelse &.{}) |item| if (item == .string) out.append(arena, item.string) catch return &.{};
    return out.items;
}

/// Whether the navigation lists an operation of the file. Then only listed
/// operations get pages.
fn listsEndpoint(nodes: []const config.Nav, source: []const u8) bool {
    for (nodes) |node| {
        if (node.kind == .endpoint) if (node.openapi) |spec| if (util.eql(spec.source, source)) return true;
        if (listsEndpoint(node.children, source)) return true;
    }
    return false;
}

fn expand(self: *Builder, node: *config.Nav) !void {
    for (node.children) |*child| try expand(self, child);
    if (!node.generate_all) return;
    node.generate_all = false;
    const spec = node.openapi orelse return;
    const loaded = (self.specs.get(spec.source) orelse return) orelse return;
    // Pages made here have a tag; those the author listed do not.
    if (listsEndpoint(self.listed, spec.source)) {
        try self.diag(.warning, "openapi-build", "docs.json", "\"{s}\" makes no pages: the navigation lists single operations of {s}, so only those are shown", .{ node.label, spec.source });
        return;
    }
    var tags: std.ArrayList([]const u8) = .empty;
    for (loaded.ops) |op| {
        for (tags.items) |tag| {
            if (util.eql(tag, op.tag)) break;
        } else try tags.append(self.arena, op.tag);
    }
    var children: std.ArrayList(config.Nav) = .empty;
    // A group named by the author needs no second group inside it.
    if (tags.items.len <= 1 and node.kind == .group) {
        for (loaded.ops) |op| try children.append(self.arena, endpointNode(spec, op));
    } else for (tags.items) |tag| {
        var inner: std.ArrayList(config.Nav) = .empty;
        for (loaded.ops) |op| if (util.eql(op.tag, tag)) try inner.append(self.arena, endpointNode(spec, op));
        try children.append(self.arena, .{
            .kind = .group,
            .label = if (tag.len > 0) openapi.tagLabel(loaded.value, tag) else "API Reference",
            .openapi = spec,
            .children = inner.items,
        });
    }
    node.children = children.items;
}

fn endpointNode(spec: config.Spec, op: openapi.Operation) config.Nav {
    return .{
        .kind = .endpoint,
        .label = op.title,
        .endpoint_method = op.method,
        .endpoint_path = op.path,
        .openapi = spec,
    };
}

fn crumbOf(arena: std.mem.Allocator, tab: []const u8, group: []const u8) ![]const u8 {
    if (tab.len > 0 and group.len > 0) return std.fmt.allocPrint(arena, "{s} › {s}", .{ tab, group });
    if (tab.len > 0) return tab;
    return group;
}

fn walk(self: *Builder, nodes: []config.Nav, group: []const u8, at: document.Place, above: Reach) !void {
    const fallback = switchers.defaultIndex(nodes);
    for (nodes, 0..) |*node, index| {
        const reach = above.enter(node.*, index == fallback);
        switch (node.kind) {
            .page => if (node.page) |path| try addPagePath(self, node, path, group, at, reach),
            .endpoint => try addEndpoint(self, node, group, at, reach),
            .group => {
                const label = if (node.label.len > 0) node.label else group;
                try walk(self, node.children, label, at, reach);
                if (node.page) |path| {
                    if (self.paths.get(path)) |known| {
                        node.href = self.pages.items[known].href;
                    } else try addPagePath(self, node, path, label, at, reach);
                }
            },
            .tab, .dropdown, .version, .language, .product => {
                var inner = at;
                inner.section = node.label;
                switch (node.kind) {
                    .tab => inner.tab = node.label,
                    .version => inner.version = node.label,
                    .language => inner.language = node.label,
                    .product => inner.product = node.label,
                    else => {},
                }
                try walk(self, node.children, group, inner, reach);
            },
            else => try walk(self, node.children, group, at, reach),
        }
    }
}

fn addPagePath(self: *Builder, node: *config.Nav, path: []const u8, group: []const u8, at: document.Place, reach: ?Reach) !void {
    if (self.paths.get(path)) |index| {
        const known = &self.reach.items[index];
        if (reach) |r| known.* = if (known.*) |k| k.merge(r) else r;
        node.href = self.pages.items[index].href;
        node.page_index = index;
        if (self.pages.items[index].meta.hidden == true) node.hidden = true;
        if (node.label.len == 0) node.label = self.pages.items[index].sidebar;
        return;
    }
    const file = try findSource(self, path) orelse {
        try self.diag(.@"error", "missing-nav-page", "docs.json", "missing page {s}.mdx", .{path});
        return;
    };
    const text = util.readAll(self.io, self.arena, file) catch |err| {
        try self.diag(.@"error", "missing-nav-page", "docs.json", "could not read {s}: {s}", .{ path, @errorName(err) });
        return;
    };
    const split = markdown.splitFrontmatter(text);
    const meta = markdown.parseFrontmatter(split.meta);
    const rendered = try markdown.render(self.arena, split.body, .{
        .snippets = self.snippets,
        .variables = self.cfg.variables,
        .theme_version = self.cfg.theme_version,
        .icon_library = self.cfg.icon_library,
        .updates_per_page = meta.updates_per_page,
        .filter_match_all = meta.filter_match_all,
    });
    for (rendered.warnings) |warning| try self.diag(.warning, "component", self.relative(file), "{s}: {s}", .{ path, warning });
    const title = meta.title orelse try titleFrom(self.arena, path);
    const description = try frontmatter.joined(self.arena, meta, "description") orelse "";
    const sidebar = meta.sidebar_title orelse if (node.label.len > 0) node.label else title;
    const file_name = self.relative(file);
    const href = try hrefFor(self.arena, path);
    const body = try rewriteHrefs(self.arena, rendered.html);
    var updated: ?[]const u8 = meta.last_updated;
    if (updated == null and self.cfg.timestamps) {
        if (util.mtimeNs(self.io, file)) |ns| {
            updated = try util.formatDate(self.arena, ns);
        } else |_| {}
    }
    var page = document.Page{
        .href = href,
        .out_path = try outPath(self.arena, href),
        .source = self.relative(file),
        .title = title,
        .sidebar = sidebar,
        .description = description,
        .group = group,
        .crumb = try crumbOf(self.arena, at.section, group),
        .html = body,
        .headings = rendered.headings,
        .plain = rendered.plain,
        .meta = meta,
        .keywords = try joinList(self.arena, meta.list("keywords")),
        .place = at,
        .wide = meta.mode != null and util.eql(meta.mode.?, "wide"),
        .updated = updated,
        .rail = try rewriteHrefs(self.arena, rendered.rail),
        .rail_kind = rendered.rail_kind,
        .markdown = try exporter.toMarkdown(self.arena, split.body, .{ .snippets = self.snippets, .variables = self.cfg.variables }),
        .feed = rendered.feed,
        .rss_button = meta.rss,
    };
    if (meta.get("openapi")) |reference| {
        if (try operationFor(self, reference, file_name)) |bound| {
            const named = meta.sidebar_title != null or node.label.len > 0;
            try bindOperation(self, &page, bound, meta);
            if (meta.title == null) page.title = bound.op.title;
            if (meta.title == null and !named) page.sidebar = bound.op.title;
            if (!meta.hide_api_marker) node.endpoint_method = bound.op.method;
            if (node.tag == null and bound.op.deprecated and meta.tag == null) node.tag = "deprecated";
        }
    } else if (meta.get("api")) |reference| if (std.mem.findScalar(u8, reference, ' ')) |space| {
        const method = reference[0..space];
        if (self.cfg.theme_version != 1) {
            var head: std.ArrayList(u8) = .empty;
            try openapi.writeEndpoint(&head, self.arena, method, util.trim(reference[space..]), false);
            page.html = try std.mem.concat(self.arena, u8, &.{ head.items, page.html });
        }
        if (!meta.hide_api_marker) node.endpoint_method = method;
    };
    if (node.tag == null) node.tag = meta.tag orelse if (meta.deprecated) "deprecated" else null;
    if (node.icon == null) if (meta.icon) |name| if (name.len > 0) {
        const found = try icons.resolve(self.arena, self.cfg.icon_library, name, meta.icon_type);
        if (!found.known) try self.diag(.warning, "unknown-icon", self.relative(file), "{s}: no icon named \"{s}\"", .{ path, name });
        node.icon = found.value;
    };
    const index = self.pages.items.len;
    try self.pages.append(self.arena, page);
    try self.reach.append(self.arena, reach);
    try self.paths.put(path, index);
    if (meta.hidden == true) node.hidden = true;
    node.href = href;
    node.page_index = index;
    if (node.kind != .group) {
        if (node.label.len == 0) node.label = page.sidebar;
        node.kind = .page;
        node.page = path;
    }
}

const Bound = struct { source: []const u8, spec: std.json.Value, op: openapi.Operation };

/// The operation that frontmatter `openapi: "[file] METHOD /path"` names.
fn operationFor(self: *Builder, reference: []const u8, file: []const u8) !?Bound {
    const ref = config.endpointOf(reference) orelse {
        try self.diag(.@"error", "openapi-build", file, "openapi: \"{s}\" is not `METHOD /path`, with a file before it when there are several", .{reference});
        return null;
    };
    const wanted = std.mem.trimStart(u8, ref.file, "/");
    const sources: []const []const u8 = if (remote.isAddress(wanted)) &.{wanted} else try specFiles(self);
    for (sources) |source| {
        // A file may be named by its path or by its name alone.
        if (wanted.len > 0 and !util.eql(wanted, source) and !util.eql(wanted, std.fs.path.stem(source)) and !util.eql(wanted, std.fs.path.basename(source))) continue;
        try ensureSpec(self, source);
        const loaded = self.specs.get(source).? orelse continue;
        if (openapi.find(loaded.ops, ref.method, ref.path)) |op| return .{ .source = source, .spec = loaded.value, .op = op.* };
    }
    try self.diag(.@"error", "openapi-build", file, "no OpenAPI file has {s} {s}", .{ ref.method, ref.path });
    return null;
}

/// Every OpenAPI file of the project, by path.
fn specFiles(self: *Builder) ![]const []const u8 {
    if (self.spec_files) |known| return known;
    var out: std.ArrayList([]const u8) = .empty;
    var dir = try std.Io.Dir.cwd().openDir(self.io, self.root, .{ .iterate = true });
    defer dir.close(self.io);
    var walker = try dir.walk(self.arena);
    defer walker.deinit();
    while (try walker.next(self.io)) |entry| {
        if (entry.kind != .file or skipDir(entry.path) or self.ignore.ignores(entry.path)) continue;
        const json = util.ends(entry.path, ".json");
        if (!json and !util.ends(entry.path, ".yaml") and !util.ends(entry.path, ".yml")) continue;
        const text = util.readAll(self.io, self.arena, try util.join(self.arena, &.{ self.root, entry.path })) catch continue;
        if (!hasKey(text, "openapi", json) and !(hasKey(text, "swagger", json) and std.mem.find(u8, text, "2.0") != null)) continue;
        if (util.eql(entry.path, "docs.json")) continue;
        try out.append(self.arena, try self.arena.dupe(u8, entry.path));
    }
    std.mem.sort([]const u8, out.items, {}, lessThan);
    // Then the downloaded ones that the navigation names.
    const local = out.items.len;
    var known = self.specs.keyIterator();
    while (known.next()) |key| if (remote.isAddress(key.*)) try out.append(self.arena, key.*);
    std.mem.sort([]const u8, out.items[local..], {}, lessThan);
    self.spec_files = out.items;
    return out.items;
}

/// Whether the file seems to have this key at its top level.
fn hasKey(text: []const u8, comptime key: []const u8, json: bool) bool {
    if (json) return std.mem.find(u8, text, "\"" ++ key ++ "\"") != null;
    const at = std.mem.find(u8, text, key ++ ":") orelse return false;
    return at == 0 or text[at - 1] == '\n';
}

/// Puts the reference below the text of the page.
fn bindOperation(self: *Builder, page: *document.Page, bound: Bound, meta: frontmatter.Meta) !void {
    var options = self.api;
    if (meta.get("playground")) |name| options.display = displayOf(name) orelse options.display;
    const op = bound.op;
    // Large files make megabytes of intermediate text per page.
    var scratch = std.heap.ArenaAllocator.init(self.gpa);
    defer scratch.deinit();
    const made = try openapi.render(scratch.allocator(), bound.spec, op, options);
    const v1 = self.cfg.theme_version == 1;
    // Version 1 shows the whole description inside the reference.
    const details = if (v1 or op.details.len == 0) "" else (try markdown.render(self.arena, op.details, .{ .icon_library = self.cfg.icon_library })).html;
    page.html = try std.mem.concat(self.arena, u8, &.{ made.head, details, page.html, made.body });
    if (page.rail.len == 0 and made.rail.len > 0) {
        page.rail = try self.arena.dupe(u8, made.rail);
        page.rail_kind = .examples;
    }
    if (page.description.len == 0) page.description = if (op.description.len > 0) op.description else if (v1) op.title else "";
    page.plain = try std.mem.concat(self.arena, u8, &.{ page.plain, " ", made.plain });
    page.wide = page.wide or v1;
    page.spec = bound.source;

    var text: std.ArrayList(u8) = .empty;
    try text.print(self.arena, "`{s} {s}`\n\n", .{ op.method, op.path });
    if (op.details.len > 0) try text.print(self.arena, "{s}\n\n", .{op.details});
    if (page.markdown.len > 0) try text.print(self.arena, "{s}\n\n", .{util.trim(page.markdown)});
    const schema = self.cfg.get(self.arena, "markdown.schema");
    if (schema != null and schema.? == .bool and !schema.?.bool) {
        try text.appendSlice(self.arena, "All pages: [llms.txt](/llms.txt)");
    } else try text.print(self.arena, "````json {s} {s}\n{s}\n````", .{ op.method, op.path, try openapi.slice(scratch.allocator(), bound.spec, op) });
    page.markdown = text.items;
}

fn addEndpoint(self: *Builder, node: *config.Nav, group: []const u8, at: document.Place, reach: Reach) !void {
    const method = node.endpoint_method orelse return;
    const path = node.endpoint_path orelse return;
    const spec = node.openapi orelse {
        try self.diag(.@"error", "openapi-build", "docs.json", "{s} {s} has no OpenAPI file: set `openapi` on the group, or `api.openapi`", .{ method, path });
        return;
    };
    // A file that did not load is reported once, where it was read.
    const loaded = (self.specs.get(spec.source) orelse return) orelse return;
    const op = openapi.find(loaded.ops, method, path) orelse {
        try self.diag(.@"error", "openapi-build", spec.source, "{s} {s} is not in {s}", .{ method, path, spec.source });
        return;
    };
    const arena = self.arena;
    const meta = markdown.parseFrontmatter(op.meta);
    const href = try endpointHref(self, spec, op.*);
    const title = meta.title orelse op.title;
    const heading = if (group.len > 0) group else openapi.tagLabel(loaded.value, op.tag);
    const content = try markdown.render(arena, op.content, .{
        .snippets = self.snippets,
        .variables = self.cfg.variables,
        .theme_version = self.cfg.theme_version,
        .icon_library = self.cfg.icon_library,
    });
    for (content.warnings) |warning| try self.diag(.warning, "component", spec.source, "{s} {s}: {s}", .{ method, path, warning });
    var page = document.Page{
        .href = href,
        .out_path = try outPath(arena, href),
        .title = title,
        .sidebar = meta.sidebar_title orelse title,
        .description = meta.description orelse "",
        .group = heading,
        .crumb = try crumbOf(arena, at.section, heading),
        .html = try rewriteHrefs(arena, content.html),
        .headings = &.{},
        .plain = content.plain,
        .rail = content.rail,
        .rail_kind = content.rail_kind,
        .markdown = try exporter.toMarkdown(arena, op.content, .{ .snippets = self.snippets, .variables = self.cfg.variables }),
        .meta = meta,
        .keywords = try joinList(arena, meta.list("keywords")),
        .place = at,
    };
    try bindOperation(self, &page, .{ .source = spec.source, .spec = loaded.value, .op = op.* }, meta);
    const index = self.pages.items.len;
    try self.pages.append(arena, page);
    try self.reach.append(arena, reach);
    try self.paths.put(std.mem.trim(u8, href, "/"), index);
    node.href = href;
    node.page_index = index;
    node.label = page.sidebar;
    if (meta.hidden == true) node.hidden = true;
    if (meta.hide_api_marker) node.endpoint_method = null;
    if (node.tag == null) node.tag = meta.tag orelse if (op.deprecated) "deprecated" else null;
}

/// `/<directory>/<tag>/<slug>/`, or what `x-mint.href` says.
fn endpointHref(self: *Builder, spec: config.Spec, op: openapi.Operation) ![]const u8 {
    const arena = self.arena;
    var path: []const u8 = undefined;
    if (op.href) |own| {
        path = try std.ascii.allocLowerString(arena, std.mem.trim(u8, own, "/"));
        const last = if (std.mem.findScalarLast(u8, path, '/')) |i| i + 1 else 0;
        if (std.mem.findScalarLast(u8, path[last..], '.')) |dot| path = path[0 .. last + dot];
    } else {
        const folder = try std.ascii.allocLowerString(arena, std.mem.trim(u8, spec.directory, "/"));
        const tag = try openapi.slugPart(arena, op.tag);
        var parts: std.ArrayList([]const u8) = .empty;
        for ([_][]const u8{ folder, tag, if (spec.by_id) op.id_slug else op.slug }) |part| if (part.len > 0) try parts.append(arena, part);
        path = try std.mem.join(arena, "/", parts.items);
    }
    var href = try std.fmt.allocPrint(arena, "/{s}/", .{path});
    var n: usize = 1;
    while (hrefTaken(self.pages.items, href)) : (n += 1) href = try std.fmt.allocPrint(arena, "/{s}-{d}/", .{ path, n });
    return href;
}

/// `guides/getting-started` is "Getting started".
fn titleFrom(arena: std.mem.Allocator, path: []const u8) ![]const u8 {
    const out = try arena.dupe(u8, std.fs.path.basename(path));
    for (out) |*c| if (c.* == '-' or c.* == '_') {
        c.* = ' ';
    };
    if (out.len > 0) out[0] = std.ascii.toUpper(out[0]);
    return out;
}

fn joinList(arena: std.mem.Allocator, list: frontmatter.List) ![]const u8 {
    var items = list;
    var out: std.ArrayList(u8) = .empty;
    while (items.next()) |item| {
        if (item.len == 0) continue;
        if (out.items.len > 0) try out.appendSlice(arena, ", ");
        try out.appendSlice(arena, item);
    }
    return out.items;
}

/// The `.md` address of a page.
fn markdownFile(arena: std.mem.Allocator, page: document.Page, instructions: []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    try out.print(arena, "# {s}\n\n", .{page.title});
    if (page.description.len > 0) try out.print(arena, "> {s}\n\n", .{page.description});
    try out.appendSlice(arena, instructions);
    try out.appendSlice(arena, page.markdown);
    try out.append(arena, '\n');
    return out.items;
}

/// Files for crawlers and AI tools. A file the author wrote stays as it is.
fn writeDiscovery(self: *Builder, site: *Site) !void {
    const arena = self.arena;
    const pages = self.pages.items;
    const files = &site.files;
    if (!files.contains("llms.txt")) try files.put("llms.txt", try discovery.llms(arena, self.cfg.*, pages));
    if (!files.contains("llms-full.txt")) try files.put("llms-full.txt", try discovery.llmsFull(arena, self.cfg.*, pages));
    if (!files.contains("sitemap.xml")) if (try discovery.sitemap(arena, self.cfg.*, pages)) |xml| try files.put("sitemap.xml", xml);
    if (!files.contains("robots.txt")) try files.put("robots.txt", try discovery.robots(arena, self.cfg.*, files.contains("sitemap.xml")));
    for ([_][]const u8{ "llms.txt", "llms-full.txt" }) |name| {
        const copy = try std.fmt.allocPrint(arena, ".well-known/{s}", .{name});
        if (!files.contains(copy)) try files.put(copy, files.get(name).?);
    }

    const own = util.readAll(self.io, arena, try util.join(arena, &.{ self.root, "skill.md" })) catch null;
    const root: ?discovery.Skill = if (own) |text| try .read(arena, text, self.cfg.name) else null;
    try discovery.putSkills(arena, files, root, try projectSkills(self));
}

/// `.mintlify/skills/<name>/SKILL.md`, sorted by folder.
fn projectSkills(self: *Builder) ![]const discovery.Skill {
    const folder = try util.join(self.arena, &.{ self.root, ".mintlify", "skills" });
    var dir = std.Io.Dir.cwd().openDir(self.io, folder, .{ .iterate = true }) catch return &.{};
    defer dir.close(self.io);
    var names: std.ArrayList([]const u8) = .empty;
    var it = dir.iterate();
    while (try it.next(self.io)) |entry| if (entry.kind != .file) try names.append(self.arena, try self.arena.dupe(u8, entry.name));
    std.mem.sort([]const u8, names.items, {}, lessThan);
    var out: std.ArrayList(discovery.Skill) = .empty;
    for (names.items) |name| {
        const path = try util.join(self.arena, &.{ folder, name, "SKILL.md" });
        const text = util.readAll(self.io, self.arena, path) catch continue;
        try out.append(self.arena, try .read(self.arena, text, name));
    }
    return out.items;
}

fn lessThan(_: void, a: []const u8, b: []const u8) bool {
    return std.mem.lessThan(u8, a, b);
}

/// Pages in the navigation have a Markdown address; links to them follow it.
const MarkdownLinks = struct {
    builder: *Builder,

    pub fn markdownFor(self: MarkdownLinks, path: []const u8) !?[]const u8 {
        if (isAsset(path)) return null;
        const index = self.builder.paths.get(pageKey(path)) orelse return null;
        const page = self.builder.pages.items[index];
        if (!page.in_nav or !page.hasMarkdown()) return null;
        return try document.markdownPath(self.builder.arena, page.href);
    }
};

fn hrefTaken(pages: []const document.Page, href: []const u8) bool {
    for (pages) |page| if (util.eql(page.href, href)) return true;
    return false;
}

/// Page files that the navigation does not list. They keep their address and
/// stay out of the sidebar, search and the sitemap.
fn addUnlisted(self: *Builder) !void {
    var found: std.ArrayList([]const u8) = .empty;
    var dir = std.Io.Dir.cwd().openDir(self.io, self.root, .{ .iterate = true }) catch return;
    defer dir.close(self.io);
    var walker = try dir.walk(self.arena);
    defer walker.deinit();
    while (try walker.next(self.io)) |entry| {
        if (entry.kind != .file or !isPageFile(entry.path)) continue;
        if (skipDir(entry.path) or self.ignore.ignores(entry.path)) continue;
        try found.append(self.arena, try self.arena.dupe(u8, pageKey(entry.path)));
    }
    std.mem.sort([]const u8, found.items, {}, lessThan);
    for (found.items) |path| {
        if (self.paths.contains(path)) continue;
        var node = config.Nav{ .kind = .page, .page = path };
        try addPagePath(self, &node, path, "", .{}, null);
    }
}

/// Whether a Markdown file becomes a page: not a snippet, not a skill, not in
/// a folder whose name starts with a dot.
pub fn isPageFile(path: []const u8) bool {
    if (!util.ends(path, ".mdx") and !util.ends(path, ".md")) return false;
    if (util.starts(path, "snippets/") or util.eql(path, "skill.md")) return false;
    return path[0] != '.' and std.mem.find(u8, path, "/.") == null;
}

/// Applies the visibility table: what hides a page, and from which lists.
fn settle(self: *Builder) void {
    const all = util.eql(self.cfg.indexing, "all");
    for (self.pages.items, self.reach.items) |*page, reach| {
        const own = page.meta.hidden;
        const above = if (reach) |r| r.hidden else false;
        const admitted = above and reach.?.admitted and own != true;
        const hidden = own orelse (reach == null or above);
        page.orphan = reach == null;
        page.in_nav = reach != null and !above and own != true;
        page.listed = !page.meta.noindex and (all or admitted or !hidden);
        page.searched = page.listed and page.meta.searchable;
        page.primary = if (reach) |r| r.primary else true;
        page.boost = page.meta.boost orelse if (reach) |r| r.boost else 1;
        // An unlisted page is only left out of the lists.
        page.noindex = page.meta.noindex or (!all and !admitted and hidden and (own == true or above));
    }
}

fn relatedLinks(self: *Builder, page: document.Page) ![]const document.Related {
    var out: std.ArrayList(document.Related) = .empty;
    var items = page.meta.list("related");
    while (items.next()) |item| {
        if (item.len == 0 or util.eql(item, "false")) continue;
        var title: ?[]const u8 = null;
        var target = item;
        if (std.mem.find(u8, item, ": ")) |at| {
            title = std.mem.trim(u8, item[0..at], " \"'");
            target = std.mem.trim(u8, item[at + 2 ..], " \"'");
        }
        const href = try normalizeHref(self.arena, target);
        if (title == null) for (self.pages.items) |other| if (util.eql(other.href, cutSuffix(href))) {
            title = other.title;
        };
        try out.append(self.arena, .{ .title = title orelse target, .href = href });
    }
    return out.items;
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
                if (!generated(rel) and (self.ignore.ignores(rel) or !util.exists(self.io, full))) {
                    try self.diag(.warning, "broken-link", page.source, "{s} links to missing file {s}", .{ page.href, cut });
                }
                continue;
            }
            const normalized = try hrefFor(self.arena, pageKey(cut));
            if (!hrefs.contains(normalized) and !util.eql(normalized, "/404.html") and !(util.eql(normalized, "/search/") and self.cfg.theme_version != 1)) {
                try self.diag(.warning, "broken-link", page.source, "{s} links to {s}, which is not a page", .{ page.href, href });
            }
        }
    }
}

/// Files the build adds that a page may link to.
fn generated(path: []const u8) bool {
    if (util.starts(path, ".well-known/") or util.ends(path, "/rss.xml")) return true;
    for ([_][]const u8{ "favicon.svg", "assets/site.css", "assets/site.js", "llms.txt", "llms-full.txt", "robots.txt", "sitemap.xml", "search.json" }) |name| {
        if (util.eql(path, name)) return true;
    }
    return false;
}

fn findSource(self: *Builder, page: []const u8) !?[]const u8 {
    const suffixes = [_][]const u8{ ".mdx", ".md", "/index.mdx", "/index.md" };
    for (suffixes) |suffix| {
        const rel = try std.fmt.allocPrint(self.arena, "{s}{s}", .{ page, suffix });
        if (self.ignore.ignores(rel)) continue;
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

pub fn pageKey(href: []const u8) []const u8 {
    var s = href;
    if (s.len > 0 and s[0] == '/') s = s[1..];
    if (s.len > 0 and s[s.len - 1] == '/') s = s[0 .. s.len - 1];
    s = util.stripExt(s);
    if (util.ends(s, "/index")) s = s[0 .. s.len - 6];
    if (s.len == 0) return "index";
    return s;
}

pub fn cutSuffix(href: []const u8) []const u8 {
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

fn copyAssets(self: *Builder, site: *Site) !void {
    var dir = std.Io.Dir.cwd().openDir(self.io, self.root, .{ .iterate = true }) catch return;
    defer dir.close(self.io);
    var walker = try dir.walk(self.arena);
    defer walker.deinit();
    while (try walker.next(self.io)) |entry| {
        if (entry.kind != .file) continue;
        if (skipDir(entry.path) or self.ignore.ignores(entry.path)) continue;
        if (util.ends(entry.path, ".md") or util.ends(entry.path, ".mdx") or util.ends(entry.path, ".zig")) continue;
        const base = std.fs.path.basename(entry.path);
        if (util.eql(base, "docs.json") or util.eql(base, ".mintignore") or util.eql(base, "build.zig") or util.eql(base, "build.zig.zon")) continue;
        const full = try util.join(self.arena, &.{ self.root, entry.path });
        const bytes = util.readAll(self.io, self.arena, full) catch continue;
        const key = try self.arena.dupe(u8, entry.path);
        try site.files.put(key, bytes);
    }
}

/// Every `.css` and `.js` file in the project loads on every page, after ours.
/// Mintlify does not document an order, so paths are sorted to keep builds stable.
fn filesEnding(arena: std.mem.Allocator, site: *Site, extension: []const u8) ![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    var it = site.files.keyIterator();
    while (it.next()) |key| if (util.ends(key.*, extension)) try out.append(arena, key.*);
    std.mem.sort([]const u8, out.items, {}, lessThan);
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

pub fn skipDir(path: []const u8) bool {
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

test "layout regions carry their public hooks" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{ .iterate = true });
    defer tmp.cleanup();
    try tmp.dir.writeFile(io, .{ .sub_path = "docs.json", .data =
        \\{"name":"T","theme":"aspen","version":2,"colors":{"primary":"#D69000"},"background":{"image":"/bg.svg","color":{"light":"#fff","dark":"#102030"}},
        \\ "errors":{"404":{"redirect":false,"title":"Lost","description":"Go **home**."}},
        \\ "navbar":{"links":[{"label":"Status","href":"https://example.com"}]},
        \\ "footer":{"links":[{"header":"Company","items":[{"label":"About","href":"https://example.com"}]}]},
        \\ "navigation":{"global":{"anchors":[{"anchor":"Forum","href":"https://example.com"}]},"languages":[
        \\  {"language":"en","products":[{"product":"Core","versions":[{"version":"v2","tabs":[
        \\     {"tab":"Docs","dropdowns":[{"dropdown":"Use","pages":["index"]},{"dropdown":"Build","pages":["build"]}]},
        \\     {"tab":"More","menu":[{"item":"Kits","description":"Starters","pages":["kits"]}]}]},
        \\    {"version":"v1","pages":["v1/index"]}]},{"product":"Edge","pages":["edge"]}]},
        \\  {"language":"fr","pages":["fr/index"]}]}}
    });
    try tmp.dir.writeFile(io, .{ .sub_path = "bg.svg", .data = "<svg/>" });
    try tmp.dir.createDirPath(io, "v1");
    try tmp.dir.createDirPath(io, "fr");
    for ([_][]const u8{ "index.mdx", "build.mdx", "kits.mdx", "edge.mdx", "v1/index.mdx", "fr/index.mdx" }) |path| {
        try tmp.dir.writeFile(io, .{ .sub_path = path, .data = "---\ntitle: A page\n---\n## Part\n\nText.\n" });
    }
    const cwd = try std.process.currentPathAlloc(io, gpa);
    defer gpa.free(cwd);
    const root = try std.fs.path.join(gpa, &.{ cwd, ".zig-cache", "tmp", &tmp.sub_path });
    defer gpa.free(root);
    var site = try build(io, gpa, root, false);
    defer site.deinit();
    try std.testing.expectEqual(@as(usize, 0), site.diagnostics.len);
    try std.testing.expectEqual(@as(usize, 6), site.page_count);
    const home = site.files.get("index.html") orelse return error.TestExpectedEqual;
    for ([_][]const u8{
        "header",                  "navbar",                "background-image", "context-switcher", "context-switcher-popup",
        "language-menu",           "language-menu-popup",   "more-menu",        "more-menu-popup",  "tabs",
        "tabs-item",               "tabs-item-popup",       "tabs-more",        "tabs-more-popup",  "mobile-nav-trigger",
        "phone-nav-trigger",       "page-bar",              "page-bar-trigger", "page-bar-popup",   "dropdown-switcher",
        "dropdown-switcher-popup", "sidebar-external-mark", "page-footer",      "footer-column",    "footer-link",
        "powered-by",
    }) |hook| {
        const attribute = try std.fmt.allocPrint(gpa, "data-layout-item=\"{s}\"", .{hook});
        defer gpa.free(attribute);
        if (std.mem.find(u8, home, attribute) == null) {
            std.debug.print("missing {s}\n", .{attribute});
            return error.TestExpectedEqual;
        }
    }
    // Triplets, for `rgb(var(--primary))`, with grays that lean towards the primary colour.
    for ([_][]const u8{ "--primary:214 144 0;", "--gray-500:118 116 112;", "--background-dark:16 32 48;", "--bg:rgb(var(--background-light));" }) |part| {
        try std.testing.expect(std.mem.find(u8, home, part) != null);
    }
    // The sidebar holds the active dropdown only, and the version switch keeps the page.
    try std.testing.expect(std.mem.find(u8, home, "data-layout-item=\"sidebar-item\" href=\"/build/\"") == null);
    try std.testing.expect(std.mem.find(u8, home, "href=\"/v1/\"") != null);
    const french = site.files.get("fr/index.html") orelse return error.TestExpectedEqual;
    try std.testing.expect(std.mem.find(u8, french, "<html lang=\"fr\"") != null);
    try std.testing.expect(std.mem.find(u8, french, "data-tabs=\"off\"") != null);

    const lost = site.files.get("404.html") orelse return error.TestExpectedEqual;
    for ([_][]const u8{ "data-layout-item=\"not-found\"", "data-layout-item=\"not-found-suggestions\"", "Lost", "<strong>home</strong>" }) |part| {
        try std.testing.expect(std.mem.find(u8, lost, part) != null);
    }
    try std.testing.expect(std.mem.find(u8, lost, "http-equiv=\"refresh\"") == null);
    const results = site.files.get("search/index.html") orelse return error.TestExpectedEqual;
    try std.testing.expect(std.mem.find(u8, results, "data-layout-item=\"search-page\"") != null);
    try std.testing.expect(std.mem.find(u8, results, "content=\"noindex\"") != null);
    const index = site.files.get("search.json") orelse return error.TestExpectedEqual;
    try std.testing.expect(std.mem.find(u8, index, "\"product\":\"Core\",\"version\":\"v2\",\"tab\":\"More\",\"language\":\"en\"") != null);
}

test "changelog feed and Markdown links" {
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{ .iterate = true });
    defer tmp.cleanup();
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    try tmp.dir.writeFile(io, .{ .sub_path = "docs.json", .data =
        \\{"name":"T","theme":"aspen","version":2,"colors":{"primary":"#0D9373"},"seo":{"metatags":{"canonical":"https://e.test/"}},"navigation":{"pages":["index","log"]}}
    });
    try tmp.dir.writeFile(io, .{ .sub_path = "index.mdx", .data = "---\ntitle: Home\n---\n<Card title=\"Log\" href=\"/log#may-2026\" />\n\n[Out](/other)\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "other.mdx", .data = "Not in the navigation. [Home](/)" });
    try tmp.dir.writeFile(io, .{ .sub_path = "log.mdx", .data = "---\ntitle: Log\nrss: true\n---\n<Update label=\"May 2026\">Text.</Update>\n" });
    const root = try std.fmt.allocPrint(arena, ".zig-cache/tmp/{s}", .{tmp.sub_path});
    var site = try build(io, std.testing.allocator, root, false);
    defer site.deinit();
    try std.testing.expectEqual(@as(usize, 0), site.diagnostics.len);
    const xml = site.files.get("log/rss.xml") orelse return error.TestExpectedEqual;
    try std.testing.expect(std.mem.find(u8, xml, "<link>https://e.test/log/#may-2026</link>") != null);
    const log = site.files.get("log/index.html") orelse return error.TestExpectedEqual;
    try std.testing.expect(std.mem.find(u8, log, "class=\"rss-button\" href=\"/log/rss.xml\"") != null);
    try std.testing.expect(std.mem.find(u8, log, "type=\"application/rss+xml\"") != null);
    try std.testing.expect(!site.files.contains("rss.xml"));
    try std.testing.expectEqualStrings("# Home\n\n> [card] [Log](/log.md#may-2026)\n\n[Out](/other)\n", site.files.get("index.md").?);
    try std.testing.expect(std.mem.find(u8, site.files.get("other.md").?, "[Home](/index.md)") != null);
}

test "a directory with only mint.json is reported, and docs.json wins over it" {
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const root = try std.fmt.allocPrint(arena, ".zig-cache/tmp/{s}", .{tmp.sub_path});
    try util.writeAll(io, try std.fmt.allocPrint(arena, "{s}/mint.json", .{root}), "{}");
    try std.testing.expectError(error.MintJsonOnly, discover(io, arena, root));
    try util.writeAll(io, try std.fmt.allocPrint(arena, "{s}/docs.json", .{root}), "{}");
    _ = try discover(io, arena, root);
}
