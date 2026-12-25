//! Files that tell crawlers and AI tools what the site holds: `llms.txt`,
//! `llms-full.txt`, `sitemap.xml`, `robots.txt` and the skills indexes.
const std = @import("std");
const util = @import("util.zig");
const config = @import("config.zig");
const document = @import("document.zig");
const frontmatter = @import("frontmatter.zig");
const clip = @import("search_index.zig").clip;

const Allocator = std.mem.Allocator;
const Text = std.ArrayList(u8);

/// The index: one line per listed page of the default language and version.
pub fn llms(arena: Allocator, cfg: config.Config, pages: []const document.Page) ![]const u8 {
    const base = cfg.address(arena);
    var out: Text = .empty;
    try heading(&out, arena, cfg);
    try out.appendSlice(arena, "## Docs\n\n");
    for (pages) |page| {
        if (!page.listed or !page.primary) continue;
        try out.print(arena, "- [{s}]({s}{s})", .{ page.title, base, try sourcePath(arena, page) });
        const about = clip(firstParagraph(page.description), 300);
        if (about.len > 0) try out.print(arena, ": {s}", .{about});
        try out.append(arena, '\n');
    }
    var specs: std.ArrayList([]const u8) = .empty;
    for (pages) |page| if (page.listed and page.spec.len > 0) try addUnique(&specs, arena, page.spec);
    if (specs.items.len > 0) {
        try out.appendSlice(arena, "\n## OpenAPI Specs\n\n");
        for (specs.items) |spec| {
            try out.print(arena, "- [{s}]({s}/{s})\n", .{ std.fs.path.stem(spec), base, spec });
        }
    }
    var links: std.ArrayList(config.Nav) = .empty;
    try external(&links, arena, cfg.nav);
    try external(&links, arena, cfg.global_anchors);
    if (links.items.len > 0) {
        try out.appendSlice(arena, "\n## Optional\n\n");
        for (links.items) |link| try out.print(arena, "- [{s}]({s})\n", .{ link.label, link.href.? });
    }
    return out.items;
}

/// Every page of the index with its text.
pub fn llmsFull(arena: Allocator, cfg: config.Config, pages: []const document.Page) ![]const u8 {
    const base = cfg.address(arena);
    var body: Text = .empty;
    for (pages) |page| {
        if (!page.listed or !page.primary) continue;
        try body.print(arena, "\n# {s}\n\nSource: {s}{s}\n\n", .{ page.title, base, page.href });
        if (page.description.len > 0) try body.print(arena, "> {s}\n\n", .{page.description});
        try body.appendSlice(arena, util.trim(page.markdown));
        try body.append(arena, '\n');
    }
    var out: Text = .empty;
    try heading(&out, arena, cfg);
    if (body.items.len > 100 * 1024) try out.print(arena, "> This file is long and may be cut off by the tool that reads it. {s}/llms.txt lists every page.\n\n", .{base});
    const start = out.items.len;
    try out.appendSlice(arena, body.items);
    if (out.items.len > start) _ = out.orderedRemove(start);
    return out.items;
}

fn heading(out: *Text, arena: Allocator, cfg: config.Config) !void {
    try out.print(arena, "# {s}\n\n", .{cfg.name});
    if (cfg.description.len > 0) try out.print(arena, "> {s}\n\n", .{cfg.description});
    try out.appendSlice(arena, try instructions(arena, cfg));
}

/// `markdown.instructions` as a quoted block, or nothing.
pub fn instructions(arena: Allocator, cfg: config.Config) ![]const u8 {
    const value = cfg.get(arena, "markdown.instructions") orelse return "";
    var text: Text = .empty;
    switch (value) {
        .string => |s| try text.appendSlice(arena, s),
        .array => |list| for (list.items) |item| if (item == .string) {
            if (text.items.len > 0) try text.append(arena, '\n');
            try text.appendSlice(arena, item.string);
        },
        else => {},
    }
    const trimmed = util.trim(text.items);
    if (trimmed.len == 0) return "";
    var out: Text = .empty;
    try out.appendSlice(arena, "> ## Agent Instructions\n>\n");
    var lines = std.mem.splitScalar(u8, trimmed, '\n');
    while (lines.next()) |line| {
        const kept = std.mem.trimEnd(u8, line, " \t\r");
        if (kept.len == 0) try out.appendSlice(arena, ">\n") else try out.print(arena, "> {s}\n", .{kept});
    }
    try out.append(arena, '\n');
    return out.items;
}

fn sourcePath(arena: Allocator, page: document.Page) ![]const u8 {
    return if (page.hasMarkdown()) document.markdownPath(arena, page.href) else page.href;
}

fn firstParagraph(text: []const u8) []const u8 {
    const end = std.mem.findScalar(u8, text, '\n') orelse text.len;
    return util.trim(text[0..end]);
}

fn addUnique(list: *std.ArrayList([]const u8), arena: Allocator, item: []const u8) !void {
    for (list.items) |known| if (util.eql(known, item)) return;
    try list.append(arena, item);
}

fn external(out: *std.ArrayList(config.Nav), arena: Allocator, nodes: []const config.Nav) !void {
    next: for (nodes) |node| {
        if (node.hidden) continue;
        try external(out, arena, node.children);
        const href = node.href orelse continue;
        if (!util.starts(href, "http://") and !util.starts(href, "https://")) continue;
        for (out.items) |known| if (util.eql(known.href.?, href)) continue :next;
        try out.append(arena, node);
    }
}

/// Null when the public address is not known: a sitemap has absolute addresses.
pub fn sitemap(arena: Allocator, cfg: config.Config, pages: []const document.Page) !?[]const u8 {
    const base = cfg.address(arena);
    if (base.len == 0) return null;
    var out: Text = .empty;
    try out.appendSlice(arena, "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<urlset xmlns=\"http://www.sitemaps.org/schemas/sitemap/0.9\">\n");
    for (pages) |page| {
        if (!page.listed) continue;
        try out.appendSlice(arena, "<url><loc>");
        try util.appendEscaped(&out, arena, base);
        try util.appendEscaped(&out, arena, page.href);
        try out.appendSlice(arena, "</loc>");
        if (isoDate(page.updated)) |date| try out.print(arena, "<lastmod>{s}</lastmod>", .{date});
        try out.appendSlice(arena, "</url>\n");
    }
    try out.appendSlice(arena, "</urlset>\n");
    return out.items;
}

/// The date when it starts with `YYYY-MM-DD`.
pub fn isoDate(value: ?[]const u8) ?[]const u8 {
    const text = value orelse return null;
    if (text.len < 10) return null;
    for (text[0..10], 0..) |c, i| {
        if (i == 4 or i == 7) {
            if (c != '-') return null;
        } else if (!std.ascii.isDigit(c)) return null;
    }
    return text[0..10];
}

pub fn robots(arena: Allocator, cfg: config.Config, has_sitemap: bool) ![]const u8 {
    var out: Text = .empty;
    try out.appendSlice(arena, "User-agent: *\nContent-Signal: ai-train=yes, search=yes, ai-input=yes\nAllow: /\n");
    if (has_sitemap) try out.print(arena, "\nSitemap: {s}/sitemap.xml\n", .{cfg.address(arena)});
    return out.items;
}

pub const Skill = struct {
    /// Safe to use in an address.
    name: []const u8,
    description: []const u8,
    text: []const u8,

    pub fn read(arena: Allocator, text: []const u8, fallback: []const u8) !Skill {
        const end = if (util.starts(text, "---\n")) std.mem.findPos(u8, text, 3, "\n---") else null;
        const meta = frontmatter.parse(if (end) |at| text[4..@max(4, at)] else "");
        const name = try util.slugify(arena, meta.get("name") orelse fallback);
        return .{
            .name = if (name.len > 0) name else "docs",
            .description = clip(try frontmatter.joined(arena, meta, "description") orelse "", 1024),
            .text = text,
        };
    }
};

/// Adds the skill files and both discovery indexes. `root` is `skill.md` in
/// the docs folder, which wins `/skill.md`; otherwise a lone skill has it.
pub fn putSkills(arena: Allocator, files: *std.StringHashMap([]const u8), root: ?Skill, others: []const Skill) !void {
    var all: std.ArrayList(Skill) = .empty;
    if (root) |skill| try all.append(arena, skill);
    next: for (others) |skill| {
        for (all.items) |known| if (util.eql(known.name, skill.name)) continue :next;
        try all.append(arena, skill);
    }
    if (all.items.len == 0) return;
    if (root != null or all.items.len == 1) try files.put("skill.md", all.items[0].text);

    const New = struct { name: []const u8, type: []const u8 = "skill-md", description: []const u8, url: []const u8, digest: []const u8 };
    const Old = struct { name: []const u8, description: []const u8, files: []const []const u8 = &.{"SKILL.md"} };
    var new: std.ArrayList(New) = .empty;
    var old: std.ArrayList(Old) = .empty;
    for (all.items) |skill| {
        const path = try std.fmt.allocPrint(arena, ".well-known/agent-skills/{s}/SKILL.md", .{skill.name});
        try files.put(path, skill.text);
        // The first version of the format asks for both spellings.
        try files.put(try std.fmt.allocPrint(arena, ".well-known/skills/{s}/skill.md", .{skill.name}), skill.text);
        try files.put(try std.fmt.allocPrint(arena, ".well-known/skills/{s}/SKILL.md", .{skill.name}), skill.text);
        var hash: [32]u8 = undefined;
        std.crypto.hash.sha2.Sha256.hash(skill.text, &hash, .{});
        try new.append(arena, .{
            .name = skill.name,
            .description = skill.description,
            .url = try std.fmt.allocPrint(arena, "/{s}", .{path}),
            .digest = try std.fmt.allocPrint(arena, "sha256:{s}", .{std.fmt.bytesToHex(hash, .lower)}),
        });
        try old.append(arena, .{ .name = skill.name, .description = skill.description });
    }
    try files.put(".well-known/agent-skills/index.json", try json(arena, .{
        .@"$schema" = "https://schemas.agentskills.io/discovery/0.2.0/schema.json",
        .skills = new.items,
    }));
    try files.put(".well-known/skills/index.json", try json(arena, .{ .skills = old.items }));
}

fn json(arena: Allocator, value: anytype) ![]const u8 {
    return std.json.Stringify.valueAlloc(arena, value, .{ .whitespace = .indent_2 });
}

test "dates" {
    try std.testing.expectEqualStrings("2026-05-01", isoDate("2026-05-01T10:00:00Z").?);
    try std.testing.expect(isoDate("May 1, 2026") == null);
}
