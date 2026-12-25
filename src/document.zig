const std = @import("std");
const util = @import("util.zig");
const icons = @import("icons.zig");
const markdown = @import("markdown.zig");
const config = @import("config.zig");
const style = @import("style.zig");
const switchers = @import("switchers.zig");
const themes = @import("themes.zig");
const seo = @import("seo.zig");
const frontmatter = @import("frontmatter.zig");

/// The divisions a page belongs to, by label. `section` is the innermost one.
pub const Place = struct {
    section: []const u8 = "",
    tab: []const u8 = "",
    product: []const u8 = "",
    version: []const u8 = "",
    language: []const u8 = "",
};

/// `solo` pages (404, search) fill the space under the navbar on their own.
pub const Kind = enum { normal, solo };

pub const Page = struct {
    href: []const u8,
    out_path: []const u8,
    /// Project-relative source file. Empty for generated pages.
    source: []const u8 = "",
    title: []const u8,
    sidebar: []const u8,
    description: []const u8,
    group: []const u8,
    crumb: []const u8 = "",
    html: []const u8,
    headings: []markdown.Heading,
    plain: []const u8,
    /// Source for the page's `.md` address. Empty when there is none.
    markdown: []const u8 = "",
    /// Entries of the page's RSS feed. Empty when there is no feed.
    feed: []const markdown.FeedEntry = &.{},
    /// Frontmatter `rss`: show a button that links to the feed.
    rss_button: bool = false,
    in_nav: bool = true,
    /// A page file that no navigation entry names.
    orphan: bool = false,
    wide: bool = false,
    /// Right-hand column that replaces the table of contents.
    rail: []const u8 = "",
    rail_kind: markdown.RailKind = .toc,
    /// Carries `<meta name="robots" content="noindex">`.
    noindex: bool = false,
    /// In the sitemap and `llms.txt`.
    listed: bool = true,
    /// In the search index.
    searched: bool = true,
    /// Part of the default language and version, the ones `llms.txt` covers.
    primary: bool = true,
    boost: f64 = 1,
    /// Frontmatter `keywords`, joined with commas.
    keywords: []const u8 = "",
    meta: frontmatter.Meta = .{},
    /// The OpenAPI file of an API page.
    spec: []const u8 = "",
    related: []const Related = &.{},
    updated: ?[]const u8 = null,
    prev: ?usize = null,
    next: ?usize = null,
    place: Place = .{},
    kind: Kind = .normal,
    /// The 404 page of a site that sends unknown addresses to its home page.
    redirect_home: bool = false,

    /// Whether the page is also served as Markdown, even an empty one.
    pub fn hasMarkdown(self: Page) bool {
        return self.source.len > 0 or self.markdown.len > 0;
    }
};

pub const Related = struct { title: []const u8, href: []const u8 };

pub fn render(arena: std.mem.Allocator, cfg: config.Config, current: Page, pages: []const Page, dev: bool) ![]u8 {
    var html: std.ArrayList(u8) = .empty;
    const v1 = cfg.theme_version == 1;
    const rail = current.rail.len > 0;
    const toc = !current.wide and !rail and hasToc(current);
    const path = switchers.trail(cfg, current.href);
    const has_tabs = path.find(.tabs) != null;
    // Almond v1 keeps its tabs on the navbar row instead of a second row.
    const inline_tabs = util.eql(cfg.theme, "almond") and cfg.theme_version == 1;
    try html.appendSlice(arena, "<!DOCTYPE html>\n<html lang=\"");
    try util.appendEscaped(&html, arena, if (path.find(.languages)) |level| level.current().label else "en");
    try html.append(arena, '"');
    if (cfg.serif and v1) try html.appendSlice(arena, " class=\"theme-serif\"");
    try html.print(arena, " data-docs-theme=\"{s}\" data-theme-name=\"{s}\" data-theme-version=\"{d}\"", .{ cfg.theme, cfg.theme, cfg.theme_version });
    try html.print(arena, " data-tabs=\"{s}\" data-has-toc=\"{s}\" data-has-header=\"true\" data-has-page-bar=\"true\" data-theme-preference=\"system\"", .{ if (has_tabs) "on" else "off", if (toc) "true" else "false" });
    try html.appendSlice(arena, " data-current-path=\"");
    try util.appendEscaped(&html, arena, current.href);
    try html.appendSlice(arena, "\" data-banner-state=\"");
    try html.appendSlice(arena, if (cfg.banner != null) "visible" else "hidden");
    try html.appendSlice(arena, "\" style=\"");
    // Version 2 themes set their own heights and corners.
    if (v1) try html.print(arena, "--header-height:{s};--radius:{s};", .{ if (has_tabs and !inline_tabs) "104px" else "56px", cfg.radius });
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
    try html.print(arena, "\" data-page-mode=\"{s}", .{if (current.wide) "wide" else "default"});
    try html.appendSlice(arena, "\">\n<head>\n<meta charset=\"utf-8\">\n<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n");
    try html.appendSlice(arena, "<script>try{var t=localStorage.getItem('openmint-theme');if(!t)t=matchMedia('(prefers-color-scheme: dark)').matches?'dark':'light';var r=document.documentElement;r.setAttribute('data-theme',t);r.classList.toggle('dark',t==='dark');r.classList.toggle('light',t!=='dark');}catch(e){}</script>\n");
    try html.appendSlice(arena, "<title>");
    try util.appendEscaped(&html, arena, current.title);
    if (!util.eql(current.title, cfg.name)) {
        try html.appendSlice(arena, " - ");
        try util.appendEscaped(&html, arena, cfg.name);
    }
    try html.appendSlice(arena, "</title>\n");
    try seo.head(&html, arena, cfg, current, &path);
    if (current.redirect_home) try html.appendSlice(arena, "<meta http-equiv=\"refresh\" content=\"0;url=/\">\n");
    if (current.feed.len > 0) try html.print(arena, "<link rel=\"alternate\" type=\"application/rss+xml\" href=\"{s}\">\n", .{try util.escape(arena, try feedPath(arena, current.href))});
    try faviconLinks(&html, arena, cfg);
    try fontLinks(&html, arena, cfg);
    try html.appendSlice(arena, "<link rel=\"stylesheet\" href=\"/assets/site.css\">\n");
    try colorStyle(&html, arena, cfg);
    for (cfg.stylesheets) |sheet| {
        try html.appendSlice(arena, "<link rel=\"stylesheet\" href=\"/");
        try util.appendEscaped(&html, arena, sheet);
        try html.appendSlice(arena, "\">\n");
    }
    try html.appendSlice(arena, "</head>\n<body");
    if (current.kind == .solo) try html.appendSlice(arena, " class=\"solo-page\"");
    try html.appendSlice(arena, ">\n");
    try html.appendSlice(arena, "<a class=\"skip\" data-layout-item=\"skip-link\" href=\"#content\">Skip to content</a>\n");
    if (!v1) {
        try backgroundImage(&html, arena, cfg);
        try html.appendSlice(arena, "<header class=\"site-header\" data-layout-item=\"header\">\n");
    }
    if (cfg.banner) |banner| {
        const rendered = try markdown.render(arena, banner, .{});
        try html.print(arena, "<div class=\"banner {s}\" id=\"banner\" data-layout-item=\"banner\" data-banner=\"", .{safeToken(cfg.banner_type)});
        try util.appendEscaped(&html, arena, banner);
        try html.appendSlice(arena, "\">");
        try html.appendSlice(arena, rendered.html);
        if (cfg.banner_dismiss) try html.appendSlice(arena, "<button type=\"button\" data-dismiss aria-label=\"Dismiss\">×</button>");
        try html.appendSlice(arena, "</div>\n");
    }
    try topbar(&html, arena, cfg, current, &path);
    if (!v1) try html.appendSlice(arena, "</header>\n");
    if (current.kind == .solo) {
        try html.appendSlice(arena, "<main class=\"solo\" id=\"content\" data-layout-item=\"content\">\n");
        try html.appendSlice(arena, current.html);
        try html.appendSlice(arena, "</main>\n");
    } else try layout(&html, arena, cfg, current, pages, &path, toc);
    try searchDialog(&html, arena, cfg);
    if (dev) try html.appendSlice(arena, "<script>window.__OPENMINT_DEV=true;</script>\n");
    if (std.mem.find(u8, current.html, "class=\"mermaid\"") != null or std.mem.find(u8, current.rail, "class=\"mermaid\"") != null) {
        try html.appendSlice(arena,
            \\<script type="module">
            \\import mermaid from "https://cdn.jsdelivr.net/npm/mermaid@11/dist/mermaid.esm.min.mjs";
            \\mermaid.initialize({ startOnLoad: true, theme: document.documentElement.getAttribute("data-theme") === "dark" ? "dark" : "neutral" });
            \\</script>
            \\
        );
    }
    try mathScript(&html, arena, cfg, current);
    try html.appendSlice(arena, "<script src=\"/assets/site.js\"></script>\n");
    for (cfg.scripts) |script| {
        try html.appendSlice(arena, "<script src=\"/");
        try util.appendEscaped(&html, arena, script);
        try html.appendSlice(arena, "\"></script>\n");
    }
    try html.appendSlice(arena, "</body>\n</html>\n");
    return html.items;
}

/// Sidebar, article and right-hand column.
fn layout(html: *std.ArrayList(u8), arena: std.mem.Allocator, cfg: config.Config, current: Page, pages: []const Page, path: *const switchers.Trail, toc: bool) !void {
    const v1 = cfg.theme_version == 1;
    const rail = current.rail.len > 0;
    if (!v1) try pageBar(html, arena, current, toc);
    try html.appendSlice(arena, if (!v1 and lonePage(path) and !themes.get(cfg.theme).sidebarChrome()) "<div class=\"frame-app no-sidebar\" data-layout-item=\"layout\">\n" else "<div class=\"frame-app\" data-layout-item=\"layout\">\n");
    try sidebar(html, arena, cfg, current, path);
    try html.appendSlice(arena, "<div class=\"main\" id=\"content-container\">\n");
    try html.appendSlice(arena, if (current.wide) "<div class=\"page wide\">\n" else if (rail) "<div class=\"page has-rail\">\n" else "<div class=\"page\">\n");
    try html.appendSlice(arena, "<div class=\"content\" id=\"content-area\" data-layout-item=\"content\">\n");
    try html.appendSlice(arena, "<article class=\"prose\" id=\"content\" data-layout-item=\"article\" data-page-href=\"");
    try util.appendEscaped(html, arena, current.href);
    try html.appendSlice(arena, "\" data-page-title=\"");
    try util.appendEscaped(html, arena, current.title);
    try html.appendSlice(arena, "\">\n");
    if (!current.wide) {
        try html.appendSlice(arena, "<header class=\"page-head\" id=\"header\" data-layout-item=\"page-header\">");
        if (current.group.len > 0) {
            try html.appendSlice(arena, "<p class=\"eyebrow\" data-layout-item=\"eyebrow\">");
            try util.appendEscaped(html, arena, current.group);
            try html.appendSlice(arena, "</p>");
        }
        try html.appendSlice(arena, "<div class=\"page-head-row\"><h1 id=\"page-title\" data-layout-item=\"page-title\">");
        try util.appendEscaped(html, arena, current.title);
        try html.appendSlice(arena, "</h1>");
        const with_rss = current.rss_button and current.feed.len > 0;
        if (with_rss) {
            try html.print(arena, "<div class=\"head-tools\"><a class=\"rss-button\" href=\"{s}\" aria-label=\"RSS feed\" title=\"RSS feed\">", .{try util.escape(arena, try feedPath(arena, current.href))});
            try writeIcon(html, arena, "rss");
            try html.appendSlice(arena, "</a>");
        }
        try pageActions(html, arena, cfg, current);
        try html.appendSlice(arena, if (with_rss) "</div></div>" else "</div>");
        if (current.description.len > 0) {
            try html.appendSlice(arena, "<p class=\"lede\" data-layout-item=\"page-description\">");
            try util.appendEscaped(html, arena, current.description);
            try html.appendSlice(arena, "</p>");
        }
        if (current.updated) |date| if (date.len > 0) {
            try html.appendSlice(arena, "<p class=\"updated\">Updated ");
            try util.appendEscaped(html, arena, date);
            try html.appendSlice(arena, "</p>");
        };
        try html.appendSlice(arena, "</header>\n");
    }
    try html.appendSlice(arena, if (v1) "<div class=\"mdx-content\">" else "<div class=\"mdx-content flow\">");
    try html.appendSlice(arena, current.html);
    try html.appendSlice(arena, "</div>\n");
    try relatedPages(html, arena, current);
    if (!v1) try html.appendSlice(arena, "</article>\n<div class=\"page-footer\" data-layout-item=\"page-footer\">");
    try pager(html, arena, cfg, current, pages);
    if (!v1) try html.appendSlice(arena, "</div>");
    try footerCols(html, arena, cfg);
    try html.appendSlice(arena, if (v1) "</article>\n</div>\n" else "</div>\n");
    if (toc) try tocNav(html, arena, current);
    if (rail) {
        try html.print(arena, "<aside class=\"rail\" data-layout-item=\"right-rail\" data-rail=\"{s}\">", .{@tagName(current.rail_kind)});
        try html.appendSlice(arena, current.rail);
        try html.appendSlice(arena, "</aside>\n");
    }
    try html.appendSlice(arena, "</div></div></div>\n");
}

fn searchDialog(html: *std.ArrayList(u8), arena: std.mem.Allocator, cfg: config.Config) !void {
    try html.appendSlice(arena,
        \\<div class="search-backdrop" data-search data-layout-item="search">
        \\  <div class="search-modal" role="dialog" aria-label="Search" data-component-item="command-popup">
        \\    <div class="search-head">
        \\      <span class="search-ico" aria-hidden="true"><svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="11" cy="11" r="8"/><path d="m21 21-4.3-4.3"/></svg></span>
        \\      <input type="search" placeholder="
    );
    try util.appendEscaped(html, arena, searchPrompt(arena, cfg));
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
}

/// Colours as the RGB triplets that custom CSS reads, `rgb(var(--primary))`.
/// They come after the theme and before the author's own stylesheets.
fn colorStyle(html: *std.ArrayList(u8), arena: std.mem.Allocator, cfg: config.Config) !void {
    const primary = util.hexRgb(cfg.primary) orelse .{ 0, 0, 0 };
    try html.appendSlice(arena, "<style>:root{");
    try triplet(html, arena, "--primary", primary);
    try triplet(html, arena, "--primary-light", util.hexRgb(cfg.primary_light) orelse primary);
    try triplet(html, arena, "--primary-dark", util.hexRgb(cfg.primary_dark orelse cfg.primary) orelse primary);
    // White text on dark brand colours, black on light ones.
    const luma = (@as(u32, primary[0]) * 299 + @as(u32, primary[1]) * 587 + @as(u32, primary[2]) * 114) / 1000;
    try triplet(html, arena, "--tooltip-foreground", if (luma > 186) .{ 0, 0, 0 } else .{ 255, 255, 255 });
    const light = background(arena, cfg, "background.color.light");
    const dark = background(arena, cfg, "background.color.dark");
    try triplet(html, arena, "--background-light", light orelse .{ 255, 255, 255 });
    try triplet(html, arena, "--background-dark", dark orelse mix(11, primary, 1));
    for (grays) |gray| try triplet(html, arena, gray[0], mix(gray[1], primary, 3));
    if (light != null) try html.appendSlice(arena, "--bg:rgb(var(--background-light));");
    try html.appendSlice(arena, "}");
    if (dark != null) try html.appendSlice(arena, ":root.dark{--bg:rgb(var(--background-dark));}");
    try html.appendSlice(arena, "</style>\n");
}

/// Neutral steps, before each takes a trace of the primary colour.
const grays = [_]struct { []const u8, u8 }{
    .{ "--gray-50", 250 },  .{ "--gray-100", 245 }, .{ "--gray-200", 229 }, .{ "--gray-300", 212 },
    .{ "--gray-400", 163 }, .{ "--gray-500", 115 }, .{ "--gray-600", 82 },  .{ "--gray-700", 64 },
    .{ "--gray-800", 38 },  .{ "--gray-900", 23 },  .{ "--gray-950", 10 },
};

fn mix(neutral: u8, tint: [3]u8, percent: u32) [3]u8 {
    var out: [3]u8 = undefined;
    for (&out, tint) |*channel, hue| channel.* = @intCast((@as(u32, neutral) * (100 - percent) + @as(u32, hue) * percent + 50) / 100);
    return out;
}

fn triplet(html: *std.ArrayList(u8), arena: std.mem.Allocator, name: []const u8, rgb: [3]u8) !void {
    try html.print(arena, "{s}:{d} {d} {d};", .{ name, rgb[0], rgb[1], rgb[2] });
}

fn background(arena: std.mem.Allocator, cfg: config.Config, key: []const u8) ?[3]u8 {
    const value = cfg.get(arena, key) orelse return null;
    return if (value == .string) util.hexRgb(value.string) else null;
}

fn backgroundImage(html: *std.ArrayList(u8), arena: std.mem.Allocator, cfg: config.Config) !void {
    const value = cfg.get(arena, "background.image") orelse return;
    const both = if (value == .string) value.string else null;
    const light = both orelse util.jsonString(value, "light") orelse return;
    const dark = both orelse util.jsonString(value, "dark") orelse light;
    try html.appendSlice(arena, "<div class=\"page-background\" data-layout-item=\"background-image\" aria-hidden=\"true\">");
    for ([_][2][]const u8{ .{ "only-light", light }, .{ "only-dark", dark } }) |image| {
        try html.print(arena, "<img class=\"{s}\" alt=\"\" src=\"", .{image[0]});
        try util.appendEscaped(html, arena, image[1]);
        try html.appendSlice(arena, "\">");
    }
    try html.appendSlice(arena, "</div>\n");
}

/// `styling.latex`: unset loads the renderer on pages with formulas, `true` on
/// every page, `false` never.
fn mathScript(html: *std.ArrayList(u8), arena: std.mem.Allocator, cfg: config.Config, current: Page) !void {
    const hook = "data-component-item=\"formula-";
    const used = std.mem.find(u8, current.html, hook) != null or std.mem.find(u8, current.rail, hook) != null;
    const setting: ?bool = if (cfg.get(arena, "styling.latex")) |value| (if (value == .bool) value.bool else null) else null;
    if (!(setting orelse used)) return;
    try html.appendSlice(arena,
        \\<link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/katex@0.16/dist/katex.min.css">
        \\<script type="module">
        \\import katex from "https://cdn.jsdelivr.net/npm/katex@0.16/dist/katex.mjs";
        \\document.querySelectorAll("[data-component-item^='formula-']").forEach(function (node) {
        \\  var tex = node.textContent;
        \\  try { katex.render(tex, node, { displayMode: node.dataset.componentItem === "formula-block" }); }
        \\  catch (error) { node.textContent = tex; node.title = error.message; node.dataset.componentItem = "formula-error"; }
        \\});
        \\</script>
        \\
    );
}

/// A tab that holds one page needs no sidebar.
fn lonePage(path: *const switchers.Trail) bool {
    if (path.find(.tabs) == null or path.find(.dropdowns) != null) return false;
    return path.rest.len == 1 and path.rest[0].kind == .page;
}

fn hasToc(current: Page) bool {
    for (current.headings) |heading| if (heading.level == 2 or heading.level == 3) return true;
    return false;
}

/// Phone-width row under the navbar: the group name and the table of contents.
fn pageBar(html: *std.ArrayList(u8), arena: std.mem.Allocator, current: Page, toc: bool) !void {
    try html.appendSlice(arena, "<div class=\"page-bar\" data-layout-item=\"page-bar\"><span>");
    try util.appendEscaped(html, arena, current.group);
    try html.appendSlice(arena, "</span>");
    if (toc) {
        try html.appendSlice(arena, "<details class=\"menu\"><summary data-layout-item=\"page-bar-trigger\">On this page");
        try writeIcon(html, arena, "chevrons-up-down");
        try html.appendSlice(arena, "</summary><div class=\"menu-popup page-bar-list\" data-layout-item=\"page-bar-popup\" data-component-item=\"popover-popup\">");
        try tocItems(html, arena, current);
        try html.appendSlice(arena, "</div></details>");
    }
    try html.appendSlice(arena, "</div>\n");
}

const Action = struct { id: []const u8, label: []const u8, icon: []const u8, url: []const u8 = "" };

/// Built-in ids of `contextual.options` that work without a hosted service.
const actions = [_]Action{
    .{ .id = "copy", .label = "Copy page", .icon = "clipboard" },
    .{ .id = "view", .label = "View as Markdown", .icon = "file-text" },
    .{ .id = "chatgpt", .label = "Open in ChatGPT", .icon = "arrow-up-right", .url = "https://chatgpt.com/?prompt=" },
    .{ .id = "claude", .label = "Open in Claude", .icon = "arrow-up-right", .url = "https://claude.ai/new?q=" },
    .{ .id = "perplexity", .label = "Open in Perplexity", .icon = "arrow-up-right", .url = "https://www.perplexity.ai/search?q=" },
    .{ .id = "grok", .label = "Open in Grok", .icon = "arrow-up-right", .url = "https://grok.com/?q=" },
};

fn pageActions(html: *std.ArrayList(u8), arena: std.mem.Allocator, cfg: config.Config, current: Page) !void {
    if (cfg.theme_version == 1) {
        try html.appendSlice(arena, "<div class=\"page-actions\" data-layout-item=\"page-actions\"><button type=\"button\" class=\"copy-page\" data-copy-page>");
        try writeIcon(html, arena, "copy");
        return html.appendSlice(arena, "<span data-copy-label>Copy page</span></button></div>");
    }
    var chosen: std.ArrayList(Action) = .empty;
    if (cfg.get(arena, "contextual.options")) |value| {
        // An empty list turns the menu off.
        for (util.jsonArray(value) orelse &.{}) |item| {
            if (item != .string) continue;
            for (actions) |action| if (util.eql(action.id, item.string)) {
                if (util.eql(action.id, "view") and !current.hasMarkdown()) continue;
                try chosen.append(arena, action);
            };
        }
    } else try chosen.append(arena, actions[0]);
    if (chosen.items.len == 0) return;
    try html.appendSlice(arena, "<div class=\"page-actions\" data-layout-item=\"page-actions\">");
    try writeAction(html, arena, chosen.items[0], current, "copy-page");
    if (chosen.items.len > 1) {
        try html.appendSlice(arena, "<details class=\"menu\"><summary aria-label=\"More page actions\">");
        try writeIcon(html, arena, "chevrons-up-down");
        try html.appendSlice(arena, "</summary><div class=\"menu-popup\" data-component-item=\"menu-popup\">");
        for (chosen.items) |action| try writeAction(html, arena, action, current, "");
        try html.appendSlice(arena, "</div></details>");
    }
    try html.appendSlice(arena, "</div>");
}

fn writeAction(html: *std.ArrayList(u8), arena: std.mem.Allocator, action: Action, current: Page, class: []const u8) !void {
    const copy = util.eql(action.id, "copy");
    if (copy) {
        try html.print(arena, "<button type=\"button\" class=\"{s}\" data-copy-page", .{class});
        if (current.hasMarkdown()) try html.print(arena, " data-markdown=\"{s}\"", .{try markdownPath(arena, current.href)});
        try html.appendSlice(arena, ">");
    } else if (util.eql(action.id, "view")) {
        try html.print(arena, "<a class=\"{s}\" href=\"{s}\">", .{ class, try markdownPath(arena, current.href) });
    } else {
        // The script adds the page address, which a static build does not know.
        try html.print(arena, "<a class=\"{s}\" data-ask href=\"{s}\" target=\"_blank\" rel=\"noreferrer\">", .{ class, action.url });
    }
    try writeIcon(html, arena, action.icon);
    try html.print(arena, "<span{s}>{s}</span>{s}", .{ if (copy) " data-copy-label" else "", action.label, if (copy) "</button>" else "</a>" });
}

/// `/guides/start/` is also served as `/guides/start.md`; the home page as `/index.md`.
pub fn markdownPath(arena: std.mem.Allocator, href: []const u8) ![]const u8 {
    const path = std.mem.trim(u8, href, "/");
    return std.fmt.allocPrint(arena, "/{s}.md", .{if (path.len == 0) "index" else path});
}

/// `/changelog/` has its feed at `/changelog/rss.xml`.
pub fn feedPath(arena: std.mem.Allocator, href: []const u8) ![]const u8 {
    return std.fmt.allocPrint(arena, "{s}rss.xml", .{href});
}

fn sidebar(html: *std.ArrayList(u8), arena: std.mem.Allocator, cfg: config.Config, current: Page, path: *const switchers.Trail) !void {
    const v1 = cfg.theme_version == 1;
    const theme = themes.get(cfg.theme);
    try html.appendSlice(arena, "<nav class=\"sidebar\" id=\"sidebar-content\" data-layout-item=\"sidebar\" aria-label=\"Pages\">\n");
    if (!v1 and (theme.brand == .sidebar or theme.search == .sidebar or (theme.context == .sidebar and switchers.hasContext(path)))) {
        try html.appendSlice(arena, "<div class=\"side-top\">");
        if (theme.brand == .sidebar) {
            try html.appendSlice(arena, "<div class=\"side-brand\">");
            try brand(html, arena, cfg, current.href);
            if (theme.toggle == .sidebar_top) try themeToggle(html, arena, false);
            try html.appendSlice(arena, "</div>");
        }
        if (theme.search == .sidebar) try searchButton(html, arena, cfg);
        if (theme.context == .sidebar) try switchers.context(html, arena, path, current.href);
        try html.appendSlice(arena, "</div>\n");
    }
    try html.appendSlice(arena, "<div class=\"side-scroll\">\n");
    if (!v1) try switchers.dropdown(html, arena, path, current.href) else for (path.levels()) |level| {
        if (level.kind == .tabs) continue;
        try html.appendSlice(arena, "<div class=\"switcher\" data-layout-item=\"dropdown-switcher\">");
        for (level.items, 0..) |item, index| {
            if (item.hidden) continue;
            try html.print(arena, "<a class=\"division-link{s}\" href=\"", .{if (index == level.active) " is-active" else ""});
            try util.appendEscaped(html, arena, switchers.firstHref(item) orelse "/");
            try html.appendSlice(arena, "\">");
            if (item.icon) |icon| try writeIcon(html, arena, icon);
            try util.appendEscaped(html, arena, item.label);
            try html.appendSlice(arena, "</a>");
        }
        try html.appendSlice(arena, "</div>\n");
    }
    if (cfg.global_anchors.len > 0) {
        try html.appendSlice(arena, "<div class=\"global-anchors\" data-layout-item=\"global-anchors\" data-sidebar-section=\"anchors\">");
        try navList(html, arena, cfg.global_anchors, current.href, 0, v1);
        try html.appendSlice(arena, "</div>\n");
    }
    try html.appendSlice(arena, "<div data-sidebar-section=\"items\">");
    try navList(html, arena, path.rest, current.href, 0, v1);
    try html.appendSlice(arena, "</div>\n</div>\n");
    const foot_links = theme.links == .sidebar and cfg.navbar.len > 0;
    const foot_cta = theme.cta == .sidebar and cfg.navbar_primary != null;
    if (!v1 and (foot_links or foot_cta or theme.toggle == .sidebar_bottom)) {
        try html.appendSlice(arena, "<div class=\"side-foot\">");
        if (foot_links) try navbarLinks(html, arena, cfg, true);
        if (foot_cta) try primaryLink(html, arena, cfg);
        if (theme.toggle == .sidebar_bottom) try themeToggle(html, arena, false);
        try html.appendSlice(arena, "</div>\n");
    }
    try html.appendSlice(arena, "</nav>\n");
}

fn navList(html: *std.ArrayList(u8), arena: std.mem.Allocator, items: []const config.Nav, href: []const u8, depth: usize, v1: bool) !void {
    try html.appendSlice(arena, "<div class=\"nav-children\">");
    for (items) |item| {
        if (!shown(item)) continue;
        switch (item.kind) {
            .group => {
                // Top-level groups start open; `expanded` only governs nested ones.
                const open = depth == 0 or item.expanded or switchers.contains(item, href);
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
                if (!v1) {
                    try html.appendSlice(arena, "<span class=\"group-chevron\">");
                    try writeIcon(html, arena, "chevron-down");
                    try html.appendSlice(arena, "</span>");
                }
                try html.appendSlice(arena, "</summary>");
                try navList(html, arena, item.children, href, depth + 1, v1);
                try html.appendSlice(arena, "</details>");
            },
            .anchor, .link => {
                try html.appendSlice(arena, "<a class=\"nav-anchor\" data-layout-item=\"sidebar-anchor\" href=\"");
                try util.appendEscaped(html, arena, item.href orelse "#");
                try html.appendSlice(arena, "\">");
                if (item.icon) |icon| try writeIcon(html, arena, icon);
                try html.appendSlice(arena, "<span data-layout-item=\"sidebar-label\">");
                try util.appendEscaped(html, arena, item.label);
                try html.appendSlice(arena, "</span>");
                if (!v1) try externalMark(html, arena, item.href orelse "#");
                try html.appendSlice(arena, "</a>");
            },
            .page, .endpoint => {
                const target = item.href orelse "#";
                try html.appendSlice(arena, "<a class=\"nav-link");
                const active = util.eql(target, href);
                if (active) try html.appendSlice(arena, " is-active");
                try html.appendSlice(arena, if (active and !v1) "\" aria-current=\"page\" data-active-nav-item=\"true" else "");
                try html.appendSlice(arena, "\" data-layout-item=\"sidebar-item\" href=\"");
                try util.appendEscaped(html, arena, target);
                try html.appendSlice(arena, "\">");
                if (item.icon) |icon| try writeIcon(html, arena, icon);
                if (item.kind == .endpoint and v1) {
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
                    if (item.tag) |tag| if (!v1) {
                        try html.appendSlice(arena, if (util.eql(tag, "deprecated")) "<span class=\"nav-tag deprecated\">" else "<span class=\"nav-tag\">");
                        try util.appendEscaped(html, arena, tag);
                        try html.appendSlice(arena, "</span>");
                    };
                    if (item.endpoint_method) |method| {
                        const lower = try std.ascii.allocLowerString(arena, method);
                        try html.print(arena, "<span class=\"method method-{s}\">{s}</span>", .{ lower, if (util.eql(lower, "delete")) "DEL" else try std.ascii.allocUpperString(arena, method) });
                    }
                }
                try html.appendSlice(arena, "</a>");
            },
            else => {
                if (item.children.len > 0) try navList(html, arena, item.children, href, depth, v1);
            },
        }
    }
    try html.appendSlice(arena, "</div>");
}

/// A group whose pages are all hidden goes with them.
fn shown(item: config.Nav) bool {
    if (item.hidden) return false;
    if (item.kind != .group or item.children.len == 0 or item.href != null) return true;
    for (item.children) |child| if (shown(child)) return true;
    return false;
}

/// The arrow on rows that leave the site.
fn externalMark(html: *std.ArrayList(u8), arena: std.mem.Allocator, href: []const u8) !void {
    if (!util.starts(href, "https://") and !util.starts(href, "http://")) return;
    try html.appendSlice(arena, "<span class=\"ico external\" data-layout-item=\"sidebar-external-mark\">");
    try icons.write(html, arena, "arrow-up-right");
    try html.appendSlice(arena, "</span>");
}

fn topbar(html: *std.ArrayList(u8), arena: std.mem.Allocator, cfg: config.Config, current: Page, path: *const switchers.Trail) !void {
    const v1 = cfg.theme_version == 1;
    const tag = if (v1) "header" else "div";
    // Version 1 has a single arrangement, the same as the plainest theme.
    var theme = if (v1) themes.get("mint") else themes.get(cfg.theme);
    if (current.kind == .solo) theme = theme.withoutSidebar();
    const has_tabs = path.find(.tabs) != null;
    const links_below = theme.links == .tabs_row and has_tabs;
    const links_menu = theme.links == .menu;
    try html.print(arena, "<{s} class=\"topbar\" id=\"navbar\" data-layout-item=\"navbar\"><div class=\"navbar-row\"><div class=\"navbar-start\">", .{tag});
    if (v1) try menuButton(html, arena);
    try brand(html, arena, cfg, if (current.kind == .solo) "/" else current.href);
    if (!v1 and theme.context == .navbar) try switchers.context(html, arena, path, current.href);
    try html.appendSlice(arena, "</div>");
    if (theme.search == .center or theme.search == .start) try searchButton(html, arena, cfg);
    switch (theme.tabs) {
        .row => {},
        .inline_row, .center => if (has_tabs) try switchers.tabs(html, arena, path, current, v1, false) else try html.appendSlice(arena, "<span class=\"nav-gap\"></span>"),
        .menu => if (has_tabs) try switchers.tabs(html, arena, path, current, v1, true),
    }
    try html.appendSlice(arena, "<div class=\"navbar-end\">");
    if (theme.search == .end) try searchButton(html, arena, cfg);
    if (cfg.navbar.len > 0 and theme.links != .sidebar and !links_below and !links_menu) {
        try navbarLinks(html, arena, cfg, false);
        if (!v1) {
            // The script moves links that do not fit in here, or all of them when the theme wants that.
            try html.appendSlice(arena, "<details class=\"menu\" data-fold hidden><summary class=\"icon-btn\" data-layout-item=\"more-menu\" aria-label=\"More links\">");
            try writeIcon(html, arena, "ellipsis");
            try html.appendSlice(arena, "</summary><div class=\"menu-popup\" data-layout-item=\"more-menu-popup\" data-component-item=\"menu-popup\"></div></details>");
        }
    }
    if (cfg.navbar_primary != null and theme.cta == .navbar) try primaryLink(html, arena, cfg);
    if (!v1) try switchers.language(html, arena, path, current.href);
    if (links_menu) {
        try html.appendSlice(arena, "<details class=\"menu more\"><summary class=\"icon-btn\" data-layout-item=\"more-menu\" aria-label=\"More\">");
        try writeIcon(html, arena, "ellipsis");
        try html.appendSlice(arena, "</summary><div class=\"menu-popup\" data-layout-item=\"more-menu-popup\" data-component-item=\"menu-popup\">");
        if (cfg.navbar.len > 0) try navbarLinks(html, arena, cfg, true);
        try themeToggle(html, arena, false);
        try html.appendSlice(arena, "</div></details>");
    }
    if (theme.toggle == .navbar) try themeToggle(html, arena, v1);
    if (!v1) {
        try html.print(arena, "<button type=\"button\" class=\"icon-btn search-icon\" data-search-open{s} aria-label=\"Search\">", .{if (theme.search == .icon) " data-layout-item=\"search-entry\"" else ""});
        try writeIcon(html, arena, "search");
        try html.appendSlice(arena, "</button>");
        for ([_][]const u8{
            "<button type=\"button\" class=\"icon-btn mobile-nav-btn\" data-nav-panel=\"mobile-nav\" data-layout-item=\"mobile-nav-trigger\"",
            "<button type=\"button\" class=\"icon-btn phone-nav-btn\" data-nav-panel=\"phone-nav\" data-layout-item=\"phone-nav-trigger\"",
        }) |button| {
            try html.appendSlice(arena, button);
            try html.appendSlice(arena, " aria-label=\"Navigation\" aria-expanded=\"false\"><span class=\"nav-shut\">");
            try writeIcon(html, arena, "menu");
            try html.appendSlice(arena, "</span><span class=\"nav-close\">");
            try writeIcon(html, arena, "x");
            try html.appendSlice(arena, "</span></button>");
        }
    }
    try html.appendSlice(arena, "</div></div>");
    if (theme.tabs == .row and has_tabs) {
        if (links_below) try html.appendSlice(arena, "<div class=\"tabs-row\">");
        try switchers.tabs(html, arena, path, current, v1, false);
        if (links_below) {
            if (cfg.navbar.len > 0) try navbarLinks(html, arena, cfg, false);
            try html.appendSlice(arena, "</div>");
        }
    }
    try html.print(arena, "</{s}>\n", .{tag});
}

fn brand(html: *std.ArrayList(u8), arena: std.mem.Allocator, cfg: config.Config, href: []const u8) !void {
    try html.appendSlice(arena, "<a class=\"brand\" data-layout-item=\"logo\" href=\"");
    try util.appendEscaped(html, arena, cfg.logo_href orelse "/");
    try html.appendSlice(arena, "\">");
    try logo(html, arena, cfg);
    if (cfg.theme_version != 1 and themes.get(cfg.theme).prompt) {
        try html.appendSlice(arena, "<span class=\"shell-prompt\" aria-hidden=\"true\"><b>");
        try util.appendEscaped(html, arena, try util.slugify(arena, cfg.name));
        try html.appendSlice(arena, "</b>:");
        try util.appendEscaped(html, arena, href);
        try html.appendSlice(arena, "<i>$</i></span>");
    }
    try html.appendSlice(arena, "</a>");
}

fn searchButton(html: *std.ArrayList(u8), arena: std.mem.Allocator, cfg: config.Config) !void {
    const v1 = cfg.theme_version == 1;
    try html.appendSlice(arena, "<button type=\"button\" class=\"search-btn\" data-search-open data-layout-item=\"search-entry\"><span class=\"search-btn-label\"><span class=\"ico\" aria-hidden=\"true\"><svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\" width=\"14\" height=\"14\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2\" stroke-linecap=\"round\" stroke-linejoin=\"round\"><circle cx=\"11\" cy=\"11\" r=\"8\"/><path d=\"m21 21-4.3-4.3\"/></svg></span><span>");
    // Version 2 shortens the default prompt in the navbar.
    const prompt = searchPrompt(arena, cfg);
    try util.appendEscaped(html, arena, if (!v1 and util.eql(prompt, "Search...")) "Search" else prompt);
    try html.appendSlice(arena, if (v1) "</span></span><kbd>⌘K</kbd></button>" else "</span></span><kbd data-search-key>Ctrl + K</kbd></button>");
}

/// `mark` adds the arrow of links that leave the site.
fn navbarLinks(html: *std.ArrayList(u8), arena: std.mem.Allocator, cfg: config.Config, mark: bool) !void {
    try html.appendSlice(arena, "<nav class=\"nav-links\" data-layout-item=\"navbar-links\">");
    for (cfg.navbar) |link| {
        try html.appendSlice(arena, "<a href=\"");
        try util.appendEscaped(html, arena, link.href);
        try html.appendSlice(arena, "\">");
        if (link.icon) |icon| try writeIcon(html, arena, icon);
        try util.appendEscaped(html, arena, link.label);
        if (mark) try externalMark(html, arena, link.href);
        try html.appendSlice(arena, "</a>");
    }
    try html.appendSlice(arena, "</nav>");
}

fn primaryLink(html: *std.ArrayList(u8), arena: std.mem.Allocator, cfg: config.Config) !void {
    const cta = cfg.navbar_primary orelse return;
    try html.appendSlice(arena, "<a class=\"cta\" data-layout-item=\"navbar-primary\" href=\"");
    try util.appendEscaped(html, arena, cta.href);
    try html.appendSlice(arena, "\">");
    if (cta.icon) |icon| try writeIcon(html, arena, icon) else if (util.eql(cta.label, "GitHub")) try writeIcon(html, arena, "github");
    try util.appendEscaped(html, arena, cta.label);
    if (cfg.theme_version != 1) try externalMark(html, arena, cta.href);
    try html.appendSlice(arena, "</a>");
}

fn themeToggle(html: *std.ArrayList(u8), arena: std.mem.Allocator, v1: bool) !void {
    try html.appendSlice(arena, "<button type=\"button\" class=\"icon-btn\" data-theme-toggle data-layout-item=\"theme-toggle\" aria-label=\"Toggle theme\">");
    if (v1) {
        try html.appendSlice(arena, "<span class=\"only-light\">");
        try writeIcon(html, arena, "moon");
        try html.appendSlice(arena, "</span><span class=\"only-dark\">");
        try writeIcon(html, arena, "sun");
        try html.appendSlice(arena, "</span></button>");
    } else {
        try writeIcon(html, arena, "contrast");
        try html.appendSlice(arena, "</button>");
    }
}

fn menuButton(html: *std.ArrayList(u8), arena: std.mem.Allocator) !void {
    try html.appendSlice(arena, "<button type=\"button\" class=\"icon-btn menu-btn\" data-nav-toggle data-layout-item=\"mobile-nav-trigger\" aria-label=\"Open navigation\">");
    try writeIcon(html, arena, "menu");
    try html.appendSlice(arena, "</button>");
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

/// Frontmatter `related`: links picked by the author, after the text.
fn relatedPages(html: *std.ArrayList(u8), arena: std.mem.Allocator, current: Page) !void {
    if (current.related.len == 0) return;
    try html.appendSlice(arena, "<section class=\"related\" aria-labelledby=\"related-topics\"><h2 id=\"related-topics\">Related topics</h2><ul>");
    for (current.related) |item| {
        const leaves = util.starts(item.href, "http://") or util.starts(item.href, "https://");
        try html.appendSlice(arena, "<li><a href=\"");
        try util.appendEscaped(html, arena, item.href);
        try html.appendSlice(arena, if (leaves) "\" target=\"_blank\" rel=\"noreferrer\">" else "\">");
        try util.appendEscaped(html, arena, item.title);
        if (leaves) try writeIcon(html, arena, "arrow-up-right");
        try html.appendSlice(arena, "</a></li>");
    }
    try html.appendSlice(arena, "</ul></section>\n");
}

fn pager(html: *std.ArrayList(u8), arena: std.mem.Allocator, cfg: config.Config, current: Page, pages: []const Page) !void {
    const v1 = cfg.theme_version == 1;
    if (current.meta.hide_pagination or (current.prev == null and current.next == null)) return;
    try html.appendSlice(arena, "<nav class=\"pager\" id=\"pagination\" data-layout-item=\"pagination\" aria-label=\"Pagination\">");
    if (current.prev) |index| {
        const page = pages[index];
        try html.appendSlice(arena, "<a href=\"");
        try util.appendEscaped(html, arena, page.href);
        try html.appendSlice(arena, "\" data-layout-item=\"pagination-previous\">");
        if (v1) try html.appendSlice(arena, "<small>Previous</small>") else {
            try writeIcon(html, arena, "arrow-left");
            try html.appendSlice(arena, "<span class=\"sr-only\">Previous</span>");
        }
        try util.appendEscaped(html, arena, page.sidebar);
        try html.appendSlice(arena, "</a>");
    } else try html.appendSlice(arena, "<span></span>");
    if (current.next) |index| {
        const page = pages[index];
        try html.appendSlice(arena, "<a class=\"next\" href=\"");
        try util.appendEscaped(html, arena, page.href);
        try html.appendSlice(arena, "\" data-layout-item=\"pagination-next\">");
        try html.appendSlice(arena, if (v1) "<small>Next</small>" else "<span>Next ");
        try util.appendEscaped(html, arena, page.sidebar);
        if (!v1) {
            try html.appendSlice(arena, "</span>");
            try writeIcon(html, arena, "arrow-right");
        }
        try html.appendSlice(arena, "</a>");
    }
    try html.appendSlice(arena, "</nav>\n");
}

fn footerCols(html: *std.ArrayList(u8), arena: std.mem.Allocator, cfg: config.Config) !void {
    const v1 = cfg.theme_version == 1;
    if (v1 and cfg.footer.len == 0 and cfg.socials.len == 0) return;
    try html.appendSlice(arena, "<footer class=\"site-footer\" id=\"footer\" data-layout-item=\"footer\">");
    if (cfg.socials.len > 0) {
        try html.appendSlice(arena, "<div class=\"socials\" data-layout-item=\"footer-socials\">");
        for (cfg.socials) |social| {
            try html.appendSlice(arena, "<a href=\"");
            try util.appendEscaped(html, arena, social.href);
            try html.appendSlice(arena, "\" data-layout-item=\"footer-social\" aria-label=\"");
            try util.appendEscaped(html, arena, social.label);
            try html.appendSlice(arena, "\">");
            if (try icons.social(arena, social.label)) |icon| try writeIcon(html, arena, icon) else try util.appendEscaped(html, arena, social.label);
            try html.appendSlice(arena, "</a>");
        }
        try html.appendSlice(arena, "</div>");
    }
    if (cfg.footer.len > 0) try html.appendSlice(arena, "<div class=\"footer-cols\">");
    for (cfg.footer) |col| {
        try html.appendSlice(arena, "<div data-layout-item=\"footer-column\"><h4>");
        try util.appendEscaped(html, arena, col.header);
        try html.appendSlice(arena, "</h4>");
        for (col.links) |link| {
            try html.appendSlice(arena, "<a href=\"");
            try util.appendEscaped(html, arena, link.href);
            try html.appendSlice(arena, "\" data-layout-item=\"footer-link\">");
            try util.appendEscaped(html, arena, link.label);
            try html.appendSlice(arena, "</a>");
        }
        try html.appendSlice(arena, "</div>");
    }
    if (cfg.footer.len > 0) try html.appendSlice(arena, "</div>");
    if (!v1) try html.appendSlice(arena, "<span class=\"powered\" data-layout-item=\"powered-by\">Powered by OpenMint</span>");
    try html.appendSlice(arena, "</footer>");
}

fn tocNav(html: *std.ArrayList(u8), arena: std.mem.Allocator, current: Page) !void {
    try html.appendSlice(arena, "<aside class=\"toc\" id=\"table-of-contents-layout\" data-layout-item=\"right-rail\" data-rail=\"toc\"><div id=\"table-of-contents\" data-layout-item=\"table-of-contents\"><p data-layout-item=\"toc-title\">On this page</p>");
    try tocItems(html, arena, current);
    try html.appendSlice(arena, "</div></aside>\n");
}

fn tocItems(html: *std.ArrayList(u8), arena: std.mem.Allocator, current: Page) !void {
    for (current.headings) |heading| {
        if (heading.level < 2 or heading.level > 3) continue;
        try html.appendSlice(arena, "<a class=\"");
        try html.appendSlice(arena, if (heading.level == 3) "h3" else "h2");
        try html.appendSlice(arena, "\" data-layout-item=\"table-of-contents-item\" href=\"#");
        try util.appendEscaped(html, arena, heading.id);
        try html.appendSlice(arena, "\">");
        try util.appendEscaped(html, arena, try markdown.plainText(arena, heading.text));
        try html.appendSlice(arena, "</a>");
    }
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
    const v1 = cfg.theme_version == 1;
    try html.appendSlice(arena, "<link rel=\"preconnect\" href=\"https://fonts.googleapis.com\">\n<link rel=\"stylesheet\" href=\"https://fonts.googleapis.com/css2?");
    if (v1) try html.appendSlice(arena, "family=Inter:wght@400;500;600;700&") else for (themes.get(cfg.theme).fonts) |font| try html.print(arena, "family={s}&", .{font});
    try html.appendSlice(arena, if (v1) "family=JetBrains+Mono:wght@400;500" else "family=JetBrains+Mono:wght@400;500;600");
    if (cfg.serif and v1) try html.appendSlice(arena, "&family=Source+Serif+4:opsz,wght@8..60,500;8..60,650");
    if (cfg.font_body) |font| if (!util.eql(font, "Inter") or !v1) {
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
    try icons.write(html, arena, name);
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
    try std.testing.expect(std.mem.find(u8, html, "--primary-dark:91 33 182;") != null);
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
