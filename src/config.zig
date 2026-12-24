const std = @import("std");
const util = @import("util.zig");
const icons = @import("icons.zig");
const markdown = @import("markdown.zig");
const docs_schema = @import("docs_schema.zig");

pub const Severity = enum { @"error", warning };

pub const Diagnostic = struct {
    severity: Severity,
    message: []const u8,
};

pub const Link = struct {
    label: []const u8,
    href: []const u8,
    icon: ?[]const u8 = null,
};

pub const NavKind = enum {
    page,
    endpoint,
    group,
    tab,
    anchor,
    dropdown,
    version,
    language,
    product,
    link,
};

/// How a list of navigation nodes is offered to the reader. `menu` is the
/// dropdown under a tab.
pub const Division = enum { none, tabs, dropdowns, versions, languages, products, menu };

pub const Nav = struct {
    kind: NavKind,
    label: []const u8 = "",
    icon: ?[]const u8 = null,
    tag: ?[]const u8 = null,
    description: ?[]const u8 = null,
    href: ?[]const u8 = null,
    page: ?[]const u8 = null,
    endpoint_method: ?[]const u8 = null,
    endpoint_path: ?[]const u8 = null,
    openapi: ?[]const u8 = null,
    generate_all: bool = false,
    expanded: bool = false,
    is_default: bool = false,
    hidden: bool = false,
    children: []Nav = &.{},
    /// What `children` are when this node is split further, such as the tabs of a version.
    division: Division = .none,
    /// Filled while the site is built.
    page_index: ?usize = null,
};

pub const Redirect = struct {
    source: []const u8,
    destination: []const u8,
    permanent: bool = true,
};

pub const FooterCol = struct {
    header: []const u8,
    links: []Link,
};

pub const Config = struct {
    name: []const u8,
    description: []const u8,
    theme: []const u8,
    theme_version: i64,
    primary: []const u8,
    primary_light: []const u8,
    primary_dark: ?[]const u8 = null,
    radius: []const u8,
    serif: bool,
    logo_light: ?[]const u8 = null,
    logo_dark: ?[]const u8 = null,
    logo_href: ?[]const u8 = null,
    favicon_light: ?[]const u8 = null,
    favicon_dark: ?[]const u8 = null,
    banner: ?[]const u8 = null,
    banner_dismiss: bool = false,
    banner_type: []const u8 = "info",
    nav: []Nav,
    division: Division,
    navbar: []Link,
    navbar_primary: ?Link = null,
    global_anchors: []Nav = &.{},
    socials: []Link,
    footer: []FooterCol,
    redirects: []Redirect,
    variables: []markdown.Variable,
    openapi: ?[]const u8 = null,
    timestamps: bool = false,
    indexing: []const u8,
    font_body: ?[]const u8 = null,
    font_heading: ?[]const u8 = null,
    /// Site-relative paths of the author's `.css` files, in load order.
    stylesheets: []const []const u8 = &.{},
    diagnostics: []Diagnostic,
    /// The assembled docs.json after `$ref` resolution; read values and
    /// documented defaults through `get`.
    icon_library: icons.Library = .fontawesome,
    raw: ?std.json.Value = null,

    /// The value at a dotted key path such as `appearance.default`: the file's
    /// value, else the documented default, else null.
    pub fn get(self: Config, arena: std.mem.Allocator, path: []const u8) ?std.json.Value {
        return docs_schema.get(arena, self.raw orelse return null, path);
    }
};

pub fn parse(arena: std.mem.Allocator, text: []const u8) !Config {
    var diags: std.ArrayList(Diagnostic) = .empty;
    const root = std.json.parseFromSliceLeaky(std.json.Value, arena, text, .{}) catch {
        try push(&diags, arena, .@"error", "docs.json is not valid JSON", .{});
        return empty(arena, diags.items);
    };
    return parseValue(arena, root, &diags);
}

/// Validates and reads an already assembled docs.json value. `diags` may hold
/// problems found while assembling it (for example `$ref` errors).
pub fn parseValue(arena: std.mem.Allocator, root: std.json.Value, diags_in: *std.ArrayList(Diagnostic)) !Config {
    var diags = diags_in.*;
    if (root != .object) {
        try push(&diags, arena, .@"error", "docs.json must be a JSON object", .{});
        return empty(arena, diags.items);
    }

    try docs_schema.validate(arena, root, &diags);
    const library = icons.Library.parse(if (util.jsonGet(root, "icons")) |v| util.jsonString(v, "library") orelse "" else "") orelse .fontawesome;
    for ([_][]const u8{ "navigation", "navbar", "footer" }) |key| if (util.jsonGet(root, key)) |value| try resolveIcons(arena, value, library, &diags);

    const name = util.jsonString(root, "name") orelse "Docs";
    const theme = util.jsonString(root, "theme") orelse "mint";
    const accent = util.themeAccent(theme);
    const colors = util.jsonGet(root, "colors");
    const primary_color = if (colors) |c| util.jsonString(c, "primary") else null;
    const primary_hex = primary_color orelse accent.primary;
    const light_hex = if (colors) |c| util.jsonString(c, "light") orelse primary_color orelse accent.light else accent.light;
    const dark_hex = if (colors) |c| util.jsonString(c, "dark") else null;

    var theme_version: i64 = 2;
    // `themeVersion` is the deprecated alias; `version` wins when both are set.
    if (util.jsonGet(root, "themeVersion")) |v| theme_version = number(v) orelse 2;
    if (util.jsonGet(root, "version")) |v| theme_version = number(v) orelse theme_version;

    const logo = parsePicture(util.jsonGet(root, "logo"));
    const favicon = parsePicture(util.jsonGet(root, "favicon"));
    const banner_val = util.jsonGet(root, "banner");
    const fonts = parseFonts(root);

    var division: Division = .none;
    var nav: []Nav = &.{};
    var global_anchors: []Nav = &.{};
    if (util.jsonGet(root, "navigation")) |nav_val| {
        const parsed = try parseNavigation(arena, nav_val, parseOpenApi(root));
        division = parsed.division;
        nav = parsed.items;
        global_anchors = try parseGlobalAnchors(arena, nav_val);
        if (nav.len == 0 and division == .none) try push(&diags, arena, .@"error", "navigation does not list any pages", .{});
    }

    return .{
        .name = name,
        .description = util.jsonString(root, "description") orelse "",
        .theme = theme,
        .theme_version = theme_version,
        .primary = primary_hex,
        .primary_light = light_hex,
        .primary_dark = dark_hex,
        .radius = accent.radius,
        .serif = accent.serif,
        .logo_light = logo.light,
        .logo_dark = logo.dark,
        .logo_href = logo.href,
        .favicon_light = favicon.light,
        .favicon_dark = favicon.dark,
        .banner = if (banner_val) |b| switch (b) {
            .string => |s| s,
            else => util.jsonString(b, "content"),
        } else null,
        .banner_dismiss = if (banner_val) |b| util.jsonBool(b, "dismissible") orelse false else false,
        .banner_type = if (banner_val) |b| util.jsonString(b, "type") orelse "info" else "info",
        .nav = nav,
        .division = division,
        .navbar = parseLinks(arena, if (util.jsonGet(root, "navbar")) |n| util.jsonGet(n, "links") else null) catch &.{},
        .navbar_primary = parsePrimary(util.jsonGet(root, "navbar")),
        .global_anchors = global_anchors,
        .socials = try parseSocials(arena, root),
        .footer = try parseFooter(arena, root),
        .redirects = try parseRedirects(arena, root),
        .variables = try parseVariables(arena, root),
        .openapi = parseOpenApi(root),
        .timestamps = if (util.jsonGet(root, "metadata")) |m| util.jsonBool(m, "timestamp") orelse false else false,
        .indexing = if (util.jsonGet(root, "seo")) |s| util.jsonString(s, "indexing") orelse "navigable" else "navigable",
        .font_body = fonts.body,
        .font_heading = fonts.heading,
        .diagnostics = diags.items,
        .raw = root,
        .icon_library = library,
    };
}

fn empty(arena: std.mem.Allocator, diags: []Diagnostic) Config {
    const accent = util.themeAccent("mint");
    _ = arena;
    return .{
        .name = "Docs",
        .description = "",
        .theme = "mint",
        .theme_version = 2,
        .primary = accent.primary,
        .primary_light = accent.light,
        .radius = accent.radius,
        .serif = false,
        .nav = &.{},
        .division = .none,
        .navbar = &.{},
        .global_anchors = &.{},
        .socials = &.{},
        .footer = &.{},
        .redirects = &.{},
        .variables = &.{},
        .indexing = "navigable",
        .diagnostics = diags,
    };
}

const Picture = struct { light: ?[]const u8 = null, dark: ?[]const u8 = null, href: ?[]const u8 = null };

fn parsePicture(value: ?std.json.Value) Picture {
    const v = value orelse return .{};
    switch (v) {
        .string => |s| return .{ .light = s, .dark = s },
        .object => return .{
            .light = util.jsonString(v, "light") orelse util.jsonString(v, "href"),
            .dark = util.jsonString(v, "dark") orelse util.jsonString(v, "light"),
            .href = util.jsonString(v, "href"),
        },
        else => return .{},
    }
}

const Fonts = struct { body: ?[]const u8 = null, heading: ?[]const u8 = null };

fn parseFonts(root: std.json.Value) Fonts {
    const fonts = util.jsonGet(root, "fonts") orelse return .{};
    if (util.jsonString(fonts, "family")) |family| return .{ .body = family, .heading = family };
    return .{
        .body = if (util.jsonGet(fonts, "body")) |b| util.jsonString(b, "family") else null,
        .heading = if (util.jsonGet(fonts, "heading")) |h| util.jsonString(h, "family") else null,
    };
}

fn parseOpenApi(root: std.json.Value) ?[]const u8 {
    const api = util.jsonGet(root, "api") orelse return null;
    const spec = util.jsonGet(api, "openapi") orelse return null;
    return switch (spec) {
        .string => |s| s,
        .array => |a| if (a.items.len > 0 and a.items[0] == .string) a.items[0].string else if (a.items.len > 0) util.jsonString(a.items[0], "source") else null,
        .object => util.jsonString(spec, "source"),
        else => null,
    };
}

const ParsedNav = struct { items: []Nav, division: Division };

fn parseNavigation(arena: std.mem.Allocator, value: std.json.Value, default_spec: ?[]const u8) std.mem.Allocator.Error!ParsedNav {
    if (value != .object) return .{ .items = &.{}, .division = .none };
    const spec = parseOpenApiValue(util.jsonGet(value, "openapi")) orelse if (default_spec) |s| stripRoot(s) else null;
    if (util.jsonGet(value, "products")) |items| return .{ .items = try parseDivisions(arena, items, .product, "product", spec), .division = .products };
    if (util.jsonGet(value, "versions")) |items| return .{ .items = try parseDivisions(arena, items, .version, "version", spec), .division = .versions };
    if (util.jsonGet(value, "languages")) |items| return .{ .items = try parseDivisions(arena, items, .language, "language", spec), .division = .languages };
    if (util.jsonGet(value, "tabs")) |items| return .{ .items = try parseDivisions(arena, items, .tab, "tab", spec), .division = .tabs };
    if (util.jsonGet(value, "dropdowns")) |items| return .{ .items = try parseDivisions(arena, items, .dropdown, "dropdown", spec), .division = .dropdowns };
    return .{ .items = try parseContainer(arena, value, spec), .division = .none };
}

fn parseOpenApiValue(value: ?std.json.Value) ?[]const u8 {
    const spec = value orelse return null;
    return switch (spec) {
        .string => |s| stripRoot(s),
        .object => if (util.jsonString(spec, "source")) |s| stripRoot(s) else null,
        else => null,
    };
}

fn stripRoot(s: []const u8) []const u8 {
    return if (s.len > 0 and s[0] == '/') s[1..] else s;
}

fn parseDivisions(arena: std.mem.Allocator, value: std.json.Value, kind: NavKind, key: []const u8, inherited: ?[]const u8) std.mem.Allocator.Error![]Nav {
    const items = util.jsonArray(value) orelse return &.{};
    var out: std.ArrayList(Nav) = .empty;
    for (items) |item| {
        if (item != .object) continue;
        const spec = parseOpenApiValue(util.jsonGet(item, "openapi")) orelse inherited;
        const href = util.jsonString(item, "href");
        const parts = try parseSection(arena, item, spec, kind);
        try out.append(arena, .{
            .kind = kind,
            .label = util.jsonString(item, key) orelse "Section",
            .icon = iconOf(item),
            .tag = util.jsonString(item, "tag"),
            .href = href,
            .openapi = spec,
            .is_default = util.jsonBool(item, "default") orelse false,
            .hidden = util.jsonBool(item, "hidden") orelse false,
            .description = util.jsonString(item, "description"),
            .children = parts.items,
            .division = parts.division,
        });
    }
    return out.items;
}

/// The content of one tab, version and so on, which may be divided again.
fn parseSection(arena: std.mem.Allocator, item: std.json.Value, spec: ?[]const u8, kind: NavKind) std.mem.Allocator.Error!ParsedNav {
    var parts = try parseNavigation(arena, item, spec);
    const own_pages = util.jsonGet(item, "groups") != null or util.jsonGet(item, "pages") != null or util.jsonGet(item, "anchors") != null;
    if (kind == .tab and parts.division == .none and !own_pages and util.jsonGet(item, "menu") != null) parts.division = .menu;
    return parts;
}

fn parseGlobalAnchors(arena: std.mem.Allocator, navigation: std.json.Value) std.mem.Allocator.Error![]Nav {
    const global = util.jsonGet(navigation, "global") orelse return &.{};
    const anchors = util.jsonGet(global, "anchors") orelse return &.{};
    const items = util.jsonArray(anchors) orelse return &.{};
    var out: std.ArrayList(Nav) = .empty;
    for (items) |item| {
        if (try parseNode(arena, item, null)) |node| try out.append(arena, node);
    }
    return out.items;
}

fn parseContainer(arena: std.mem.Allocator, value: std.json.Value, inherited: ?[]const u8) std.mem.Allocator.Error![]Nav {
    var out: std.ArrayList(Nav) = .empty;
    if (util.jsonGet(value, "anchors")) |anchors| {
        if (util.jsonArray(anchors)) |items| for (items) |item| {
            if (try parseNode(arena, item, inherited)) |node| try out.append(arena, node);
        };
    }
    if (util.jsonGet(value, "groups")) |groups| {
        if (util.jsonArray(groups)) |items| for (items) |item| {
            if (try parseNode(arena, item, inherited)) |node| try out.append(arena, node);
        };
    }
    if (util.jsonGet(value, "pages")) |pages| {
        if (util.jsonArray(pages)) |items| for (items) |item| {
            if (try parseNode(arena, item, inherited)) |node| try out.append(arena, node);
        };
    }
    if (out.items.len == 0) {
        if (util.jsonGet(value, "menu")) |menu| {
            if (util.jsonArray(menu)) |items| for (items) |item| {
                if (try parseNode(arena, item, inherited)) |node| try out.append(arena, node);
            };
        }
    }
    return out.items;
}

fn parseNode(arena: std.mem.Allocator, value: std.json.Value, inherited: ?[]const u8) std.mem.Allocator.Error!?Nav {
    switch (value) {
        .string => |s| {
            if (endpointOf(s)) |ep| return .{
                .kind = .endpoint,
                .label = s,
                .endpoint_method = ep.method,
                .endpoint_path = ep.path,
                .openapi = inherited,
            };
            return .{
                .kind = .page,
                .label = "",
                .page = pagePath(s),
            };
        },
        .object => {
            const spec = parseOpenApiValue(util.jsonGet(value, "openapi")) orelse inherited;
            if (util.jsonString(value, "group")) |label| {
                const has_pages = util.jsonGet(value, "pages") != null;
                return .{
                    .kind = .group,
                    .label = label,
                    .icon = iconOf(value),
                    .tag = util.jsonString(value, "tag"),
                    .page = if (util.jsonString(value, "root")) |r| pagePath(r) else null,
                    .openapi = spec,
                    .generate_all = spec != null and !has_pages,
                    .expanded = util.jsonBool(value, "expanded") orelse false,
                    .children = if (has_pages) try parsePages(arena, util.jsonGet(value, "pages").?, spec) else &.{},
                };
            }
            if (util.jsonString(value, "tab")) |label| return .{
                .kind = .tab,
                .label = label,
                .icon = iconOf(value),
                .href = util.jsonString(value, "href"),
                .openapi = spec,
                .children = try parseContainer(arena, value, spec),
            };
            if (util.jsonString(value, "anchor")) |label| return .{
                .kind = .anchor,
                .label = label,
                .icon = iconOf(value),
                .href = util.jsonString(value, "href") orelse "#",
            };
            if (util.jsonString(value, "dropdown")) |label| return .{
                .kind = .dropdown,
                .label = label,
                .icon = iconOf(value),
                .href = util.jsonString(value, "href"),
                .openapi = spec,
                .children = try parseContainer(arena, value, spec),
            };
            if (util.jsonString(value, "page")) |p| return .{
                .kind = .page,
                .label = util.jsonString(value, "title") orelse "",
                .page = pagePath(p),
                .icon = iconOf(value),
            };
            if (util.jsonString(value, "item")) |label| {
                if (util.jsonString(value, "href")) |href| if (util.jsonGet(value, "groups") == null and util.jsonGet(value, "pages") == null) return .{
                    .kind = .link,
                    .label = label,
                    .href = href,
                    .icon = iconOf(value),
                    .description = util.jsonString(value, "description"),
                };
                return .{
                    .kind = .group,
                    .label = label,
                    .icon = iconOf(value),
                    .description = util.jsonString(value, "description"),
                    .children = try parseContainer(arena, value, spec),
                };
            }
            if (util.jsonString(value, "href")) |href| return .{
                .kind = .link,
                .label = util.jsonString(value, "title") orelse util.jsonString(value, "label") orelse href,
                .href = href,
                .icon = iconOf(value),
            };
            return null;
        },
        else => return null,
    }
}

fn parsePages(arena: std.mem.Allocator, value: std.json.Value, inherited: ?[]const u8) std.mem.Allocator.Error![]Nav {
    const items = util.jsonArray(value) orelse return &.{};
    var out: std.ArrayList(Nav) = .empty;
    for (items) |item| if (try parseNode(arena, item, inherited)) |node| try out.append(arena, node);
    return out.items;
}

const EndpointRef = struct { method: []const u8, path: []const u8 };

fn endpointOf(s: []const u8) ?EndpointRef {
    const methods = [_][]const u8{ "GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "OPTIONS" };
    for (methods) |method| {
        if (s.len > method.len + 1 and util.starts(s, method) and s[method.len] == ' ') {
            const path = util.trim(s[method.len + 1 ..]);
            if (path.len > 0 and path[0] == '/') return .{ .method = method, .path = path };
        }
    }
    return null;
}

fn pagePath(s: []const u8) []const u8 {
    var path = stripRoot(s);
    path = util.stripExt(path);
    if (util.ends(path, "/index")) path = path[0 .. path.len - 6];
    return path;
}

/// Replaces every `icon` with what `icons.write` takes. An object names its own style and library.
fn resolveIcons(arena: std.mem.Allocator, value: std.json.Value, library: icons.Library, diags: *std.ArrayList(Diagnostic)) std.mem.Allocator.Error!void {
    switch (value) {
        .array => |list| for (list.items) |item| try resolveIcons(arena, item, library, diags),
        .object => |object| {
            var it = object.iterator();
            while (it.next()) |entry| {
                const child = entry.value_ptr.*;
                const name = if (util.eql(entry.key_ptr.*, "icon")) util.jsonIcon(child) else null;
                if (name == null or name.?.len == 0) {
                    try resolveIcons(arena, child, library, diags);
                    continue;
                }
                const own = icons.Library.parse(util.jsonString(child, "library") orelse "") orelse library;
                const found = try icons.resolve(arena, own, name.?, util.jsonString(child, "style") orelse "");
                if (!found.known) try push(diags, arena, .warning, "docs.json: no icon named \"{s}\"", .{name.?});
                entry.value_ptr.* = .{ .string = found.value };
            }
        },
        else => {},
    }
}

fn iconOf(value: std.json.Value) ?[]const u8 {
    const v = util.jsonGet(value, "icon") orelse return null;
    return util.jsonIcon(v);
}

fn parseLinks(arena: std.mem.Allocator, value: ?std.json.Value) ![]Link {
    const items = util.jsonArray(value orelse return &.{}) orelse return &.{};
    var out: std.ArrayList(Link) = .empty;
    for (items) |item| {
        if (item != .object) continue;
        const href = util.jsonString(item, "href") orelse continue;
        const kind = util.jsonString(item, "type") orelse "";
        const label = util.jsonString(item, "label") orelse (if (util.eql(kind, "github")) "GitHub" else if (util.eql(kind, "discord")) "Discord" else href);
        try out.append(arena, .{ .label = label, .href = href, .icon = iconOf(item) orelse try icons.social(arena, kind) });
    }
    return out.items;
}

fn parsePrimary(navbar: ?std.json.Value) ?Link {
    const bar = navbar orelse return null;
    const primary = util.jsonGet(bar, "primary") orelse return null;
    if (primary != .object) return null;
    const href = util.jsonString(primary, "href") orelse return null;
    const kind = util.jsonString(primary, "type") orelse "button";
    const label = util.jsonString(primary, "label") orelse (if (util.eql(kind, "github")) "GitHub" else "Open");
    return .{ .label = label, .href = href, .icon = iconOf(primary) };
}

fn parseSocials(arena: std.mem.Allocator, root: std.json.Value) ![]Link {
    const footer = util.jsonGet(root, "footer") orelse return &.{};
    const socials = util.jsonGet(footer, "socials") orelse return &.{};
    if (socials != .object) return &.{};
    var out: std.ArrayList(Link) = .empty;
    var it = socials.object.iterator();
    while (it.next()) |entry| {
        if (entry.value_ptr.* == .string) try out.append(arena, .{
            .label = entry.key_ptr.*,
            .href = entry.value_ptr.string,
        });
    }
    return out.items;
}

fn parseFooter(arena: std.mem.Allocator, root: std.json.Value) ![]FooterCol {
    const footer = util.jsonGet(root, "footer") orelse return &.{};
    const links = util.jsonArray(util.jsonGet(footer, "links") orelse return &.{}) orelse return &.{};
    var out: std.ArrayList(FooterCol) = .empty;
    for (links) |col| {
        if (col != .object) continue;
        try out.append(arena, .{
            .header = util.jsonString(col, "header") orelse "",
            .links = try parseLinks(arena, util.jsonGet(col, "items")),
        });
    }
    return out.items;
}

fn parseRedirects(arena: std.mem.Allocator, root: std.json.Value) ![]Redirect {
    const items = util.jsonArray(util.jsonGet(root, "redirects") orelse return &.{}) orelse return &.{};
    var out: std.ArrayList(Redirect) = .empty;
    for (items) |item| {
        if (item != .object) continue;
        const source = util.jsonString(item, "source") orelse continue;
        const destination = util.jsonString(item, "destination") orelse continue;
        try out.append(arena, .{
            .source = source,
            .destination = destination,
            .permanent = util.jsonBool(item, "permanent") orelse true,
        });
    }
    return out.items;
}

fn parseVariables(arena: std.mem.Allocator, root: std.json.Value) ![]markdown.Variable {
    const vars = util.jsonGet(root, "variables") orelse return &.{};
    if (vars != .object) return &.{};
    var out: std.ArrayList(markdown.Variable) = .empty;
    var it = vars.object.iterator();
    while (it.next()) |entry| {
        if (entry.value_ptr.* == .string) try out.append(arena, .{
            .name = entry.key_ptr.*,
            .value = entry.value_ptr.string,
        });
    }
    return out.items;
}

fn number(v: std.json.Value) ?i64 {
    return switch (v) {
        .integer => |n| n,
        .float => |n| @intFromFloat(n),
        else => null,
    };
}

fn push(diags: *std.ArrayList(Diagnostic), arena: std.mem.Allocator, severity: Severity, comptime fmt: []const u8, args: anytype) !void {
    try diags.append(arena, .{
        .severity = severity,
        .message = try std.fmt.allocPrint(arena, fmt, args),
    });
}

test "icons come from the chosen library" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const cfg = try parse(arena,
        \\{"name":"T","theme":"mint","colors":{"primary":"#0D9373"},"icons":{"library":"lucide"},
        \\ "navbar":{"links":[{"type":"github","href":"https://e.test"}]},
        \\ "navigation":{"groups":[
        \\  {"group":"A","icon":"bell","pages":["a"]},
        \\  {"group":"B","icon":{"name":"bell","library":"fontawesome","style":"regular"},"pages":["b"]},
        \\  {"group":"C","icon":"no-such-icon","pages":["c"]}]}}
    );
    try std.testing.expect(std.mem.find(u8, cfg.nav[0].icon.?, "stroke=") != null);
    try std.testing.expectEqualStrings((try icons.find(arena, .fontawesome, "bell", "regular")).?, cfg.nav[1].icon.?);
    try std.testing.expect(util.starts(cfg.navbar[0].icon.?, "<svg"));
    try std.testing.expectEqual(@as(usize, 1), cfg.diagnostics.len);
}

test "divisions nest: versions hold tabs, and a tab can hold a menu" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const cfg = try parse(arena_state.allocator(),
        \\{"name":"T","theme":"aspen","colors":{"primary":"#0D9373"},"navigation":{"versions":[{"version":"v2","tag":"Latest","tabs":[
        \\  {"tab":"Guides","pages":["index"]},
        \\  {"tab":"More","menu":[{"item":"Kits","description":"Starters","pages":["kits"]},{"item":"Blog","href":"https://example.com"}]}]}]}}
    );
    try std.testing.expectEqual(Division.versions, cfg.division);
    const version = cfg.nav[0];
    try std.testing.expectEqual(Division.tabs, version.division);
    try std.testing.expectEqual(Division.none, version.children[0].division);
    const more = version.children[1];
    try std.testing.expectEqual(Division.menu, more.division);
    try std.testing.expectEqualStrings("Starters", more.children[0].description.?);
    try std.testing.expectEqualStrings("kits", more.children[0].children[0].page.?);
    try std.testing.expectEqual(NavKind.link, more.children[1].kind);
}

test "parse groups and tabs" {
    const gpa = std.testing.allocator;
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const cfg = try parse(arena_state.allocator(),
        \\{
        \\  "name": "Acme",
        \\  "theme": "mint",
        \\  "colors": { "primary": "#0D9373" },
        \\  "navigation": { "groups": [ { "group": "Start", "pages": ["index", "GET /widgets"] } ] }
        \\}
    );
    try std.testing.expectEqualStrings("Acme", cfg.name);
    try std.testing.expectEqual(@as(usize, 1), cfg.nav.len);
    try std.testing.expectEqual(NavKind.group, cfg.nav[0].kind);
    try std.testing.expectEqual(@as(usize, 2), cfg.nav[0].children.len);
    try std.testing.expectEqual(NavKind.endpoint, cfg.nav[0].children[1].kind);
}
