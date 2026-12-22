const std = @import("std");
const util = @import("util.zig");
const icons = @import("icons.zig");
const markdown = @import("markdown.zig");
const config = @import("config.zig");
const style = @import("style.zig");

pub const Page = struct {
    href: []const u8,
    out_path: []const u8,
    title: []const u8,
    sidebar: []const u8,
    description: []const u8,
    group: []const u8,
    crumb: []const u8 = "",
    html: []const u8,
    headings: []markdown.Heading,
    plain: []const u8,
    in_nav: bool = true,
    wide: bool = false,
    noindex: bool = false,
    updated: ?[]const u8 = null,
    prev: ?usize = null,
    next: ?usize = null,
};

pub fn render(arena: std.mem.Allocator, cfg: config.Config, current: Page, pages: []const Page, dev: bool) ![]u8 {
    var html: std.ArrayList(u8) = .empty;
    const toc = !current.wide and current.headings.len > 0;
    const has_tabs = cfg.division == .tabs;
    // Almond v1 keeps its tabs on the navbar row instead of a second row.
    const inline_tabs = util.eql(cfg.theme, "almond") and cfg.theme_version == 1;
    try html.appendSlice(arena, "<!DOCTYPE html>\n<html lang=\"en\"");
    if (cfg.serif) try html.appendSlice(arena, " class=\"theme-serif\"");
    try html.print(arena, " data-docs-theme=\"{s}\" data-theme-name=\"{s}\" data-theme-version=\"{d}\"", .{ cfg.theme, cfg.theme, cfg.theme_version });
    try html.print(arena, " data-tabs=\"{s}\" data-has-toc=\"{s}\" data-has-header=\"true\" data-has-page-bar=\"true\" data-theme-preference=\"system\"", .{ if (has_tabs) "on" else "off", if (toc) "true" else "false" });
    try html.appendSlice(arena, " data-current-path=\"");
    try util.appendEscaped(&html, arena, current.href);
    try html.appendSlice(arena, "\" data-banner-state=\"");
    try html.appendSlice(arena, if (cfg.banner != null) "visible" else "hidden");
    try html.appendSlice(arena, "\" style=\"--header-height:");
    try html.appendSlice(arena, if (has_tabs and !inline_tabs) "104px;" else "56px;");
    try html.print(arena, "--primary:{s};--primary-light:{s};--primary-dark:{s};--radius:{s};", .{ cfg.primary, cfg.primary_light, cfg.primary_dark orelse cfg.primary, cfg.radius });
    if (cfg.font_body) |font| {
        try html.appendSlice(arena, "--font:'");
        try util.appendEscaped(&html, arena, font);
        try html.appendSlice(arena, "',ui-sans-serif,system-ui,sans-serif;");
    }
    if (cfg.font_heading) |font| {
        try html.appendSlice(arena, "--font-heading:'");
        try util.appendEscaped(&html, arena, font);
        try html.appendSlice(arena, "',ui-sans-serif,system-ui,sans-serif;");
    }
    try html.appendSlice(arena, "\">\n<head>\n<meta charset=\"utf-8\">\n<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n");
    try html.appendSlice(arena, "<script>try{var t=localStorage.getItem('openmint-theme');if(!t)t=matchMedia('(prefers-color-scheme: dark)').matches?'dark':'light';var r=document.documentElement;r.setAttribute('data-theme',t);r.classList.toggle('dark',t==='dark');r.classList.toggle('light',t!=='dark');}catch(e){}</script>\n");
    try html.appendSlice(arena, "<title>");
    try util.appendEscaped(&html, arena, current.title);
    if (!util.eql(current.title, cfg.name)) {
        try html.appendSlice(arena, " - ");
        try util.appendEscaped(&html, arena, cfg.name);
    }
    try html.appendSlice(arena, "</title>\n");
    if (current.description.len > 0) {
        try html.appendSlice(arena, "<meta name=\"description\" content=\"");
        try util.appendEscaped(&html, arena, current.description);
        try html.appendSlice(arena, "\">\n");
    }
    if (current.noindex) try html.appendSlice(arena, "<meta name=\"robots\" content=\"noindex\">\n");
    try faviconLinks(&html, arena, cfg);
    try fontLinks(&html, arena, cfg);
    try html.appendSlice(arena, "<link rel=\"stylesheet\" href=\"/assets/site.css\">\n");
    for (cfg.stylesheets) |path| {
        try html.appendSlice(arena, "<link rel=\"stylesheet\" href=\"/");
        try util.appendEscaped(&html, arena, path);
        try html.appendSlice(arena, "\">\n");
    }
    try html.appendSlice(arena, "</head>\n<body>\n");
    try html.appendSlice(arena, "<a class=\"skip\" data-layout-item=\"skip-link\" href=\"#content\">Skip to content</a>\n");
    if (cfg.banner) |banner| {
        const rendered = try markdown.render(arena, banner, .{});
        try html.print(arena, "<div class=\"banner {s}\" id=\"banner\" data-layout-item=\"banner\" data-banner=\"", .{safeToken(cfg.banner_type)});
        try util.appendEscaped(&html, arena, banner);
        try html.appendSlice(arena, "\">");
        try html.appendSlice(arena, rendered.html);
        if (cfg.banner_dismiss) try html.appendSlice(arena, "<button type=\"button\" data-dismiss aria-label=\"Dismiss\">×</button>");
        try html.appendSlice(arena, "</div>\n");
    }
    try topbar(&html, arena, cfg, current);
    try html.appendSlice(arena, "<div class=\"frame-app\" data-layout-item=\"layout\">\n");
    try sidebar(&html, arena, cfg, current);
    try html.appendSlice(arena, "<div class=\"main\" id=\"content-container\">\n");
    try html.appendSlice(arena, if (current.wide) "<div class=\"page wide\">\n" else "<div class=\"page\">\n");
    try html.appendSlice(arena, "<div class=\"content\" id=\"content-area\" data-layout-item=\"content\">\n");
    try html.appendSlice(arena, "<article class=\"prose\" id=\"content\" data-layout-item=\"article\" data-page-href=\"");
    try util.appendEscaped(&html, arena, current.href);
    try html.appendSlice(arena, "\" data-page-title=\"");
    try util.appendEscaped(&html, arena, current.title);
    try html.appendSlice(arena, "\">\n");
    if (!current.wide) {
        try html.appendSlice(arena, "<header class=\"page-head\" id=\"header\" data-layout-item=\"page-header\">");
        if (current.group.len > 0) {
            try html.appendSlice(arena, "<p class=\"eyebrow\" data-layout-item=\"eyebrow\">");
            try util.appendEscaped(&html, arena, current.group);
            try html.appendSlice(arena, "</p>");
        }
        try html.appendSlice(arena, "<div class=\"page-head-row\"><h1 id=\"page-title\" data-layout-item=\"page-title\">");
        try util.appendEscaped(&html, arena, current.title);
        try html.appendSlice(arena, "</h1><div class=\"page-actions\" data-layout-item=\"page-actions\"><button type=\"button\" class=\"copy-page\" data-copy-page>");
        try writeIcon(&html, arena, "copy");
        try html.appendSlice(arena, "<span data-copy-label>Copy page</span></button></div></div>");
        if (current.description.len > 0) {
            try html.appendSlice(arena, "<p class=\"lede\" data-layout-item=\"page-description\">");
            try util.appendEscaped(&html, arena, current.description);
            try html.appendSlice(arena, "</p>");
        }
        if (current.updated) |date| if (date.len > 0) {
            try html.appendSlice(arena, "<p class=\"updated\">Updated ");
            try util.appendEscaped(&html, arena, date);
            try html.appendSlice(arena, "</p>");
        };
        try html.appendSlice(arena, "</header>\n");
    }
    try html.appendSlice(arena, "<div class=\"mdx-content\">");
    try html.appendSlice(arena, current.html);
    try html.appendSlice(arena, "</div>\n");
    try pager(&html, arena, current, pages);
    try footerCols(&html, arena, cfg);
    try html.appendSlice(arena, "</article>\n</div>\n");
    if (toc) try tocNav(&html, arena, current);
    try html.appendSlice(arena, "</div></div></div>\n");
    try html.appendSlice(arena,
        \\<div class="search-backdrop" data-search data-layout-item="search">
        \\  <div class="search-modal" role="dialog" aria-label="Search" data-component-item="command-popup">
        \\    <div class="search-head">
        \\      <span class="search-ico" aria-hidden="true"><svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="11" cy="11" r="8"/><path d="m21 21-4.3-4.3"/></svg></span>
        \\      <input type="search" placeholder="
    );
    try util.appendEscaped(&html, arena, searchPrompt(arena, cfg));
    try html.appendSlice(arena,
        \\" aria-label="Search" data-layout-item="search-input" data-component-item="command-input">
        \\      <span class="search-spin" hidden aria-hidden="true"></span>
        \\    </div>
        \\    <div class="search-results" role="listbox"></div>
        \\    <div class="search-footer" data-component-item="command-footer">
        \\      <span><kbd>↑</kbd><kbd>↓</kbd> Select</span>
        \\      <span><kbd>↵</kbd> Open</span>
        \\      <span class="search-footer-end"><kbd>esc</kbd> Close</span>
        \\    </div>
        \\  </div>
        \\</div>
        \\
    );
    if (dev) try html.appendSlice(arena, "<script>window.__OPENMINT_DEV=true;</script>\n");
    if (std.mem.find(u8, current.html, "class=\"mermaid\"") != null) {
        try html.appendSlice(arena,
            \\<script type="module">
            \\import mermaid from "https://cdn.jsdelivr.net/npm/mermaid@11/dist/mermaid.esm.min.mjs";
            \\mermaid.initialize({ startOnLoad: true, theme: document.documentElement.getAttribute("data-theme") === "dark" ? "dark" : "neutral" });
            \\</script>
            \\
        );
    }
    try html.appendSlice(arena, "<script src=\"/assets/site.js\"></script>\n</body>\n</html>\n");
    return html.items;
}

fn sidebar(html: *std.ArrayList(u8), arena: std.mem.Allocator, cfg: config.Config, current: Page) !void {
    try html.appendSlice(arena, "<nav class=\"sidebar\" id=\"sidebar-content\" data-layout-item=\"sidebar\" aria-label=\"Pages\">\n<div class=\"side-scroll\">\n");
    if (cfg.division != .none and cfg.division != .tabs) {
        const active = activeDivision(cfg, current.href);
        try html.appendSlice(arena, "<div class=\"switcher\" data-layout-item=\"dropdown-switcher\">");
        for (cfg.nav, 0..) |item, index| {
            if (item.hidden) continue;
            const href = firstHref(item) orelse item.href orelse "/";
            try html.appendSlice(arena, "<a class=\"division-link");
            if (index == active) try html.appendSlice(arena, " is-active");
            try html.appendSlice(arena, "\" href=\"");
            try util.appendEscaped(html, arena, href);
            try html.appendSlice(arena, "\">");
            if (item.icon) |icon| try writeIcon(html, arena, icon);
            try util.appendEscaped(html, arena, item.label);
            try html.appendSlice(arena, "</a>");
        }
        try html.appendSlice(arena, "</div>\n");
    }
    if (cfg.global_anchors.len > 0) {
        try html.appendSlice(arena, "<div class=\"global-anchors\" data-layout-item=\"global-anchors\" data-sidebar-section=\"anchors\">");
        try navList(html, arena, cfg.global_anchors, current.href, 0);
        try html.appendSlice(arena, "</div>\n");
    }
    try html.appendSlice(arena, "<div data-sidebar-section=\"items\">");
    const active = activeDivision(cfg, current.href);
    if (cfg.division != .none) {
        if (active < cfg.nav.len) try navList(html, arena, cfg.nav[active].children, current.href, 0);
    } else try navList(html, arena, cfg.nav, current.href, 0);
    try html.appendSlice(arena, "</div>\n</div>\n");
    try html.appendSlice(arena, "</nav>\n");
}

fn navList(html: *std.ArrayList(u8), arena: std.mem.Allocator, items: []const config.Nav, href: []const u8, depth: usize) !void {
    try html.appendSlice(arena, "<div class=\"nav-children\">");
    for (items) |item| {
        switch (item.kind) {
            .group => {
                // Top-level groups start open; `expanded` only governs nested ones.
                const open = depth == 0 or item.expanded or contains(item, href);
                try html.appendSlice(arena, "<details class=\"nav-group\" data-layout-item=\"sidebar-group\"");
                if (open) try html.appendSlice(arena, " open");
                try html.appendSlice(arena, "><summary class=\"group-label\" data-layout-item=\"sidebar-group-trigger\">");
                if (item.icon) |icon| try writeIcon(html, arena, icon);
                if (item.href) |target| {
                    try html.appendSlice(arena, "<a class=\"grow\" href=\"");
                    try util.appendEscaped(html, arena, target);
                    try html.appendSlice(arena, "\" data-layout-item=\"sidebar-label\">");
                    try util.appendEscaped(html, arena, item.label);
                    try html.appendSlice(arena, "</a>");
                } else {
                    try html.appendSlice(arena, "<span class=\"grow\" data-layout-item=\"sidebar-label\">");
                    try util.appendEscaped(html, arena, item.label);
                    try html.appendSlice(arena, "</span>");
                }
                if (item.tag) |tag| {
                    try html.appendSlice(arena, "<span class=\"nav-tag\">");
                    try util.appendEscaped(html, arena, tag);
                    try html.appendSlice(arena, "</span>");
                }
                try html.appendSlice(arena, "</summary>");
                try navList(html, arena, item.children, href, depth + 1);
                try html.appendSlice(arena, "</details>");
            },
            .anchor, .link => {
                try html.appendSlice(arena, "<a class=\"nav-anchor\" data-layout-item=\"sidebar-anchor\" href=\"");
                try util.appendEscaped(html, arena, item.href orelse "#");
                try html.appendSlice(arena, "\">");
                if (item.icon) |icon| try writeIcon(html, arena, icon);
                try html.appendSlice(arena, "<span data-layout-item=\"sidebar-label\">");
                try util.appendEscaped(html, arena, item.label);
                try html.appendSlice(arena, "</span></a>");
            },
            .page, .endpoint => {
                const target = item.href orelse "#";
                try html.appendSlice(arena, "<a class=\"nav-link");
                if (util.eql(target, href)) try html.appendSlice(arena, " is-active");
                try html.appendSlice(arena, "\" data-layout-item=\"sidebar-item\" href=\"");
                try util.appendEscaped(html, arena, target);
                try html.appendSlice(arena, "\">");
                if (item.icon) |icon| try writeIcon(html, arena, icon);
                if (item.kind == .endpoint) {
                    if (item.endpoint_method) |method| {
                        try html.print(arena, "<span class=\"method method-{s}\">", .{std.ascii.lowerString(try arena.alloc(u8, method.len), method)});
                        try util.appendEscaped(html, arena, method);
                        try html.appendSlice(arena, "</span> ");
                    }
                    try util.appendEscaped(html, arena, item.endpoint_path orelse item.label);
                } else {
                    try html.appendSlice(arena, "<span data-layout-item=\"sidebar-label\">");
                    try util.appendEscaped(html, arena, if (item.label.len > 0) item.label else target);
                    try html.appendSlice(arena, "</span>");
                }
                try html.appendSlice(arena, "</a>");
            },
            else => {
                if (item.children.len > 0) try navList(html, arena, item.children, href, depth);
            },
        }
    }
    try html.appendSlice(arena, "</div>");
}

fn contains(item: config.Nav, href: []const u8) bool {
    if (item.href) |h| if (util.eql(h, href)) return true;
    for (item.children) |child| if (contains(child, href)) return true;
    return false;
}

fn activeDivision(cfg: config.Config, href: []const u8) usize {
    if (cfg.division == .none) return 0;
    var fallback: usize = 0;
    for (cfg.nav, 0..) |item, index| {
        if (item.is_default) fallback = index;
        if (contains(item, href)) return index;
    }
    return fallback;
}

fn firstHref(item: config.Nav) ?[]const u8 {
    if (item.href) |href| if (item.kind == .page or item.kind == .endpoint or item.kind == .anchor or item.kind == .link) return href;
    for (item.children) |child| if (firstHref(child)) |href| return href;
    return item.href;
}

fn topbar(html: *std.ArrayList(u8), arena: std.mem.Allocator, cfg: config.Config, current: Page) !void {
    try html.appendSlice(arena, "<header class=\"topbar\" id=\"navbar\" data-layout-item=\"navbar\">");
    try html.appendSlice(arena, "<div class=\"navbar-row\">");
    try html.appendSlice(arena, "<div class=\"navbar-start\">");
    try html.appendSlice(arena, "<button type=\"button\" class=\"icon-btn menu-btn\" data-nav-toggle data-layout-item=\"mobile-nav-trigger\" aria-label=\"Open navigation\">");
    try writeIcon(html, arena, "menu");
    try html.appendSlice(arena, "</button>");
    try html.appendSlice(arena, "<a class=\"brand\" href=\"");
    try util.appendEscaped(html, arena, cfg.logo_href orelse "/");
    try html.appendSlice(arena, "\">");
    try logo(html, arena, cfg);
    try html.appendSlice(arena, "</a></div>");
    try html.appendSlice(arena, "<button type=\"button\" class=\"search-btn\" data-search-open data-layout-item=\"search-entry\"><span class=\"search-btn-label\"><span class=\"ico\" aria-hidden=\"true\"><svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\" width=\"14\" height=\"14\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2\" stroke-linecap=\"round\" stroke-linejoin=\"round\"><circle cx=\"11\" cy=\"11\" r=\"8\"/><path d=\"m21 21-4.3-4.3\"/></svg></span><span>");
    try util.appendEscaped(html, arena, searchPrompt(arena, cfg));
    try html.appendSlice(arena, "</span></span><kbd>⌘K</kbd></button>");
    try html.appendSlice(arena, "<div class=\"navbar-end\">");
    if (cfg.navbar.len > 0) {
        try html.appendSlice(arena, "<nav class=\"nav-links\" data-layout-item=\"navbar-links\">");
        for (cfg.navbar) |link| {
            try html.appendSlice(arena, "<a href=\"");
            try util.appendEscaped(html, arena, link.href);
            try html.appendSlice(arena, "\">");
            if (link.icon) |icon| try writeIcon(html, arena, icon);
            try util.appendEscaped(html, arena, link.label);
            try html.appendSlice(arena, "</a>");
        }
        try html.appendSlice(arena, "</nav>");
    }
    if (cfg.navbar_primary) |cta| {
        try html.appendSlice(arena, "<a class=\"cta\" data-layout-item=\"navbar-primary\" href=\"");
        try util.appendEscaped(html, arena, cta.href);
        try html.appendSlice(arena, "\">");
        if (cta.icon) |icon| try writeIcon(html, arena, icon) else if (util.eql(cta.label, "GitHub")) try writeIcon(html, arena, "github");
        try util.appendEscaped(html, arena, cta.label);
        try html.appendSlice(arena, "</a>");
    }
    try html.appendSlice(arena, "<button type=\"button\" class=\"icon-btn\" data-theme-toggle data-layout-item=\"theme-toggle\" aria-label=\"Toggle theme\"><span class=\"only-light\">");
    try writeIcon(html, arena, "moon");
    try html.appendSlice(arena, "</span><span class=\"only-dark\">");
    try writeIcon(html, arena, "sun");
    try html.appendSlice(arena, "</span></button>");
    try html.appendSlice(arena, "</div></div>");
    if (cfg.division == .tabs) {
        const active = activeDivision(cfg, current.href);
        try html.appendSlice(arena, "<nav class=\"nav-tabs\" data-layout-item=\"tabs\" aria-label=\"Sections\">");
        for (cfg.nav, 0..) |item, index| {
            if (item.hidden) continue;
            const href = firstHref(item) orelse item.href orelse "/";
            try html.appendSlice(arena, "<a class=\"nav-tabs-item");
            if (index == active) try html.appendSlice(arena, " is-active");
            try html.appendSlice(arena, "\" data-layout-item=\"tabs-item\" href=\"");
            try util.appendEscaped(html, arena, href);
            try html.appendSlice(arena, "\">");
            if (item.icon) |icon| try writeIcon(html, arena, icon);
            try util.appendEscaped(html, arena, item.label);
            try html.appendSlice(arena, "</a>");
        }
        try html.appendSlice(arena, "</nav>");
    }
    try html.appendSlice(arena, "</header>\n");
}

fn searchPrompt(arena: std.mem.Allocator, cfg: config.Config) []const u8 {
    const value = cfg.get(arena, "search.prompt") orelse return "Search...";
    return if (value == .string and value.string.len > 0) value.string else "Search...";
}

fn logo(html: *std.ArrayList(u8), arena: std.mem.Allocator, cfg: config.Config) !void {
    if (cfg.logo_light) |light| {
        const dark = cfg.logo_dark orelse light;
        if (util.eql(dark, light)) {
            try html.appendSlice(arena, "<img alt=\"");
            try util.appendEscaped(html, arena, cfg.name);
            try html.appendSlice(arena, "\" src=\"");
            try util.appendEscaped(html, arena, light);
            try html.appendSlice(arena, "\">");
        } else {
            try html.appendSlice(arena, "<img class=\"only-light\" alt=\"");
            try util.appendEscaped(html, arena, cfg.name);
            try html.appendSlice(arena, "\" src=\"");
            try util.appendEscaped(html, arena, light);
            try html.appendSlice(arena, "\">");
            try html.appendSlice(arena, "<img class=\"only-dark\" alt=\"\" src=\"");
            try util.appendEscaped(html, arena, dark);
            try html.appendSlice(arena, "\">");
        }
        try html.appendSlice(arena, "<span>");
        try util.appendEscaped(html, arena, cfg.name);
        try html.appendSlice(arena, "</span>");
        return;
    }
    const letter: []const u8 = if (cfg.name.len > 0) cfg.name[0..1] else "O";
    try html.appendSlice(arena, "<span class=\"mark\">");
    try util.appendEscaped(html, arena, letter);
    try html.appendSlice(arena, "</span><span>");
    try util.appendEscaped(html, arena, cfg.name);
    try html.appendSlice(arena, "</span>");
}

fn pager(html: *std.ArrayList(u8), arena: std.mem.Allocator, current: Page, pages: []const Page) !void {
    if (current.prev == null and current.next == null) return;
    try html.appendSlice(arena, "<nav class=\"pager\" id=\"pagination\" data-layout-item=\"pagination\" aria-label=\"Pagination\">");
    if (current.prev) |index| {
        const page = pages[index];
        try html.appendSlice(arena, "<a href=\"");
        try util.appendEscaped(html, arena, page.href);
        try html.appendSlice(arena, "\" data-layout-item=\"pagination-previous\"><small>Previous</small>");
        try util.appendEscaped(html, arena, page.sidebar);
        try html.appendSlice(arena, "</a>");
    } else try html.appendSlice(arena, "<span></span>");
    if (current.next) |index| {
        const page = pages[index];
        try html.appendSlice(arena, "<a class=\"next\" href=\"");
        try util.appendEscaped(html, arena, page.href);
        try html.appendSlice(arena, "\" data-layout-item=\"pagination-next\"><small>Next</small>");
        try util.appendEscaped(html, arena, page.sidebar);
        try html.appendSlice(arena, "</a>");
    }
    try html.appendSlice(arena, "</nav>\n");
}

fn footerCols(html: *std.ArrayList(u8), arena: std.mem.Allocator, cfg: config.Config) !void {
    if (cfg.footer.len == 0 and cfg.socials.len == 0) return;
    try html.appendSlice(arena, "<footer class=\"site-footer\" id=\"footer\" data-layout-item=\"footer\">");
    if (cfg.socials.len > 0) {
        try html.appendSlice(arena, "<div class=\"socials\" data-layout-item=\"footer-socials\">");
        for (cfg.socials) |social| {
            try html.appendSlice(arena, "<a href=\"");
            try util.appendEscaped(html, arena, social.href);
            try html.appendSlice(arena, "\" data-layout-item=\"footer-social\" aria-label=\"");
            try util.appendEscaped(html, arena, social.label);
            try html.appendSlice(arena, "\">");
            // The `x` icon is a close mark, so the social network has its own name.
            const icon = if (util.eql(social.label, "x")) "x-twitter" else social.label;
            if (icons.markup(icon) != null) try writeIcon(html, arena, icon) else try util.appendEscaped(html, arena, social.label);
            try html.appendSlice(arena, "</a>");
        }
        try html.appendSlice(arena, "</div>");
    }
    if (cfg.footer.len > 0) try html.appendSlice(arena, "<div class=\"footer-cols\">");
    for (cfg.footer) |col| {
        try html.appendSlice(arena, "<div><h4>");
        try util.appendEscaped(html, arena, col.header);
        try html.appendSlice(arena, "</h4>");
        for (col.links) |link| {
            try html.appendSlice(arena, "<a href=\"");
            try util.appendEscaped(html, arena, link.href);
            try html.appendSlice(arena, "\">");
            try util.appendEscaped(html, arena, link.label);
            try html.appendSlice(arena, "</a>");
        }
        try html.appendSlice(arena, "</div>");
    }
    if (cfg.footer.len > 0) try html.appendSlice(arena, "</div>");
    try html.appendSlice(arena, "</footer>");
}

fn tocNav(html: *std.ArrayList(u8), arena: std.mem.Allocator, current: Page) !void {
    try html.appendSlice(arena, "<aside class=\"toc\" id=\"table-of-contents-layout\" data-layout-item=\"right-rail\" data-rail=\"toc\"><div id=\"table-of-contents\" data-layout-item=\"table-of-contents\"><p data-layout-item=\"toc-title\">On this page</p>");
    for (current.headings) |heading| {
        if (heading.level < 2 or heading.level > 3) continue;
        try html.appendSlice(arena, "<a class=\"");
        try html.appendSlice(arena, if (heading.level == 3) "h3" else "h2");
        try html.appendSlice(arena, "\" data-layout-item=\"table-of-contents-item\" href=\"#");
        try util.appendEscaped(html, arena, heading.id);
        try html.appendSlice(arena, "\">");
        try util.appendEscaped(html, arena, heading.text);
        try html.appendSlice(arena, "</a>");
    }
    try html.appendSlice(arena, "</div></aside>\n");
}

fn faviconLinks(html: *std.ArrayList(u8), arena: std.mem.Allocator, cfg: config.Config) !void {
    const light = cfg.favicon_light orelse "/favicon.svg";
    try html.appendSlice(arena, "<link rel=\"icon\" href=\"");
    try util.appendEscaped(html, arena, light);
    try html.appendSlice(arena, "\">\n");
    if (cfg.favicon_dark) |dark| {
        try html.appendSlice(arena, "<link rel=\"icon\" href=\"");
        try util.appendEscaped(html, arena, dark);
        try html.appendSlice(arena, "\" media=\"(prefers-color-scheme: dark)\">\n");
    }
}

fn fontLinks(html: *std.ArrayList(u8), arena: std.mem.Allocator, cfg: config.Config) !void {
    try html.appendSlice(arena, "<link rel=\"preconnect\" href=\"https://fonts.googleapis.com\">\n<link rel=\"stylesheet\" href=\"https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700&family=JetBrains+Mono:wght@400;500");
    if (cfg.serif) try html.appendSlice(arena, "&family=Source+Serif+4:opsz,wght@8..60,500;8..60,650");
    if (cfg.font_body) |font| if (!util.eql(font, "Inter")) {
        try html.appendSlice(arena, "&family=");
        try googleFamily(html, arena, font);
    };
    if (cfg.font_heading) |font| if (cfg.font_body == null or !util.eql(font, cfg.font_body.?)) {
        try html.appendSlice(arena, "&family=");
        try googleFamily(html, arena, font);
    };
    try html.appendSlice(arena, "&display=swap\">\n");
}

fn googleFamily(html: *std.ArrayList(u8), arena: std.mem.Allocator, family: []const u8) !void {
    for (family) |c| try html.append(arena, if (c == ' ') '+' else c);
}

fn writeIcon(html: *std.ArrayList(u8), arena: std.mem.Allocator, name: []const u8) !void {
    try html.appendSlice(arena, "<span class=\"ico\">");
    if (icons.markup(name)) |svg| try html.appendSlice(arena, svg) else if (!icons.isIconName(name)) try util.appendEscaped(html, arena, name) else try html.appendSlice(arena, icons.fallback);
    try html.appendSlice(arena, "</span>");
}

test "aspen chrome emits mintlify layout hooks" {
    const gpa = std.testing.allocator;
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const cfg = try config.parse(arena,
        \\{"name":"T","theme":"aspen","version":2,"colors":{"primary":"#0D9373"},"navigation":{"tabs":[{"tab":"Guides","groups":[{"group":"Start","pages":["index"]}]}]}}
    );
    var headings = [_]markdown.Heading{.{ .level = 2, .id = "hello", .text = "Hello" }};
    const page = Page{
        .href = "/",
        .out_path = "index.html",
        .title = "Hello",
        .sidebar = "Hello",
        .description = "Intro",
        .group = "Start",
        .html = "<p>Body</p>",
        .headings = headings[0..],
        .plain = "Body",
    };
    const html = try render(arena, cfg, page, &.{page}, false);
    try std.testing.expect(std.mem.find(u8, html, "data-docs-theme=\"aspen\"") != null);
    try std.testing.expect(std.mem.find(u8, html, "data-theme-version=\"2\"") != null);
    try std.testing.expect(std.mem.find(u8, html, "data-layout-item=\"page-actions\"") != null);
    try std.testing.expect(std.mem.find(u8, html, "data-layout-item=\"navbar\"") != null);
    try std.testing.expect(std.mem.find(u8, html, "data-layout-item=\"tabs\"") != null);
    try std.testing.expect(std.mem.find(u8, html, "data-layout-item=\"sidebar\"") != null);
    try std.testing.expect(std.mem.find(u8, html, "data-layout-item=\"page-header\"") != null);
    try std.testing.expect(std.mem.find(u8, html, "data-layout-item=\"table-of-contents\"") != null);
    try std.testing.expect(std.mem.find(u8, html, "id=\"page-title\"") != null);
    try std.testing.expect(std.mem.find(u8, html, "class=\"page\"") != null);
    try std.testing.expect(std.mem.find(u8, html, "no-toc") == null);
}

test "almond v1: inline tabs, nested groups closed, socials in the footer, author css last" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var cfg = try config.parse(arena,
        \\{"name":"T","theme":"almond","version":1,"colors":{"primary":"#7C3AED","dark":"#5B21B6"},"fonts":{"family":"Inter"},
        \\ "search":{"prompt":"Find it"},"footer":{"socials":{"x":"https://example.com/x"}},
        \\ "navigation":{"tabs":[{"tab":"Docs","groups":[{"group":"Top","pages":["a",
        \\   {"group":"Shut","pages":["b"]},{"group":"Ajar","expanded":true,"pages":["c"]}]}]}]}}
    );
    const sheets = [_][]const u8{"styles.css"};
    cfg.stylesheets = &sheets;
    const page = Page{
        .href = "/a/",
        .out_path = "a/index.html",
        .title = "A",
        .sidebar = "A",
        .description = "",
        .group = "Top",
        .html = "",
        .headings = &.{},
        .plain = "",
    };
    const html = try render(arena, cfg, page, &.{page}, false);
    const group = "<details class=\"nav-group\" data-layout-item=\"sidebar-group\"";
    var opens: [3]bool = undefined;
    var at: usize = 0;
    for (&opens) |*open| {
        at = (std.mem.findPos(u8, html, at, group) orelse return error.TestExpectedEqual) + group.len;
        open.* = util.starts(html[at..], " open");
    }
    try std.testing.expectEqual([3]bool{ true, false, true }, opens);
    try std.testing.expect(std.mem.find(u8, html, "--header-height:56px;") != null);
    try std.testing.expect(std.mem.find(u8, html, "--primary-dark:#5B21B6;") != null);
    // A custom property that refers to itself is invalid and drops the font.
    try std.testing.expect(std.mem.find(u8, html, "var(--font") == null);
    try std.testing.expect(std.mem.find(u8, html, "<span>Find it</span>") != null);
    try std.testing.expect(std.mem.find(u8, html, "placeholder=\"Find it\"") != null);
    const theme_css = std.mem.find(u8, html, "/assets/site.css") orelse return error.TestExpectedEqual;
    const own_css = std.mem.find(u8, html, "href=\"/styles.css\"") orelse return error.TestExpectedEqual;
    try std.testing.expect(own_css > theme_css);
    const footer = std.mem.find(u8, html, "data-layout-item=\"footer\"") orelse return error.TestExpectedEqual;
    const social = std.mem.find(u8, html, "data-layout-item=\"footer-social\"") orelse return error.TestExpectedEqual;
    try std.testing.expect(social > footer);
}

fn safeToken(s: []const u8) []const u8 {
    for (s) |c| if (!std.ascii.isAlphanumeric(c) and c != '-') return "info";
    return s;
}

pub fn faviconSvg(arena: std.mem.Allocator, cfg: config.Config) ![]u8 {
    const letter: []const u8 = if (cfg.name.len > 0) cfg.name[0..1] else "O";
    var html: std.ArrayList(u8) = .empty;
    try html.appendSlice(arena, "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 32 32\"><rect width=\"32\" height=\"32\" rx=\"8\" fill=\"");
    try util.appendEscaped(&html, arena, cfg.primary);
    try html.appendSlice(arena, "\"/><text x=\"16\" y=\"22\" text-anchor=\"middle\" font-family=\"sans-serif\" font-size=\"16\" fill=\"white\">");
    try util.appendEscaped(&html, arena, letter);
    try html.appendSlice(arena, "</text></svg>");
    return html.items;
}
