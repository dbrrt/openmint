const std = @import("std");

pub const Allocator = std.mem.Allocator;

pub fn eql(a: []const u8, b: []const u8) bool {
    return std.mem.eql(u8, a, b);
}

pub fn eqlIgnore(a: []const u8, b: []const u8) bool {
    return std.ascii.eqlIgnoreCase(a, b);
}

pub fn starts(s: []const u8, prefix: []const u8) bool {
    return std.mem.startsWith(u8, s, prefix);
}

pub fn ends(s: []const u8, suffix: []const u8) bool {
    return std.mem.endsWith(u8, s, suffix);
}

pub fn trim(s: []const u8) []const u8 {
    return std.mem.trim(u8, s, " \t\r\n");
}

pub fn appendEscaped(buf: *std.ArrayList(u8), gpa: Allocator, s: []const u8) Allocator.Error!void {
    for (s) |c| switch (c) {
        '&' => try buf.appendSlice(gpa, "&amp;"),
        '<' => try buf.appendSlice(gpa, "&lt;"),
        '>' => try buf.appendSlice(gpa, "&gt;"),
        '"' => try buf.appendSlice(gpa, "&quot;"),
        '\'' => try buf.appendSlice(gpa, "&#39;"),
        else => try buf.append(gpa, c),
    };
}

pub fn escape(gpa: Allocator, s: []const u8) Allocator.Error![]u8 {
    var buf: std.ArrayList(u8) = .empty;
    try appendEscaped(&buf, gpa, s);
    return buf.toOwnedSlice(gpa);
}

/// Lowercase slug. Non-alphanumeric runs become a single hyphen.
pub fn slugify(gpa: Allocator, s: []const u8) Allocator.Error![]u8 {
    var buf: std.ArrayList(u8) = .empty;
    var dash = false;
    for (s) |c| {
        if (std.ascii.isAlphanumeric(c)) {
            if (std.ascii.isUpper(c) and buf.items.len > 0 and !dash and std.ascii.isLower(buf.items[buf.items.len - 1])) {
                try buf.append(gpa, '-');
            }
            try buf.append(gpa, std.ascii.toLower(c));
            dash = false;
        } else if (!dash and buf.items.len != 0) {
            try buf.append(gpa, '-');
            dash = true;
        }
    }
    if (buf.items.len > 0 and buf.items[buf.items.len - 1] == '-') buf.items.len -= 1;
    if (buf.items.len == 0) try buf.appendSlice(gpa, "section");
    return buf.toOwnedSlice(gpa);
}

/// Heading anchors never split on capitals: "FAQ" is `faq`, not `f-a-q`.
pub fn headingSlug(gpa: Allocator, s: []const u8) Allocator.Error![]u8 {
    const lower = try std.ascii.allocLowerString(gpa, s);
    defer gpa.free(lower);
    return slugify(gpa, lower);
}

pub fn join(gpa: Allocator, parts: []const []const u8) Allocator.Error![]u8 {
    return std.fs.path.join(gpa, parts);
}

pub fn readAll(io: std.Io, gpa: Allocator, path: []const u8) ![]u8 {
    return std.Io.Dir.cwd().readFileAlloc(io, path, gpa, .limited(32 * 1024 * 1024));
}

pub fn writeAll(io: std.Io, path: []const u8, data: []const u8) !void {
    if (std.fs.path.dirname(path)) |dir| {
        if (dir.len > 0) try std.Io.Dir.cwd().createDirPath(io, dir);
    }
    try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = path, .data = data });
}

pub fn exists(io: std.Io, path: []const u8) bool {
    std.Io.Dir.cwd().access(io, path, .{}) catch return false;
    return true;
}

pub fn mtimeNs(io: std.Io, path: []const u8) !i96 {
    const st = try std.Io.Dir.cwd().statFile(io, path, .{});
    return st.mtime.nanoseconds;
}

pub fn contentType(path: []const u8) []const u8 {
    const ext = std.fs.path.extension(path);
    if (eql(ext, ".html")) return "text/html; charset=utf-8";
    if (eql(ext, ".css")) return "text/css; charset=utf-8";
    if (eql(ext, ".js")) return "text/javascript; charset=utf-8";
    if (eql(ext, ".json")) return "application/json; charset=utf-8";
    if (eql(ext, ".svg")) return "image/svg+xml";
    if (eql(ext, ".png")) return "image/png";
    if (eql(ext, ".jpg") or eql(ext, ".jpeg")) return "image/jpeg";
    if (eql(ext, ".gif")) return "image/gif";
    if (eql(ext, ".webp")) return "image/webp";
    if (eql(ext, ".ico")) return "image/x-icon";
    if (eql(ext, ".pdf")) return "application/pdf";
    if (eql(ext, ".txt") or eql(ext, ".md")) return "text/plain; charset=utf-8";
    if (eql(ext, ".xml")) return "application/xml; charset=utf-8";
    if (eql(ext, ".woff2")) return "font/woff2";
    if (eql(ext, ".woff")) return "font/woff";
    if (eql(ext, ".ttf")) return "font/ttf";
    if (eql(ext, ".otf")) return "font/otf";
    if (eql(ext, ".mp4")) return "video/mp4";
    if (eql(ext, ".webm")) return "video/webm";
    return "application/octet-stream";
}

pub fn isAssetExt(path: []const u8) bool {
    const ext = std.fs.path.extension(path);
    const known = [_][]const u8{
        ".png", ".jpg", ".jpeg", ".gif",  ".webp",  ".svg", ".ico", ".pdf",
        ".txt", ".mp4", ".webm", ".woff", ".woff2", ".ttf", ".otf", ".css",
        ".js",  ".map", ".json", ".yml",  ".yaml",  ".xml", ".csv",
    };
    for (known) |k| if (eqlIgnore(ext, k)) return true;
    return false;
}

pub fn jsonObject(v: std.json.Value) ?std.json.ObjectMap {
    return switch (v) {
        .object => |o| o,
        else => null,
    };
}

pub fn jsonArray(v: std.json.Value) ?[]std.json.Value {
    return switch (v) {
        .array => |a| a.items,
        else => null,
    };
}

pub fn jsonGet(v: std.json.Value, key: []const u8) ?std.json.Value {
    const obj = jsonObject(v) orelse return null;
    return obj.get(key);
}

pub fn jsonString(v: std.json.Value, key: []const u8) ?[]const u8 {
    const child = jsonGet(v, key) orelse return null;
    return switch (child) {
        .string => |s| s,
        else => null,
    };
}

pub fn jsonBool(v: std.json.Value, key: []const u8) ?bool {
    const child = jsonGet(v, key) orelse return null;
    return switch (child) {
        .bool => |b| b,
        else => null,
    };
}

/// Icon fields are a string or `{ "name": "book" }`.
pub fn jsonIcon(v: std.json.Value) ?[]const u8 {
    return switch (v) {
        .string => |s| s,
        .object => jsonString(v, "name"),
        else => null,
    };
}

pub fn percentDecode(gpa: Allocator, s: []const u8) Allocator.Error![]u8 {
    var buf: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    while (i < s.len) {
        if (s[i] == '%' and i + 2 < s.len) {
            const h = std.fmt.parseInt(u8, s[i + 1 .. i + 3], 16) catch {
                try buf.append(gpa, s[i]);
                i += 1;
                continue;
            };
            try buf.append(gpa, h);
            i += 3;
        } else if (s[i] == '+') {
            try buf.append(gpa, ' ');
            i += 1;
        } else {
            try buf.append(gpa, s[i]);
            i += 1;
        }
    }
    return buf.toOwnedSlice(gpa);
}

/// Collapse `.` and `..` in a URL path. Always starts with `/` when `abs` is true.
pub fn normalizeUrl(gpa: Allocator, path: []const u8) Allocator.Error![]u8 {
    var parts: std.ArrayList([]const u8) = .empty;
    defer parts.deinit(gpa);
    var it = std.mem.splitScalar(u8, path, '/');
    while (it.next()) |part| {
        if (part.len == 0 or eql(part, ".")) continue;
        if (eql(part, "..")) {
            if (parts.items.len > 0) _ = parts.pop();
            continue;
        }
        try parts.append(gpa, part);
    }
    var buf: std.ArrayList(u8) = .empty;
    try buf.append(gpa, '/');
    for (parts.items, 0..) |part, i| {
        if (i != 0) try buf.append(gpa, '/');
        try buf.appendSlice(gpa, part);
    }
    return buf.toOwnedSlice(gpa);
}

pub fn stripExt(path: []const u8) []const u8 {
    if (ends(path, ".mdx")) return path[0 .. path.len - 4];
    if (ends(path, ".md")) return path[0 .. path.len - 3];
    return path;
}

/// `#rgb` or `#rrggbb` as three bytes.
pub fn hexRgb(text: []const u8) ?[3]u8 {
    if (text.len == 0 or text[0] != '#') return null;
    const digits = text[1..];
    if (digits.len != 3 and digits.len != 6) return null;
    var out: [3]u8 = undefined;
    const step = digits.len / 3;
    for (&out, 0..) |*channel, i| {
        const value = std.fmt.parseInt(u8, digits[i * step ..][0..step], 16) catch return null;
        channel.* = if (step == 1) value * 17 else value;
    }
    return out;
}

pub fn themeAccent(theme: []const u8) struct { primary: []const u8, light: []const u8, radius: []const u8, serif: bool } {
    if (eql(theme, "maple")) return .{ .primary = "#C2410C", .light = "#FB923C", .radius = "18px", .serif = true };
    if (eql(theme, "palm")) return .{ .primary = "#0F766E", .light = "#2DD4BF", .radius = "14px", .serif = false };
    if (eql(theme, "willow")) return .{ .primary = "#4F46E5", .light = "#A5B4FC", .radius = "10px", .serif = false };
    if (eql(theme, "linden")) return .{ .primary = "#4D7C0F", .light = "#A3E635", .radius = "16px", .serif = false };
    if (eql(theme, "almond")) return .{ .primary = "#B45309", .light = "#FBBF24", .radius = "16px", .serif = true };
    if (eql(theme, "aspen")) return .{ .primary = "#0369A1", .light = "#38BDF8", .radius = "6px", .serif = false };
    if (eql(theme, "sequoia")) return .{ .primary = "#B91C1C", .light = "#F87171", .radius = "8px", .serif = false };
    if (eql(theme, "luma")) return .{ .primary = "#18181B", .light = "#A1A1AA", .radius = "4px", .serif = false };
    return .{ .primary = "#0D9373", .light = "#3EE0A0", .radius = "12px", .serif = false };
}

pub fn formatDate(gpa: Allocator, ns: i96) Allocator.Error![]u8 {
    if (ns < 0) return gpa.dupe(u8, "");
    const secs: u64 = @intCast(@divTrunc(ns, 1_000_000_000));
    const epoch = std.time.epoch.EpochSeconds{ .secs = secs };
    const yd = epoch.getEpochDay().calculateYearDay();
    const md = yd.calculateMonthDay();
    return std.fmt.allocPrint(gpa, "{d:0>4}-{d:0>2}-{d:0>2}", .{ yd.year, md.month.numeric(), md.day_index + 1 });
}

test "slugify and escape" {
    const gpa = std.testing.allocator;
    const s = try slugify(gpa, "Get Widgets!");
    defer gpa.free(s);
    try std.testing.expectEqualStrings("get-widgets", s);
    const h = try headingSlug(gpa, "FAQ about OpenMint");
    defer gpa.free(h);
    try std.testing.expectEqualStrings("faq-about-openmint", h);
    const e = try escape(gpa, "AT&T <docs>");
    defer gpa.free(e);
    try std.testing.expectEqualStrings("AT&amp;T &lt;docs&gt;", e);
}
