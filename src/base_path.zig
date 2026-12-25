//! Sites are built for the root of a host. This moves one into a folder, such as
//! `/docs`: addresses that start with `/` get the folder in front, and the
//! site's script is told where it is.
const std = @import("std");
const util = @import("util.zig");
const exporter = @import("export.zig");
const pipeline = @import("pipeline.zig");

const Allocator = std.mem.Allocator;

pub const rule = "--base-path is a folder such as /docs or /product/docs, with letters, digits, - and _";

/// `/docs` for `docs`, `/docs` or `/docs/`, and nothing for the root. Null when
/// `text` is not a folder.
pub fn parse(arena: Allocator, text: []const u8) !?[]const u8 {
    const path = std.mem.trim(u8, text, "/");
    if (path.len == 0) return "";
    var segments = std.mem.splitScalar(u8, path, '/');
    while (segments.next()) |segment| {
        if (segment.len == 0) return null;
        for (segment) |c| if (!std.ascii.isAlphanumeric(c) and c != '-' and c != '_') return null;
    }
    return try std.fmt.allocPrint(arena, "/{s}", .{path});
}

/// Moves every page, stylesheet and Markdown file of a built site. `search.json`
/// stays as it is, because the script adds the folder to its addresses.
pub fn move(site: *pipeline.Site, base: []const u8) !void {
    if (base.len == 0) return;
    const arena = site.arena_impl.allocator();
    var files = site.files.iterator();
    while (files.next()) |file| {
        const name = file.key_ptr.*;
        const text = file.value_ptr.*;
        if (std.mem.endsWith(u8, name, ".html")) file.value_ptr.* = try moveHtml(arena, text, base);
        if (std.mem.endsWith(u8, name, ".css")) file.value_ptr.* = try moveCss(arena, text, base);
        if (std.mem.endsWith(u8, name, ".md") or util.eql(std.fs.path.basename(name), "llms.txt") or util.eql(std.fs.path.basename(name), "llms-full.txt")) {
            file.value_ptr.* = try exporter.linkPages(arena, text, Links{ .arena = arena, .base = base });
        }
    }
}

const Links = struct {
    arena: Allocator,
    base: []const u8,

    pub fn markdownFor(self: Links, path: []const u8) !?[]const u8 {
        if (util.starts(path, "//")) return null;
        return try std.mem.concat(self.arena, u8, &.{ self.base, path });
    }
};

pub fn moveHtml(arena: Allocator, html: []const u8, base: []const u8) ![]const u8 {
    const moved = try prefix(arena, html, &.{ " href=\"/", " src=\"/", " srcset=\"/", " poster=\"/", " data-markdown=\"/", " content=\"0;url=/", " content=\"0; url=/" }, base);
    const at = std.mem.find(u8, moved, "<html ") orelse return moved;
    const cut = at + "<html ".len;
    return std.fmt.allocPrint(arena, "{s}data-base=\"{s}\" {s}", .{ moved[0..cut], base, moved[cut..] });
}

pub fn moveCss(arena: Allocator, css: []const u8, base: []const u8) ![]const u8 {
    return prefix(arena, css, &.{ "url(/", "url(\"/", "url('/" }, base);
}

/// Puts `base` before the slash that ends each marker. `//host` stays as it is.
fn prefix(arena: Allocator, text: []const u8, markers: []const []const u8, base: []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    var from: usize = 0;
    var i: usize = 0;
    while (i < text.len) : (i += 1) {
        if (text[i] != ' ' and text[i] != 'u') continue;
        for (markers) |marker| {
            if (!util.starts(text[i..], marker)) continue;
            const slash = i + marker.len - 1;
            if (slash + 1 < text.len and text[slash + 1] == '/') break;
            try out.appendSlice(arena, text[from..slash]);
            try out.appendSlice(arena, base);
            from = slash;
            i = slash;
            break;
        }
    }
    try out.appendSlice(arena, text[from..]);
    return out.items;
}

const t = std.testing;

test "folders that are accepted" {
    var arena_state = std.heap.ArenaAllocator.init(t.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    for ([_][2][]const u8{ .{ "", "" }, .{ "/", "" }, .{ "docs", "/docs" }, .{ "/docs/", "/docs" }, .{ "/my_app/docs-2", "/my_app/docs-2" } }) |case| {
        try t.expectEqualStrings(case[1], (try parse(arena, case[0])).?);
    }
    for ([_][]const u8{ "/a//b", "../x", "/a b", "https://e.test/docs", "/a\"b" }) |bad| try t.expect(try parse(arena, bad) == null);
}

test "a site in a folder" {
    var fixture = try @import("visibility_test.zig").Fixture.init(&.{
        .{
            "docs.json",
            \\{"name":"T","theme":"mint","colors":{"primary":"#0D9373"},"navigation":{"pages":["index","next"]},"redirects":[{"source":"/old","destination":"/next"}]}
        },
        .{ "index.mdx", "---\ntitle: A\n---\n[Next](/next#x) [Out](https://e.test/next) `[code](/next)`\n\n![P](/p.png)\n" },
        .{ "next.mdx", "---\ntitle: B\n---\nText.\n" },
        .{ "own.css", "a { background: url(/p.png) url(//e.test/p.png); }" },
        .{ "p.png", "png" },
    });
    defer fixture.deinit();
    const search = fixture.site.files.get("search.json").?;
    try move(fixture.site, "/docs");
    for ([_][]const u8{ "data-base=\"/docs\"", "href=\"/docs/next/#x\"", "href=\"https://e.test/next\"", "src=\"/docs/p.png\"", "href=\"/docs/assets/site.css", "src=\"/docs/assets/site.js" }) |needle| {
        try fixture.expect("index.html", needle, true);
    }
    try fixture.expect("index.html", "href=\"/next", false);
    try fixture.expect("old/index.html", "url=/docs/next", true);
    try fixture.expect("404.html", "href=\"/docs/assets/site.css", true);
    try fixture.expect("own.css", "url(/docs/p.png) url(//e.test/p.png)", true);
    try fixture.expect("index.md", "[Next](/docs/next.md#x) [Out](https://e.test/next) `[code](/next)`", true);
    try fixture.expect("llms.txt", "](/docs/next.md)", true);
    try t.expectEqualStrings(search, fixture.site.files.get("search.json").?);
}
