//! The RSS feed of a changelog page, served at the page address plus `rss.xml`.
const std = @import("std");
const util = @import("util.zig");
const markdown = @import("markdown.zig");

const Error = std.mem.Allocator.Error;

pub const Channel = struct {
    title: []const u8,
    description: []const u8,
    copyright: []const u8,
    /// Public address of the site without a trailing slash. Empty when unknown.
    base: []const u8,
    /// Address of the changelog page, such as `/changelog/`.
    href: []const u8,
};

pub fn write(alloc: std.mem.Allocator, channel: Channel, entries: []const markdown.FeedEntry) Error![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    try out.appendSlice(alloc, "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<rss xmlns:atom=\"http://www.w3.org/2005/Atom\" version=\"2.0\">\n<channel>\n");
    try cdata(&out, alloc, "title", channel.title);
    try cdata(&out, alloc, "description", if (channel.description.len > 0) channel.description else channel.title);
    try out.appendSlice(alloc, "<link>");
    try util.appendEscaped(&out, alloc, channel.base);
    try util.appendEscaped(&out, alloc, channel.href);
    try out.appendSlice(alloc, "</link>\n<generator>OpenMint</generator>\n");
    // The newest entry dates the feed, so building twice gives the same file.
    var newest: ?Date = null;
    for (entries) |entry| if (parseDate(entry.date)) |date| {
        if (newest == null or date.order() > newest.?.order()) newest = date;
    };
    if (newest) |date| try out.print(alloc, "<lastBuildDate>{s}</lastBuildDate>\n", .{try date.rfc822(alloc)});
    if (channel.base.len > 0) {
        try out.appendSlice(alloc, "<atom:link href=\"");
        try util.appendEscaped(&out, alloc, channel.base);
        try util.appendEscaped(&out, alloc, channel.href);
        try out.appendSlice(alloc, "rss.xml\" rel=\"self\" type=\"application/rss+xml\"/>\n");
    }
    try cdata(&out, alloc, "copyright", channel.copyright);
    for (entries) |entry| {
        try out.appendSlice(alloc, "<item>\n");
        try cdata(&out, alloc, "title", entry.title);
        if (entry.description.len > 0) try cdata(&out, alloc, "description", entry.description);
        for ([_][]const u8{ "link", "guid" }) |tag| {
            // Without the site address the link is relative and names nothing outside the site.
            const attribute = if (tag[0] == 'l') "" else if (channel.base.len > 0) " isPermaLink=\"true\"" else " isPermaLink=\"false\"";
            try out.print(alloc, "<{s}{s}>", .{ tag, attribute });
            try util.appendEscaped(&out, alloc, channel.base);
            try util.appendEscaped(&out, alloc, channel.href);
            try out.append(alloc, '#');
            try util.appendEscaped(&out, alloc, entry.id);
            try out.print(alloc, "</{s}>\n", .{tag});
        }
        if (parseDate(entry.date)) |date| try out.print(alloc, "<pubDate>{s}</pubDate>\n", .{try date.rfc822(alloc)});
        try out.appendSlice(alloc, "</item>\n");
    }
    try out.appendSlice(alloc, "</channel>\n</rss>\n");
    return out.items;
}

fn cdata(out: *std.ArrayList(u8), alloc: std.mem.Allocator, tag: []const u8, text: []const u8) Error!void {
    try out.print(alloc, "<{s}><![CDATA[", .{tag});
    // `]]>` would end the section, so it is split over two.
    var rest = text;
    while (std.mem.find(u8, rest, "]]>")) |at| {
        try out.appendSlice(alloc, rest[0 .. at + 2]);
        try out.appendSlice(alloc, "]]><![CDATA[");
        rest = rest[at + 2 ..];
    }
    try out.appendSlice(alloc, rest);
    try out.print(alloc, "]]></{s}>\n", .{tag});
}

pub const Date = struct {
    year: u16,
    month: u8,
    day: u8,

    fn order(self: Date) u32 {
        return @as(u32, self.year) * 10000 + @as(u32, self.month) * 100 + self.day;
    }

    fn rfc822(self: Date, alloc: std.mem.Allocator) Error![]const u8 {
        const months = [_][]const u8{ "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" };
        const days = [_][]const u8{ "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" };
        // Sakamoto's method: January and February count with the year before.
        const shift = [_]u32{ 0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4 };
        const y: u32 = if (self.month < 3) self.year - 1 else self.year;
        const weekday = (y + y / 4 - y / 100 + y / 400 + shift[self.month - 1] + self.day) % 7;
        return std.fmt.allocPrint(alloc, "{s}, {d:0>2} {s} {d} 00:00:00 GMT", .{ days[weekday], self.day, months[self.month - 1], self.year });
    }
};

/// `2026-06-23` or `2026-06`, with anything after the date ignored.
pub fn parseDate(text: []const u8) ?Date {
    if (text.len < 7 or text[4] != '-') return null;
    const year = std.fmt.parseInt(u16, text[0..4], 10) catch return null;
    const month = std.fmt.parseInt(u8, text[5..7], 10) catch return null;
    if (year < 1 or month < 1 or month > 12) return null;
    var day: u8 = 1;
    if (text.len >= 10 and text[7] == '-') {
        day = std.fmt.parseInt(u8, text[8..10], 10) catch return null;
        const longest = std.time.epoch.getDaysInMonth(year, @enumFromInt(month));
        if (day < 1 or day > longest) return null;
    } else if (text.len != 7) return null;
    return .{ .year = year, .month = month, .day = day };
}

test "feed" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const xml = try write(arena, .{ .title = "News", .description = "", .copyright = "T", .base = "https://e.test", .href = "/changelog/" }, &.{
        .{ .id = "june-2025", .title = "a ]]> b", .description = "Text", .date = "2025-06-23" },
        .{ .id = "x", .title = "Undated", .description = "", .date = "soon" },
    });
    for ([_][]const u8{
        "<pubDate>Mon, 23 Jun 2025 00:00:00 GMT</pubDate>",                      "<lastBuildDate>Mon, 23 Jun 2025",
        "<guid isPermaLink=\"true\">https://e.test/changelog/#june-2025</guid>", "<![CDATA[a ]]]]><![CDATA[> b]]>",
        "<atom:link href=\"https://e.test/changelog/rss.xml\" rel=\"self\"",
    }) |part| if (std.mem.find(u8, xml, part) == null) {
        std.debug.print("missing {s} in\n{s}\n", .{ part, xml });
        return error.TestExpectedEqual;
    };
    try std.testing.expectEqual(@as(usize, 1), std.mem.count(u8, xml, "<pubDate>"));
    try std.testing.expect(parseDate("2026-02-30") == null);
}
