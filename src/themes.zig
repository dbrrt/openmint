//! What the nine themes change in the version 2 page: where the parts of the
//! navbar go, and the fonts. Sizes and colours are in `site/themes/*.css`.
const std = @import("std");

pub const Theme = struct {
    /// `row` is a second header row, `inline_row` shares the navbar, `center`
    /// sits in its middle, `menu` is one dropdown that names the current tab.
    tabs: enum { row, inline_row, center, menu } = .row,
    search: enum { center, start, end, sidebar, icon } = .center,
    /// `menu` puts them behind a "more" button, together with the theme button.
    links: enum { navbar, menu, tabs_row, sidebar } = .navbar,
    cta: enum { navbar, sidebar } = .navbar,
    toggle: enum { navbar, menu, sidebar_top, sidebar_bottom } = .navbar,
    /// The logo also stays in the navbar, for windows without a sidebar.
    brand: enum { navbar, sidebar } = .navbar,
    /// Product and version selectors.
    context: enum { navbar, sidebar } = .navbar,
    /// Shows the site and page as a shell prompt next to the logo.
    prompt: bool = false,
    /// Families in the form the Google Fonts address takes.
    fonts: []const []const u8 = &.{"Inter:wght@400;500;600;700"},
    css: []const u8,

    /// Whether the sidebar holds anything besides the page list.
    pub fn sidebarChrome(self: Theme) bool {
        return self.brand == .sidebar or self.search == .sidebar or self.links == .sidebar or self.cta == .sidebar or self.toggle == .sidebar_top or self.toggle == .sidebar_bottom or self.context == .sidebar;
    }

    /// Pages without a sidebar keep everything in the navbar.
    pub fn withoutSidebar(self: Theme) Theme {
        var out = self;
        if (self.search == .sidebar) out.search = .center;
        if (self.links == .sidebar) out.links = .navbar;
        out.cta = .navbar;
        if (self.toggle != .menu) out.toggle = .navbar;
        out.brand = .navbar;
        out.context = .navbar;
        return out;
    }
};

const all = std.StaticStringMap(Theme).initComptime(.{
    .{ "mint", Theme{ .css = @embedFile("site/themes/mint.css") } },
    .{ "maple", Theme{ .tabs = .inline_row, .search = .start, .toggle = .sidebar_top, .brand = .sidebar, .context = .sidebar, .css = @embedFile("site/themes/maple.css") } },
    .{ "palm", Theme{ .links = .tabs_row, .toggle = .sidebar_bottom, .css = @embedFile("site/themes/palm.css") } },
    .{ "willow", Theme{ .tabs = .menu, .search = .icon, .links = .sidebar, .cta = .sidebar, .fonts = &.{ "Geist:wght@400;500;600;700", "Geist+Mono:wght@400;500", "Playfair+Display:wght@400;500" }, .css = @embedFile("site/themes/willow.css") } },
    .{ "linden", Theme{ .search = .end, .links = .tabs_row, .context = .sidebar, .prompt = true, .fonts = &.{}, .css = @embedFile("site/themes/linden.css") } },
    .{ "almond", Theme{ .tabs = .inline_row, .search = .sidebar, .links = .sidebar, .cta = .sidebar, .brand = .sidebar, .context = .sidebar, .fonts = &.{"Google+Sans:wght@400;500;600;700"}, .css = @embedFile("site/themes/almond.css") } },
    .{ "aspen", Theme{ .css = @embedFile("site/themes/aspen.css") } },
    .{ "sequoia", Theme{ .links = .tabs_row, .fonts = &.{ "Inter:wght@400;500;600;700", "Geist+Mono:wght@400;500" }, .css = @embedFile("site/themes/sequoia.css") } },
    .{ "luma", Theme{ .tabs = .center, .search = .end, .links = .menu, .toggle = .menu, .css = @embedFile("site/themes/luma.css") } },
});

pub fn names() []const []const u8 {
    return all.keys();
}

/// An unknown name is reported by validation and drawn as `mint`.
pub fn get(name: []const u8) Theme {
    return all.get(name) orelse all.get("mint").?;
}

test "each theme puts the navbar parts in their own place" {
    const config = @import("config.zig");
    const document = @import("document.zig");
    var arena_state: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const Case = struct { name: []const u8, toggle: []const u8, search: []const u8, links: []const u8, tabs: []const u8 };
    // The nearest wrapper that opens before each part.
    for ([_]Case{
        .{ .name = "mint", .toggle = "navbar-end", .search = "navbar-start", .links = "navbar-end", .tabs = "navbar-end" },
        .{ .name = "maple", .toggle = "side-top", .search = "navbar-start", .links = "navbar-end", .tabs = "navbar-start" },
        .{ .name = "palm", .toggle = "side-foot", .search = "navbar-start", .links = "tabs-row", .tabs = "tabs-row" },
        .{ .name = "willow", .toggle = "navbar-end", .search = "navbar-end", .links = "side-foot", .tabs = "navbar-start" },
        .{ .name = "linden", .toggle = "navbar-end", .search = "navbar-end", .links = "tabs-row", .tabs = "tabs-row" },
        .{ .name = "almond", .toggle = "navbar-end", .search = "side-top", .links = "side-foot", .tabs = "navbar-start" },
        .{ .name = "aspen", .toggle = "navbar-end", .search = "navbar-start", .links = "navbar-end", .tabs = "navbar-end" },
        .{ .name = "sequoia", .toggle = "navbar-end", .search = "navbar-start", .links = "tabs-row", .tabs = "tabs-row" },
        .{ .name = "luma", .toggle = "navbar-end", .search = "navbar-end", .links = "navbar-end", .tabs = "navbar-start" },
    }) |case| {
        const source = try std.fmt.allocPrint(arena,
            \\{{"name":"T","theme":"{s}","version":2,"navbar":{{"links":[{{"label":"Help","href":"/help"}}],"primary":{{"type":"button","label":"Go","href":"/go"}}}},
            \\ "navigation":{{"tabs":[{{"tab":"A","pages":["index"]}},{{"tab":"B","pages":["b"]}}]}}}}
        , .{case.name});
        const cfg = try config.parse(arena, source);
        const page: document.Page = .{ .href = "/", .out_path = "index.html", .title = "A", .sidebar = "A", .description = "", .group = "", .html = "", .headings = &.{}, .plain = "" };
        const html = try document.render(arena, cfg, page, &.{page}, false);
        inline for (.{ .{ "theme-toggle", case.toggle }, .{ "search-entry", case.search }, .{ "navbar-links", case.links }, .{ "tabs", case.tabs } }) |part| {
            const hook = "data-layout-item=\"" ++ part[0] ++ "\"";
            try std.testing.expectEqual(@as(usize, 1), std.mem.count(u8, html, hook));
            const at = std.mem.find(u8, html, hook).?;
            var nearest: []const u8 = "";
            var best: usize = 0;
            for ([_][]const u8{ "navbar-start", "navbar-end", "tabs-row", "side-top", "side-foot" }) |wrapper| {
                const found = std.mem.findLast(u8, html[0..at], try std.fmt.allocPrint(arena, "<div class=\"{s}\"", .{wrapper})) orelse continue;
                if (found >= best) {
                    best = found;
                    nearest = wrapper;
                }
            }
            try std.testing.expectEqualStrings(part[1], nearest);
        }
        // Lone pages have no sidebar, so nothing may be left in it.
        var lone = page;
        lone.kind = .solo;
        const missing = try document.render(arena, cfg, lone, &.{page}, false);
        for ([_][]const u8{ "theme-toggle", "search-entry", "navbar-links", "navbar-primary", "logo" }) |hook| {
            try std.testing.expectEqual(@as(usize, 1), std.mem.count(u8, missing, try std.fmt.allocPrint(arena, "data-layout-item=\"{s}\"", .{hook})));
        }
    }
}
