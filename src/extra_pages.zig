//! Pages the generator adds itself: the 404 page and the search results page.
const std = @import("std");
const util = @import("util.zig");
const config = @import("config.zig");
const document = @import("document.zig");
const markdown = @import("markdown.zig");

/// `errors.404` sets the title and text; without them the page suggests others.
pub fn missing(arena: std.mem.Allocator, cfg: config.Config, pages: []const document.Page) !document.Page {
    const title = text(cfg.get(arena, "errors.404.title")) orelse "Page not found";
    const description = text(cfg.get(arena, "errors.404.description"));
    const redirect = if (cfg.get(arena, "errors.404.redirect")) |value| value == .bool and value.bool else false;
    var page = document.Page{
        .href = "/404.html",
        .out_path = "404.html",
        .title = title,
        .sidebar = title,
        .description = "That page is not in this site.",
        .group = "",
        .html = "<p>That page is not in this site.</p>\n<p><a href=\"/\">Go home</a></p>\n",
        .headings = &.{},
        .plain = title,
        .in_nav = false,
        .noindex = true,
        .redirect_home = redirect,
    };
    if (cfg.theme_version == 1) {
        if (description) |body| page.html = (try markdown.render(arena, body, .{})).html;
        return page;
    }
    var html: std.ArrayList(u8) = .empty;
    try html.appendSlice(arena, "<div class=\"not-found\" data-layout-item=\"not-found\"><span class=\"not-found-code\">404</span><h1>");
    try util.appendEscaped(&html, arena, title);
    try html.appendSlice(arena, "</h1><div class=\"not-found-text\">");
    try html.appendSlice(arena, if (description) |body| (try markdown.render(arena, body, .{})).html else "<p>The address may be out of date. Try one of these pages.</p>");
    try html.appendSlice(arena, "</div><ul data-layout-item=\"not-found-suggestions\" aria-label=\"Suggested pages\">");
    // The script replaces these with the closest matches for the address.
    var shown: usize = 0;
    for (pages) |item| {
        if (!item.in_nav or item.noindex) continue;
        if (shown == 3) break;
        shown += 1;
        try html.appendSlice(arena, "<li><a href=\"");
        try util.appendEscaped(&html, arena, item.href);
        try html.appendSlice(arena, "\">");
        if (item.crumb.len > 0) {
            try util.appendEscaped(&html, arena, try std.mem.replaceOwned(u8, arena, item.crumb, " › ", " / "));
            try html.appendSlice(arena, " / ");
        }
        try util.appendEscaped(&html, arena, item.title);
        try html.appendSlice(arena, "</a></li>");
    }
    try html.appendSlice(arena, "</ul><p class=\"not-found-actions\"><a class=\"btn btn-strong\" href=\"/\">Home</a><a class=\"btn\" data-search-words href=\"/search/\" hidden></a></p></div>\n");
    page.html = html.items;
    page.kind = .solo;
    return page;
}

/// `/search?q=`: the script fills in the filters and the results.
pub fn search(arena: std.mem.Allocator) !document.Page {
    _ = arena;
    return .{
        .href = "/search/",
        .out_path = "search/index.html",
        .title = "Search",
        .sidebar = "Search",
        .description = "",
        .group = "",
        .html =
        \\<div class="search-page" data-layout-item="search-page"><h1>Search</h1>
        \\<form role="search" action="/search/"><input type="search" name="q" aria-label="Search" autocomplete="off"></form>
        \\<div class="search-filters"></div><p class="search-count" role="status"></p><div class="search-list"></div><nav class="search-pages" aria-label="Result pages"></nav>
        \\<noscript><p>Search needs JavaScript.</p></noscript></div>
        \\
        ,
        .headings = &.{},
        .plain = "",
        .in_nav = false,
        .noindex = true,
        .kind = .solo,
    };
}

fn text(value: ?std.json.Value) ?[]const u8 {
    const v = value orelse return null;
    return if (v == .string and v.string.len > 0) v.string else null;
}
