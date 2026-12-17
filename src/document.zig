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
    try html.appendSlice(arena, "<!DOCTYPE html>\n<html lang=\"en\"");
    try html.print(arena, " data-theme-name=\"{s}\"", .{cfg.theme});
    if (cfg.serif) try html.appendSlice(arena, " class=\"theme-serif\"");
    try html.appendSlice(arena, " style=\"");
    try html.print(arena, "--primary:{s};--primary-light:{s};--radius:{s};", .{ cfg.primary, cfg.primary_light, cfg.radius });
    if (cfg.font_body) |font| {
        try html.appendSlice(arena, "--font:'");
        try util.appendEscaped(&html, arena, font);
        try html.appendSlice(arena, "',var(--font);");
    }
    if (cfg.font_heading) |font| {
        try html.appendSlice(arena, "--font-heading:'");
        try util.appendEscaped(&html, arena, font);
        try html.appendSlice(arena, "',var(--font-heading);");
    }
    try html.appendSlice(arena, "\">\n<head>\n<meta charset=\"utf-8\">\n<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n");
    try html.appendSlice(arena, "<script>try{var t=localStorage.getItem('openmint-theme');if(!t)t=matchMedia('(prefers-color-scheme: dark)').matches?'dark':'light';document.documentElement.setAttribute('data-theme',t);}catch(e){}</script>\n");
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
    try html.appendSlice(arena, "<link rel=\"stylesheet\" href=\"/assets/site.css\">\n</head>\n<body>\n");
    try html.appendSlice(arena, "<a class=\"skip\" href=\"#content\">Skip to content</a>\n");
    if (cfg.banner) |banner| {
        const rendered = try markdown.render(arena, banner, .{});
        try html.print(arena, "<div class=\"banner {s}\" data-banner=\"", .{safeToken(cfg.banner_type)});
        try util.appendEscaped(&html, arena, banner);
        try html.appendSlice(arena, "\">");
        try html.appendSlice(arena, rendered.html);
        if (cfg.banner_dismiss) try html.appendSlice(arena, "<button type=\"button\" data-dismiss aria-label=\"Dismiss\">×</button>");
        try html.appendSlice(arena, "</div>\n");
    }
    try html.appendSlice(arena, "<div class=\"frame-app\">\n");
    try sidebar(&html, arena, cfg, current);
    try html.appendSlice(arena, "<div class=\"main\">\n");
    try topbar(&html, arena, cfg);
    const toc = !current.wide and current.headings.len > 0;
    try html.appendSlice(arena, if (toc) "<div class=\"page\">\n" else "<div class=\"page no-toc\">\n");
    try html.appendSlice(arena, "<article class=\"prose\" id=\"content\">\n");
    const starts_h1 = std.mem.startsWith(u8, util.trim(current.html), "<h1");
    if (current.group.len > 0 or !starts_h1 or current.description.len > 0 or current.updated != null) {
        try html.appendSlice(arena, "<header class=\"page-head\">");
        if (current.group.len > 0) {
            try html.appendSlice(arena, "<p class=\"eyebrow\">");
            try util.appendEscaped(&html, arena, current.group);
            try html.appendSlice(arena, "</p>");
        }
        if (!starts_h1 and !current.wide) {
            try html.appendSlice(arena, "<h1>");
            try util.appendEscaped(&html, arena, current.title);
            try html.appendSlice(arena, "</h1>");
        }
        if (current.description.len > 0 and !current.wide) {
            try html.appendSlice(arena, "<p class=\"lede\">");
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
    try html.appendSlice(arena, current.html);
    try pager(&html, arena, current, pages);
    try footerCols(&html, arena, cfg);
    try html.appendSlice(arena, "</article>\n");
    if (toc) try tocNav(&html, arena, current);
    try html.appendSlice(arena, "</div></div></div>\n");
    try html.appendSlice(arena,
        \\<div class="search-backdrop" data-search>
        \\  <div class="search-modal" role="dialog" aria-label="Search">
        \\    <input type="search" placeholder="Search documentation" aria-label="Search">
        \\    <div class="search-results"></div>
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
    try html.appendSlice(arena, "<aside class=\"sidebar\">\n<a class=\"brand\" href=\"");
    try util.appendEscaped(html, arena, cfg.logo_href orelse "/");
    try html.appendSlice(arena, "\">");
    try logo(html, arena, cfg);
    try html.appendSlice(arena, "</a>\n<div class=\"side-scroll\">\n");
    const active = activeDivision(cfg, current.href);
    if (cfg.division != .none) {
        try html.appendSlice(arena, "<div class=\"tab-row\">");
        for (cfg.nav, 0..) |item, index| {
            if (item.hidden) continue;
            const href = firstHref(item) orelse item.href orelse "/";
            try html.appendSlice(arena, "<a class=\"division-link");
            if (index == active) try html.appendSlice(arena, " is-active");
            try html.appendSlice(arena, "\" href=\"");
            try util.appendEscaped(html, arena, href);
            try html.appendSlice(arena, "\">");
            try util.appendEscaped(html, arena, item.label);
            try html.appendSlice(arena, "</a>");
        }
        try html.appendSlice(arena, "</div>\n");
        if (active < cfg.nav.len) try navList(html, arena, cfg.nav[active].children, current.href);
    } else try navList(html, arena, cfg.nav, current.href);
    try html.appendSlice(arena, "</div>\n");
    if (cfg.socials.len > 0) {
        try html.appendSlice(arena, "<div class=\"side-foot\">");
        for (cfg.socials) |social| {
            try html.appendSlice(arena, "<a href=\"");
            try util.appendEscaped(html, arena, social.href);
            try html.appendSlice(arena, "\">");
            try util.appendEscaped(html, arena, social.label);
            try html.appendSlice(arena, "</a>");
        }
        try html.appendSlice(arena, "</div>");
    }
    try html.appendSlice(arena, "</aside>\n");
}

fn navList(html: *std.ArrayList(u8), arena: std.mem.Allocator, items: []const config.Nav, href: []const u8) !void {
    try html.appendSlice(arena, "<div class=\"nav-children\">");
    for (items) |item| {
        switch (item.kind) {
            .group => {
                const open = item.expanded or contains(item, href);
                try html.appendSlice(arena, "<details class=\"nav-group\"");
                if (open) try html.appendSlice(arena, " open");
                try html.appendSlice(arena, "><summary class=\"group-label\">");
                if (item.icon) |icon| try writeIcon(html, arena, icon);
                if (item.href) |target| {
                    try html.appendSlice(arena, "<a class=\"grow\" href=\"");
                    try util.appendEscaped(html, arena, target);
                    try html.appendSlice(arena, "\">");
                    try util.appendEscaped(html, arena, item.label);
                    try html.appendSlice(arena, "</a>");
                } else {
                    try html.appendSlice(arena, "<span class=\"grow\">");
                    try util.appendEscaped(html, arena, item.label);
                    try html.appendSlice(arena, "</span>");
                }
                if (item.tag) |tag| {
                    try html.appendSlice(arena, "<span class=\"nav-tag\">");
                    try util.appendEscaped(html, arena, tag);
                    try html.appendSlice(arena, "</span>");
                }
                try html.appendSlice(arena, "</summary>");
                try navList(html, arena, item.children, href);
                try html.appendSlice(arena, "</details>");
            },
            .anchor, .link => {
                try html.appendSlice(arena, "<a class=\"nav-anchor\" href=\"");
                try util.appendEscaped(html, arena, item.href orelse "#");
                try html.appendSlice(arena, "\">");
                if (item.icon) |icon| try writeIcon(html, arena, icon);
                try util.appendEscaped(html, arena, item.label);
                try html.appendSlice(arena, "</a>");
            },
            .page, .endpoint => {
                const target = item.href orelse "#";
                try html.appendSlice(arena, "<a class=\"nav-link");
                if (util.eql(target, href)) try html.appendSlice(arena, " is-active");
                try html.appendSlice(arena, "\" href=\"");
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
                } else try util.appendEscaped(html, arena, if (item.label.len > 0) item.label else target);
                try html.appendSlice(arena, "</a>");
            },
            else => {
                if (item.children.len > 0) try navList(html, arena, item.children, href);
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

fn topbar(html: *std.ArrayList(u8), arena: std.mem.Allocator, cfg: config.Config) !void {
    try html.appendSlice(arena, "<header class=\"topbar\">");
    try html.appendSlice(arena, "<button type=\"button\" class=\"icon-btn menu-btn\" data-nav-toggle aria-label=\"Open navigation\">");
    try writeIcon(html, arena, "menu");
    try html.appendSlice(arena, "</button>");
    try html.appendSlice(arena, "<button type=\"button\" class=\"search-btn\" data-search-open><span>Search</span><kbd>⌘K</kbd></button>");
    try html.appendSlice(arena, "<div class=\"spacer\"></div>");
    if (cfg.navbar.len > 0) {
        try html.appendSlice(arena, "<nav class=\"nav-links\">");
        for (cfg.navbar) |link| {
            try html.appendSlice(arena, "<a href=\"");
            try util.appendEscaped(html, arena, link.href);
            try html.appendSlice(arena, "\">");
            try util.appendEscaped(html, arena, link.label);
            try html.appendSlice(arena, "</a>");
        }
        try html.appendSlice(arena, "</nav>");
    }
    try html.appendSlice(arena, "<button type=\"button\" class=\"icon-btn\" data-theme-toggle aria-label=\"Toggle theme\"><span class=\"only-light\">");
    try writeIcon(html, arena, "moon");
    try html.appendSlice(arena, "</span><span class=\"only-dark\">");
    try writeIcon(html, arena, "sun");
    try html.appendSlice(arena, "</span></button>");
    if (cfg.navbar_primary) |cta| {
        try html.appendSlice(arena, "<a class=\"cta\" href=\"");
        try util.appendEscaped(html, arena, cta.href);
        try html.appendSlice(arena, "\">");
        try util.appendEscaped(html, arena, cta.label);
        try html.appendSlice(arena, "</a>");
    }
    try html.appendSlice(arena, "</header>\n");
}

fn logo(html: *std.ArrayList(u8), arena: std.mem.Allocator, cfg: config.Config) !void {
    if (cfg.logo_light) |light| {
        try html.appendSlice(arena, "<img class=\"only-light\" alt=\"");
        try util.appendEscaped(html, arena, cfg.name);
        try html.appendSlice(arena, "\" src=\"");
        try util.appendEscaped(html, arena, light);
        try html.appendSlice(arena, "\">");
        if (cfg.logo_dark) |dark| if (!util.eql(dark, light)) {
            try html.appendSlice(arena, "<img class=\"only-dark\" alt=\"\" src=\"");
            try util.appendEscaped(html, arena, dark);
            try html.appendSlice(arena, "\">");
        };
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
    try html.appendSlice(arena, "<nav class=\"pager\">");
    if (current.prev) |index| {
        const page = pages[index];
        try html.appendSlice(arena, "<a href=\"");
        try util.appendEscaped(html, arena, page.href);
        try html.appendSlice(arena, "\"><small>Previous</small>");
        try util.appendEscaped(html, arena, page.sidebar);
        try html.appendSlice(arena, "</a>");
    } else try html.appendSlice(arena, "<span></span>");
    if (current.next) |index| {
        const page = pages[index];
        try html.appendSlice(arena, "<a class=\"next\" href=\"");
        try util.appendEscaped(html, arena, page.href);
        try html.appendSlice(arena, "\"><small>Next</small>");
        try util.appendEscaped(html, arena, page.sidebar);
        try html.appendSlice(arena, "</a>");
    }
    try html.appendSlice(arena, "</nav>\n");
}

fn footerCols(html: *std.ArrayList(u8), arena: std.mem.Allocator, cfg: config.Config) !void {
    if (cfg.footer.len == 0) return;
    try html.appendSlice(arena, "<div class=\"footer-cols\">");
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
    try html.appendSlice(arena, "</div>");
}

fn tocNav(html: *std.ArrayList(u8), arena: std.mem.Allocator, current: Page) !void {
    try html.appendSlice(arena, "<aside class=\"toc\"><p>On this page</p>");
    for (current.headings) |heading| {
        if (heading.level < 2 or heading.level > 3) continue;
        try html.appendSlice(arena, "<a class=\"");
        try html.appendSlice(arena, if (heading.level == 3) "h3" else "h2");
        try html.appendSlice(arena, "\" href=\"#");
        try util.appendEscaped(html, arena, heading.id);
        try html.appendSlice(arena, "\">");
        try util.appendEscaped(html, arena, heading.text);
        try html.appendSlice(arena, "</a>");
    }
    try html.appendSlice(arena, "</aside>\n");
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
