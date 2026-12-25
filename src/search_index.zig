//! `search.json`: one entry per page and per section heading. `site.js` ranks
//! them, so the keys here and there belong together.
const std = @import("std");
const util = @import("util.zig");
const document = @import("document.zig");

const Entry = struct {
    /// Title, or the text of the heading.
    t: []const u8,
    h: []const u8,
    d: []const u8,
    /// Where the page sits, for the line under the title.
    g: []const u8,
    k: enum { page, heading },
    /// Text of the page.
    x: ?[]const u8 = null,
    /// Frontmatter `keywords`.
    w: ?[]const u8 = null,
    /// Frontmatter or group `boost`, when it is not 1.
    b: ?f64 = null,
    product: ?[]const u8 = null,
    version: ?[]const u8 = null,
    tab: ?[]const u8 = null,
    language: ?[]const u8 = null,
};

/// Readers download the whole index, so long pages are searched by their start.
const text_limit = 6000;

pub fn write(arena: std.mem.Allocator, pages: []const document.Page) ![]u8 {
    var out: std.ArrayList(Entry) = .empty;
    for (pages) |page| {
        if (!page.searched) continue;
        const plain = try flatten(arena, page.plain);
        var entry = Entry{
            .t = page.title,
            .h = page.href,
            .d = if (page.description.len > 0) page.description else clip(plain, 180),
            .g = page.crumb,
            .k = .page,
            .x = some(clip(plain, text_limit)),
            .w = some(page.keywords),
            .b = if (page.boost == 1) null else page.boost,
            .product = some(page.place.product),
            .version = some(page.place.version),
            .tab = some(page.place.tab),
            .language = some(page.place.language),
        };
        try out.append(arena, entry);
        entry.x = null;
        entry.w = null;
        entry.d = page.title;
        entry.k = .heading;
        for (page.headings) |heading| if (heading.level == 2 or heading.level == 3) {
            entry.t = heading.text;
            entry.h = try std.fmt.allocPrint(arena, "{s}#{s}", .{ page.href, heading.id });
            entry.g = try std.fmt.allocPrint(arena, "{s} › {s}", .{ page.title, heading.text });
            try out.append(arena, entry);
        };
    }
    return std.json.Stringify.valueAlloc(arena, out.items, .{ .emit_null_optional_fields = false });
}

fn some(text: []const u8) ?[]const u8 {
    return if (text.len > 0) text else null;
}

/// One line, without repeated spaces.
fn flatten(arena: std.mem.Allocator, text: []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    var words = std.mem.tokenizeAny(u8, text, " \t\r\n");
    while (words.next()) |word| {
        if (out.items.len > 0) try out.append(arena, ' ');
        try out.appendSlice(arena, word);
    }
    return out.items;
}

/// At most `limit` bytes, without cutting a character in two.
pub fn clip(text: []const u8, limit: usize) []const u8 {
    if (text.len <= limit) return text;
    var end = limit;
    while (end > 0 and text[end] & 0xC0 == 0x80) end -= 1;
    return text[0..end];
}

test "clipping keeps characters whole" {
    try std.testing.expectEqualStrings("a", clip("aé", 2));
    try std.testing.expectEqualStrings("aé", clip("aéb", 3));
}
