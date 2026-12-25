//! Meta tags, canonical and language links, and structured data of a page.
const std = @import("std");
const util = @import("util.zig");
const config = @import("config.zig");
const document = @import("document.zig");
const discovery = @import("discovery.zig");
const switchers = @import("switchers.zig");

const Allocator = std.mem.Allocator;
const Html = std.ArrayList(u8);

const Tags = struct {
    arena: Allocator,
    names: std.ArrayList([]const u8) = .empty,
    values: std.ArrayList([]const u8) = .empty,

    fn at(self: *const Tags, name: []const u8) ?usize {
        for (self.names.items, 0..) |known, i| if (util.eql(known, name)) return i;
        return null;
    }

    fn get(self: *const Tags, name: []const u8) ?[]const u8 {
        return self.values.items[self.at(name) orelse return null];
    }

    fn set(self: *Tags, name: []const u8, value: []const u8) !void {
        if (value.len == 0) return;
        if (self.at(name)) |i| {
            self.values.items[i] = value;
            return;
        }
        try self.names.append(self.arena, name);
        try self.values.append(self.arena, value);
    }

    fn setAll(self: *Tags, object: ?std.json.Value) !void {
        const value = object orelse return;
        if (value != .object) return;
        for (value.object.keys(), value.object.values()) |name, item| {
            // These are written elsewhere: one gives the site address, the
            // others are fixed for every page.
            if (util.eql(name, "canonical") or util.eql(name, "charset") or util.eql(name, "viewport")) continue;
            if (item == .string) try self.set(name, item.string);
        }
    }
};

pub fn head(html: *Html, arena: Allocator, cfg: config.Config, page: document.Page, path: *const switchers.Trail) !void {
    const base = cfg.address(arena);
    const real = page.source.len > 0 or page.spec.len > 0;
    var tags = Tags{ .arena = arena };
    try tags.set("generator", "OpenMint");
    try tags.set("application-name", cfg.name);
    try tags.set("apple-mobile-web-app-title", cfg.name);
    try tags.set("og:type", "website");
    try tags.set("og:site_name", cfg.name);
    try tags.set("og:title", page.title);
    try tags.set("og:description", page.description);
    const canonical = if (page.meta.get("canonical")) |own| own else if (real and base.len > 0) try std.mem.concat(arena, u8, &.{ base, page.href }) else "";
    try tags.set("og:url", canonical);

    try tags.setAll(cfg.get(arena, "seo.metatags"));
    for (try scoped(arena, cfg, page.href)) |value| try tags.setAll(value);

    try tags.set("description", page.description);
    try tags.set("keywords", page.keywords);
    for ([_][]const u8{
        "og:title",        "og:description",      "og:image",             "og:url",       "og:type",             "og:image:width",
        "og:image:height", "twitter:title",       "twitter:card",         "twitter:site", "twitter:description", "twitter:image",
        "robots",          "twitter:image:width", "twitter:image:height",
    }) |name| if (page.meta.get(name)) |value| try tags.set(name, value);
    // A page may override a tag that docs.json declares, not add its own.
    for (tags.names.items) |name| {
        if (util.eql(name, "generator") or util.eql(name, "description") or util.eql(name, "keywords")) continue;
        if (page.meta.get(name)) |value| try tags.set(name, value);
    }
    for ([_][]const u8{ "og:image", "twitter:image" }) |name| if (tags.get(name)) |value| {
        if (util.starts(value, "/")) try tags.set(name, try std.mem.concat(arena, u8, &.{ base, value }));
    };
    const inherited = [_][2][]const u8{ .{ "twitter:title", "og:title" }, .{ "twitter:description", "og:description" }, .{ "twitter:image", "og:image" } };
    for (inherited) |pair| if (tags.get(pair[0]) == null) if (tags.get(pair[1])) |value| try tags.set(pair[0], value);
    if (tags.get("twitter:card") == null) try tags.set("twitter:card", if (tags.get("twitter:image") != null) "summary_large_image" else "summary");
    if (page.noindex) try tags.set("robots", "noindex");

    for (tags.names.items, tags.values.items) |name, value| {
        const property = std.mem.findScalar(u8, name, ':') != null and !util.starts(name, "twitter:");
        try html.print(arena, "<meta {s}=\"", .{if (property) "property" else "name"});
        try util.appendEscaped(html, arena, name);
        try html.appendSlice(arena, "\" content=\"");
        try util.appendEscaped(html, arena, value);
        try html.appendSlice(arena, "\">\n");
    }
    if (canonical.len > 0) try link(html, arena, "canonical", "", canonical);
    if (page.hasMarkdown()) try link(html, arena, "alternate", " type=\"text/markdown\"", try document.markdownPath(arena, page.href));
    if (page.noindex or !real or base.len == 0) return;
    try languages(html, arena, base, page, path);
    try structured(html, arena, cfg, page, base, canonical);
}

fn link(html: *Html, arena: Allocator, rel: []const u8, extra: []const u8, href: []const u8) !void {
    try html.print(arena, "<link rel=\"{s}\"{s} href=\"", .{ rel, extra });
    try util.appendEscaped(html, arena, href);
    try html.appendSlice(arena, "\">\n");
}

/// `seo.paths` entries that cover the page, shortest path first.
fn scoped(arena: Allocator, cfg: config.Config, href: []const u8) ![]const std.json.Value {
    const entries = util.jsonArray(cfg.get(arena, "seo.paths") orelse return &.{}) orelse return &.{};
    const Match = struct { len: usize, tags: std.json.Value };
    var found: std.ArrayList(Match) = .empty;
    const here = std.mem.trim(u8, href, "/");
    for (entries) |entry| {
        const folder = std.mem.trim(u8, util.jsonString(entry, "path") orelse continue, "/");
        const inside = util.starts(here, folder) and (here.len == folder.len or here[folder.len] == '/');
        if (!inside or folder.len == 0) continue;
        try found.append(arena, .{ .len = folder.len, .tags = util.jsonGet(entry, "metatags") orelse continue });
    }
    std.mem.sort(Match, found.items, {}, struct {
        fn before(_: void, a: Match, b: Match) bool {
            return a.len < b.len;
        }
    }.before);
    const out = try arena.alloc(std.json.Value, found.items.len);
    for (found.items, out) |match, *slot| slot.* = match.tags;
    return out;
}

fn languages(html: *Html, arena: Allocator, base: []const u8, page: document.Page, path: *const switchers.Trail) !void {
    const level = path.find(.languages) orelse return;
    const fallback = switchers.defaultIndex(level.items);
    for (level.items, 0..) |item, index| {
        if (item.hidden) continue;
        const href = switchers.translation(level, index, page.href) orelse continue;
        const address = try std.mem.concat(arena, u8, &.{ base, href });
        try link(html, arena, "alternate", try std.fmt.allocPrint(arena, " hreflang=\"{s}\"", .{try util.escape(arena, item.label)}), address);
        if (index == fallback) try link(html, arena, "alternate", " hreflang=\"x-default\"", address);
    }
}

fn structured(html: *Html, arena: Allocator, cfg: config.Config, page: document.Page, base: []const u8, canonical: []const u8) !void {
    const Ref = struct { @"@id": []const u8 };
    const Crumb = struct { @"@type": []const u8 = "ListItem", position: usize, name: []const u8, item: ?[]const u8 = null };
    const own = cfg.get(arena, "seo.organization") orelse std.json.Value{ .null = {} };
    const organization = Ref{ .@"@id" = util.jsonString(own, "id") orelse try std.fmt.allocPrint(arena, "{s}/#organization", .{base}) };
    const website = Ref{ .@"@id" = try std.fmt.allocPrint(arena, "{s}/#website", .{base}) };
    const webpage = Ref{ .@"@id" = try std.fmt.allocPrint(arena, "{s}#webpage", .{canonical}) };
    const trail = Ref{ .@"@id" = try std.fmt.allocPrint(arena, "{s}#breadcrumb", .{canonical}) };
    const description: ?[]const u8 = if (page.description.len > 0) page.description else null;
    const modified = discovery.isoDate(page.updated);
    const logo: ?[]const u8 = util.jsonString(own, "logo") orelse cfg.logo_light;

    var crumbs: std.ArrayList(Crumb) = .empty;
    var parts = std.mem.splitSequence(u8, page.crumb, " › ");
    while (parts.next()) |part| if (part.len > 0) try crumbs.append(arena, .{ .position = crumbs.items.len + 1, .name = part });
    try crumbs.append(arena, .{ .position = crumbs.items.len + 1, .name = page.title, .item = canonical });

    const graph = .{
        .@"@context" = "https://schema.org",
        .@"@graph" = .{
            .{
                .@"@type" = "Organization",
                .@"@id" = organization.@"@id",
                .name = util.jsonString(own, "name") orelse cfg.name,
                .legalName = util.jsonString(own, "legalName"),
                .url = util.jsonString(own, "url") orelse base,
                .logo = if (logo) |src| @as(?[]const u8, if (util.starts(src, "/")) try std.mem.concat(arena, u8, &.{ base, src }) else src) else null,
                .sameAs = util.jsonGet(own, "sameAs"),
            },
            .{
                .@"@type" = "WebSite",
                .@"@id" = website.@"@id",
                .url = base,
                .name = cfg.name,
                .description = if (cfg.description.len > 0) @as(?[]const u8, cfg.description) else null,
                .publisher = organization,
            },
            .{
                .@"@type" = "WebPage",
                .@"@id" = webpage.@"@id",
                .url = canonical,
                .name = page.title,
                .description = description,
                .dateModified = modified,
                .isPartOf = website,
                .breadcrumb = trail,
            },
            .{ .@"@type" = "BreadcrumbList", .@"@id" = trail.@"@id", .itemListElement = crumbs.items },
            .{
                .@"@type" = if (page.spec.len > 0) "APIReference" else "TechArticle",
                .@"@id" = try std.fmt.allocPrint(arena, "{s}#article", .{canonical}),
                .headline = page.title,
                .description = description,
                .keywords = if (page.keywords.len > 0) @as(?[]const u8, page.keywords) else null,
                .dateModified = modified,
                .mainEntityOfPage = webpage,
                .publisher = organization,
            },
        },
    };
    const text = try std.json.Stringify.valueAlloc(arena, graph, .{ .emit_null_optional_fields = false });
    try html.appendSlice(arena, "<script type=\"application/ld+json\">");
    // `</script>` inside a title must not end the element.
    try html.appendSlice(arena, try std.mem.replaceOwned(u8, arena, text, "<", "\\u003c"));
    try html.appendSlice(arena, "</script>\n");
}
