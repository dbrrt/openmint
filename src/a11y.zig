//! `a11y`: missing alternative text and colours that are hard to read.
const std = @import("std");
const util = @import("util.zig");
const lint = @import("lint.zig");
const markdown = @import("markdown.zig");
const project_mod = @import("project.zig");

const Allocator = std.mem.Allocator;
const Project = project_mod.Project;
const Finding = lint.Finding;

/// WCAG 2.1 AA for text of normal size.
pub const min_contrast = 4.5;
/// Page backgrounds of `style.zig` for sites that set none.
const light_background = "#ffffff";
const dark_background = "#0e0e10";

pub fn altText(project: *const Project) ![]Finding {
    const arena = project.arena();
    var out: std.ArrayList(Finding) = .empty;
    for (project.sources) |*source| {
        const m = source.masked;
        var i: usize = 0;
        while (i < m.len) : (i += 1) {
            var what: []const u8 = "";
            if (util.starts(m[i..], "![")) {
                const end = std.mem.findScalarPos(u8, m, i, ']') orelse continue;
                // The unmasked text: code is a fine description.
                if (util.trim(source.text[i + 2 .. end]).len == 0) what = "image";
            } else if (m[i] == '<') {
                const tag = try markdown.parseOpenTag(arena, m[i..]) orelse continue;
                // An empty alt marks an image as decoration.
                if (util.eql(tag.name, "img") and markdown.attr(tag.attrs, "alt") == null) what = "image";
                if (util.eql(tag.name, "video") and markdown.attr(tag.attrs, "aria-label") == null and
                    markdown.attr(tag.attrs, "title") == null and markdown.attr(tag.attrs, "alt") == null) what = "video";
            }
            if (what.len == 0) continue;
            const at = source.at(i);
            try out.append(arena, .{
                .rule = "alt-text",
                .severity = .@"error",
                .file = source.path,
                .line = at.line,
                .column = at.column,
                .message = try std.fmt.allocPrint(arena, "{s} without a text alternative", .{what}),
            });
        }
    }
    return out.items;
}

pub const Contrast = struct {
    name: []const u8,
    color: []const u8,
    background: []const u8,
    ratio: f64,

    pub fn passes(self: Contrast) bool {
        return self.ratio >= min_contrast;
    }
};

/// The accent colours on the page background, light and dark.
pub fn contrasts(project: *const Project) ![]Contrast {
    const arena = project.arena();
    const cfg = project.site.config orelse return &.{};
    const light = background(arena, cfg, "background.color.light") orelse light_background;
    const dark = background(arena, cfg, "background.color.dark") orelse dark_background;
    var out: std.ArrayList(Contrast) = .empty;
    const pairs = [_][3][]const u8{
        .{ "colors.primary", cfg.primary, light },
        .{ "colors.light", cfg.primary_light, dark },
    };
    for (pairs) |pair| {
        const ratio = contrast(pair[1], pair[2]) orelse continue;
        try out.append(arena, .{ .name = pair[0], .color = pair[1], .background = pair[2], .ratio = ratio });
    }
    return out.items;
}

fn background(arena: Allocator, cfg: anytype, path: []const u8) ?[]const u8 {
    const value = cfg.get(arena, path) orelse return null;
    return if (value == .string) value.string else null;
}

pub fn contrast(a: []const u8, b: []const u8) ?f64 {
    const x = luminance(util.hexRgb(a) orelse return null);
    const y = luminance(util.hexRgb(b) orelse return null);
    return (@max(x, y) + 0.05) / (@min(x, y) + 0.05);
}

fn luminance(rgb: [3]u8) f64 {
    const weights = [3]f64{ 0.2126, 0.7152, 0.0722 };
    var sum: f64 = 0;
    for (rgb, weights) |c, weight| {
        const v = @as(f64, @floatFromInt(c)) / 255.0;
        sum += weight * (if (v <= 0.03928) v / 12.92 else std.math.pow(f64, (v + 0.055) / 1.055, 2.4));
    }
    return sum;
}

test "contrast ratios" {
    try std.testing.expectApproxEqAbs(21.0, contrast("#000000", "#ffffff").?, 0.01);
    try std.testing.expectApproxEqAbs(4.54, contrast("#767676", "#ffffff").?, 0.01);
}

test "alternative text" {
    var fixture = try lint.Fixture.init(&.{.{ "index.mdx", "![](/a.png)\n![ok](/a.png)\n<img src=\"/a.png\" />\n<img src=\"/a.png\" alt=\"\" />\n<video src=\"/a.mp4\"></video>\n`![](x)`\n" }});
    defer fixture.deinit();
    var project = try fixture.load();
    defer project.deinit();
    const found = try altText(&project);
    try std.testing.expectEqual(3, found.len);
    try std.testing.expectEqual(1, found[0].line);
    try std.testing.expectEqual(3, found[1].line);
    try std.testing.expectEqual(5, found[2].line);
}
