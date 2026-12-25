//! Where a page sits in divided navigation (products, versions, languages,
//! tabs, dropdowns), and the menus that move between those divisions.
const std = @import("std");
const util = @import("util.zig");
const icons = @import("icons.zig");
const config = @import("config.zig");
const document = @import("document.zig");

const Html = std.ArrayList(u8);

pub const Level = struct {
    kind: config.Division,
    items: []const config.Nav,
    active: usize,

    pub fn current(self: Level) config.Nav {
        return self.items[self.active];
    }
};

/// The chain of divisions from the navigation root to a page, and the entries
/// the sidebar lists for it.
pub const Trail = struct {
    buf: [8]Level = undefined,
    len: usize = 0,
    rest: []const config.Nav = &.{},

    pub fn levels(self: *const Trail) []const Level {
        return self.buf[0..self.len];
    }

    pub fn find(self: *const Trail, kind: config.Division) ?Level {
        for (self.levels()) |level| if (level.kind == kind) return level;
        return null;
    }
};

pub fn trail(cfg: config.Config, href: []const u8) Trail {
    var out = Trail{ .rest = cfg.nav };
    var kind = cfg.division;
    // Version 1 lists a tab's menu in the sidebar instead of opening it from the tab.
    while (kind != .none and out.rest.len > 0 and out.len < out.buf.len and !(kind == .menu and cfg.theme_version == 1)) {
        const level = Level{ .kind = kind, .items = out.rest, .active = activeIndex(out.rest, href) };
        out.buf[out.len] = level;
        out.len += 1;
        out.rest = level.current().children;
        kind = level.current().division;
    }
    return out;
}

pub fn contains(item: config.Nav, href: []const u8) bool {
    if (item.href) |h| if (util.eql(h, href)) return true;
    for (item.children) |child| if (contains(child, href)) return true;
    return false;
}

fn activeIndex(items: []const config.Nav, href: []const u8) usize {
    var fallback: usize = 0;
    for (items, 0..) |item, index| {
        if (item.is_default) fallback = index;
        if (contains(item, href)) return index;
    }
    return fallback;
}

pub fn firstHref(item: config.Nav) ?[]const u8 {
    if (item.href) |href| if (item.kind == .page or item.kind == .endpoint or item.kind == .anchor or item.kind == .link) return href;
    for (item.children) |child| if (!child.hidden) if (firstHref(child)) |href| return href;
    return item.href;
}

/// Where a switch lands: the same page in the other version or language when it
/// has one, else that division's first page.
fn destination(level: Level, index: usize, href: []const u8) []const u8 {
    const to = level.items[index];
    if (index == level.active) return firstHref(to) orelse "/";
    if (level.kind == .versions or level.kind == .languages) if (translation(level, index, href)) |same| return same;
    return firstHref(to) orelse "/";
}

/// The same page in another language or version, when it has one.
pub fn translation(level: Level, index: usize, href: []const u8) ?[]const u8 {
    const from = level.current();
    if (!contains(from, href)) return null;
    if (index == level.active) return href;
    const to = level.items[index];
    return counterpart(to, sharedFolder(to), without(href, sharedFolder(from)));
}

/// The entry marked `default`, else the first.
pub fn defaultIndex(items: []const config.Nav) usize {
    for (items, 0..) |item, index| if (item.is_default) return index;
    return 0;
}

fn counterpart(node: config.Nav, folder: []const u8, path: []const u8) ?[]const u8 {
    if (node.kind == .page or node.kind == .endpoint) if (node.href) |href| {
        if (util.eql(without(href, folder), path)) return href;
    };
    for (node.children) |child| if (!child.hidden) if (counterpart(child, folder, path)) |href| return href;
    return null;
}

/// `/fr` when every page of the division lives under `/fr/`, else nothing.
fn sharedFolder(node: config.Nav) []const u8 {
    const first = firstPage(node) orelse return "";
    if (first.len < 2 or first[0] != '/') return "";
    const end = std.mem.findScalarPos(u8, first, 1, '/') orelse return "";
    const folder = first[0..end];
    return if (allUnder(node, folder)) folder else "";
}

fn firstPage(node: config.Nav) ?[]const u8 {
    if (node.kind == .page or node.kind == .endpoint) return node.href;
    for (node.children) |child| if (firstPage(child)) |href| return href;
    return null;
}

fn allUnder(node: config.Nav, folder: []const u8) bool {
    if (node.kind == .page or node.kind == .endpoint) if (node.href) |href| {
        if (!util.starts(href, folder) or href.len == folder.len or href[folder.len] != '/') return false;
    };
    for (node.children) |child| if (!allUnder(child, folder)) return false;
    return true;
}

fn without(href: []const u8, folder: []const u8) []const u8 {
    return if (folder.len > 0 and util.starts(href, folder)) href[folder.len..] else href;
}

pub fn hasContext(path: *const Trail) bool {
    for (path.levels()) |level| if ((level.kind == .products or level.kind == .versions) and visible(level) > 1) return true;
    return false;
}

/// Product and version selectors.
pub fn context(html: *Html, arena: std.mem.Allocator, path: *const Trail, href: []const u8) !void {
    for (path.levels()) |level| {
        if (level.kind != .products and level.kind != .versions) continue;
        if (visible(level) < 2) continue;
        const now = level.current();
        try html.print(arena, "<details class=\"menu switch\"><summary class=\"switch-btn\" data-layout-item=\"context-switcher\" data-switch=\"{s}\">", .{@tagName(level.kind)});
        if (now.icon) |icon| try writeIcon(html, arena, icon);
        try util.appendEscaped(html, arena, now.label);
        if (now.tag) |tag| try writeTag(html, arena, tag);
        try writeIcon(html, arena, "chevrons-up-down");
        try html.appendSlice(arena, "</summary><div class=\"menu-popup\" data-layout-item=\"context-switcher-popup\" data-component-item=\"menu-popup\">");
        try links(html, arena, level, href);
        try html.appendSlice(arena, "</div></details>");
    }
}

pub fn language(html: *Html, arena: std.mem.Allocator, path: *const Trail, href: []const u8) !void {
    const level = path.find(.languages) orelse return;
    if (visible(level) < 2) return;
    try html.appendSlice(arena, "<details class=\"menu language\"><summary class=\"icon-btn\" data-layout-item=\"language-menu\" aria-label=\"Language: ");
    try util.appendEscaped(html, arena, try languageLabel(arena, level.current().label));
    try html.appendSlice(arena, "\">");
    try writeIcon(html, arena, "globe");
    try html.appendSlice(arena, "</summary><div class=\"menu-popup\" data-layout-item=\"language-menu-popup\" data-component-item=\"menu-popup\">");
    try links(html, arena, level, href);
    try html.appendSlice(arena, "</div></details>");
}

/// The card above the sidebar for `dropdowns`.
pub fn dropdown(html: *Html, arena: std.mem.Allocator, path: *const Trail, href: []const u8) !void {
    const level = path.find(.dropdowns) orelse return;
    const now = level.current();
    try html.appendSlice(arena, "<div data-layout-item=\"dropdowns\"><details class=\"menu dropdown\"><summary class=\"dropdown-btn\" data-layout-item=\"dropdown-switcher\">");
    if (now.icon) |icon| try writeIcon(html, arena, icon);
    try html.appendSlice(arena, "<span class=\"grow\">");
    try util.appendEscaped(html, arena, now.label);
    try html.appendSlice(arena, "</span>");
    try writeIcon(html, arena, "chevrons-up-down");
    try html.appendSlice(arena, "</summary><div class=\"menu-popup\" data-layout-item=\"dropdown-switcher-popup\" data-component-item=\"menu-popup\">");
    try links(html, arena, level, href);
    try html.appendSlice(arena, "</div></details></div>\n");
}

pub fn tabs(html: *Html, arena: std.mem.Allocator, path: *const Trail, page: document.Page, v1: bool, as_menu: bool) !void {
    const href = page.href;
    const level = path.find(.tabs) orelse return;
    if (as_menu) return tabsMenu(html, arena, level, page);
    try html.appendSlice(arena, "<nav class=\"nav-tabs\" data-layout-item=\"tabs\" aria-label=\"Sections\">");
    for (level.items, 0..) |item, index| {
        if (item.hidden) continue;
        const active = if (index == level.active and page.kind == .normal) (if (v1) " is-active" else " is-active\" data-active=\"\" aria-current=\"true") else "";
        if (item.division == .menu and !v1) {
            try html.print(arena, "<details class=\"menu\"><summary class=\"nav-tabs-item{s}\" data-layout-item=\"tabs-item\">", .{active});
            if (item.icon) |icon| try writeIcon(html, arena, icon);
            try util.appendEscaped(html, arena, item.label);
            try writeIcon(html, arena, "chevron-down");
            try html.appendSlice(arena, "</summary><div class=\"menu-popup\" data-layout-item=\"tabs-item-popup\" data-component-item=\"menu-popup\">");
            const inside = path.find(.menu);
            try links(html, arena, .{
                .kind = .menu,
                .items = item.children,
                // Nothing is current in a menu the reader is not in.
                .active = if (index == level.active and inside != null) inside.?.active else item.children.len,
            }, href);
            try html.appendSlice(arena, "</div></details>");
            continue;
        }
        try html.print(arena, "<a class=\"nav-tabs-item{s}\" data-layout-item=\"tabs-item\" href=\"", .{active});
        try util.appendEscaped(html, arena, firstHref(item) orelse "/");
        try html.appendSlice(arena, "\">");
        if (item.icon) |icon| try writeIcon(html, arena, icon);
        try util.appendEscaped(html, arena, item.label);
        try html.appendSlice(arena, "</a>");
    }
    if (!v1) {
        // The script moves tabs that do not fit in here.
        try html.appendSlice(arena, "<details class=\"menu\" data-fold hidden><summary class=\"nav-tabs-item\" data-layout-item=\"tabs-more\">More");
        try writeIcon(html, arena, "chevron-down");
        try html.appendSlice(arena, "</summary><div class=\"menu-popup\" data-layout-item=\"tabs-more-popup\" data-component-item=\"menu-popup\"></div></details>");
    }
    try html.appendSlice(arena, "</nav>");
}

/// All tabs in one dropdown. Entries of a tab's own menu are listed in its place.
fn tabsMenu(html: *Html, arena: std.mem.Allocator, level: Level, page: document.Page) !void {
    var items: std.ArrayList(config.Nav) = .empty;
    var active: usize = std.math.maxInt(usize);
    for (level.items, 0..) |item, index| {
        if (item.hidden) continue;
        const own = if (item.division == .menu) item.children else level.items[index..][0..1];
        for (own) |entry| {
            if (index == level.active and page.kind == .normal and (item.division != .menu or contains(entry, page.href))) active = items.items.len;
            try items.append(arena, entry);
        }
    }
    const label = if (active < items.items.len) items.items[active].label else "Sections";
    try html.appendSlice(arena, "<nav class=\"nav-tabs\" data-layout-item=\"tabs\" aria-label=\"Sections\"><details class=\"menu\"><summary class=\"nav-tabs-item\" data-layout-item=\"tabs-item\">");
    try util.appendEscaped(html, arena, label);
    try writeIcon(html, arena, "chevron-down");
    try html.appendSlice(arena, "</summary><div class=\"menu-popup\" data-layout-item=\"tabs-item-popup\" data-component-item=\"menu-popup\">");
    try links(html, arena, .{ .kind = .tabs, .items = items.items, .active = active }, page.href);
    try html.appendSlice(arena, "</div></details></nav>");
}

fn links(html: *Html, arena: std.mem.Allocator, level: Level, href: []const u8) !void {
    var any_icon = false;
    for (level.items) |item| if (!item.hidden and item.icon != null) {
        any_icon = true;
    };
    for (level.items, 0..) |item, index| {
        if (item.hidden) continue;
        const target = if (level.active < level.items.len) destination(level, index, href) else firstHref(item) orelse "/";
        try html.print(arena, "<a data-component-item=\"menu-item\"{s} href=\"", .{if (index == level.active) " class=\"is-active\" aria-current=\"true\"" else ""});
        try util.appendEscaped(html, arena, target);
        try html.appendSlice(arena, "\">");
        // Labels line up when only some entries have an icon.
        if (item.icon) |icon| try writeIcon(html, arena, icon) else if (any_icon) try html.appendSlice(arena, "<span class=\"ico\"></span>");
        try html.appendSlice(arena, "<span class=\"grow\">");
        try util.appendEscaped(html, arena, if (level.kind == .languages) try languageLabel(arena, item.label) else item.label);
        if (item.description) |text| {
            try html.appendSlice(arena, "<small>");
            try util.appendEscaped(html, arena, text);
            try html.appendSlice(arena, "</small>");
        }
        try html.appendSlice(arena, "</span>");
        if (item.tag) |tag| try writeTag(html, arena, tag);
        try html.appendSlice(arena, "</a>");
    }
}

fn visible(level: Level) usize {
    var n: usize = 0;
    for (level.items) |item| if (!item.hidden) {
        n += 1;
    };
    return n;
}

fn writeTag(html: *Html, arena: std.mem.Allocator, tag: []const u8) !void {
    try html.appendSlice(arena, "<span class=\"nav-tag\">");
    try util.appendEscaped(html, arena, tag);
    try html.appendSlice(arena, "</span>");
}

fn writeIcon(html: *Html, arena: std.mem.Allocator, name: []const u8) !void {
    try html.appendSlice(arena, "<span class=\"ico\">");
    try icons.write(html, arena, name);
    try html.appendSlice(arena, "</span>");
}

const language_names = std.StaticStringMap([]const u8).initComptime(.{
    .{ "am", "አማርኛ" },
    .{ "ar", "العربية" },
    .{ "bg", "Български" },
    .{ "bho", "भोजपुरी" },
    .{ "bn", "বাংলা" },
    .{ "ca", "Català" },
    .{ "cn", "简体中文" },
    .{ "cs", "Čeština" },
    .{ "da", "Dansk" },
    .{ "de", "Deutsch" },
    .{ "el", "Ελληνικά" },
    .{ "en", "English" },
    .{ "es", "Español" },
    .{ "et", "Eesti" },
    .{ "fi", "Suomi" },
    .{ "fil", "Filipino" },
    .{ "fr", "Français" },
    .{ "ga", "Gaeilge" },
    .{ "gu", "ગુજરાતી" },
    .{ "ha", "Hausa" },
    .{ "he", "עברית" },
    .{ "hi", "हिन्दी" },
    .{ "hr", "Hrvatski" },
    .{ "hu", "Magyar" },
    .{ "id", "Bahasa Indonesia" },
    .{ "is", "Íslenska" },
    .{ "it", "Italiano" },
    .{ "ja", "日本語" },
    .{ "jp", "日本語" },
    .{ "kn", "ಕನ್ನಡ" },
    .{ "ko", "한국어" },
    .{ "lb", "Lëtzebuergesch" },
    .{ "lt", "Lietuvių" },
    .{ "lv", "Latviešu" },
    .{ "ml", "മലയാളം" },
    .{ "mr", "मराठी" },
    .{ "mt", "Malti" },
    .{ "nb", "Norsk bokmål" },
    .{ "nl", "Nederlands" },
    .{ "no", "Norsk" },
    .{ "pl", "Polski" },
    .{ "pt", "Português" },
    .{ "ro", "Română" },
    .{ "ru", "Русский" },
    .{ "sk", "Slovenčina" },
    .{ "sl", "Slovenščina" },
    .{ "sr", "Српски" },
    .{ "sv", "Svenska" },
    .{ "sw", "Kiswahili" },
    .{ "ta", "தமிழ்" },
    .{ "te", "తెలుగు" },
    .{ "th", "ไทย" },
    .{ "tr", "Türkçe" },
    .{ "uk", "Українська" },
    .{ "uz", "Oʻzbekcha" },
    .{ "vi", "Tiếng Việt" },
    .{ "zh", "简体中文" },
    .{ "zh-cn", "简体中文" },
    .{ "zh-hans", "简体中文" },
    .{ "zh-hant", "繁體中文" },
    .{ "zh-tw", "繁體中文" },
});

/// The language's own name, with the region when the code has one.
pub fn languageLabel(arena: std.mem.Allocator, code: []const u8) ![]const u8 {
    const lower = try std.ascii.allocLowerString(arena, code);
    if (language_names.get(lower)) |name| return name;
    const dash = std.mem.findScalar(u8, lower, '-') orelse return code;
    const name = language_names.get(lower[0..dash]) orelse return code;
    return std.fmt.allocPrint(arena, "{s} ({s})", .{ name, try std.ascii.allocUpperString(arena, code[dash + 1 ..]) });
}

fn testPage(href: []const u8) config.Nav {
    return .{ .kind = .page, .label = href, .href = href };
}

test "switching language or version keeps the page when it exists there" {
    var en = [_]config.Nav{ testPage("/"), testPage("/guides/start/"), testPage("/only-english/") };
    var fr = [_]config.Nav{ testPage("/fr/"), testPage("/fr/guides/start/") };
    var es = [_]config.Nav{ testPage("/es/guides/start/"), testPage("/es/") };
    const items = [_]config.Nav{
        .{ .kind = .language, .label = "en", .children = &en },
        .{ .kind = .language, .label = "fr", .children = &fr },
        .{ .kind = .language, .label = "es", .children = &es },
    };
    const from_en = Level{ .kind = .languages, .items = &items, .active = 0 };
    const from_fr = Level{ .kind = .languages, .items = &items, .active = 1 };
    try std.testing.expectEqualStrings("/fr/guides/start/", destination(from_en, 1, "/guides/start/"));
    try std.testing.expectEqualStrings("/es/", destination(from_en, 2, "/"));
    try std.testing.expectEqualStrings("/fr/", destination(from_en, 1, "/only-english/"));
    try std.testing.expectEqualStrings("/guides/start/", destination(from_fr, 0, "/fr/guides/start/"));
    try std.testing.expectEqualStrings("/es/guides/start/", destination(from_fr, 2, "/fr/guides/start/"));
    // Products are different sites, so an equal path means nothing.
    const products = Level{ .kind = .products, .items = &items, .active = 0 };
    try std.testing.expectEqualStrings("/es/guides/start/", destination(products, 2, "/"));
}

test "language labels" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    try std.testing.expectEqualStrings("Français", try languageLabel(arena, "fr"));
    try std.testing.expectEqualStrings("Português (BR)", try languageLabel(arena, "pt-BR"));
    try std.testing.expectEqualStrings("繁體中文", try languageLabel(arena, "zh-Hant"));
}
