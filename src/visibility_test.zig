//! Builds whole sites for specs/007: who sees which page, and what crawlers get.
const std = @import("std");
const util = @import("util.zig");
const pipeline = @import("pipeline.zig");

const t = std.testing;

pub const File = struct { []const u8, []const u8 };

pub const Fixture = struct {
    tmp: std.testing.TmpDir,
    arena_state: std.heap.ArenaAllocator,
    site: *pipeline.Site,

    pub fn init(files: []const File) !Fixture {
        var arena_state = std.heap.ArenaAllocator.init(t.allocator);
        errdefer arena_state.deinit();
        const arena = arena_state.allocator();
        var tmp = t.tmpDir(.{ .iterate = true });
        errdefer tmp.cleanup();
        const root = try std.fmt.allocPrint(arena, ".zig-cache/tmp/{s}", .{tmp.sub_path});
        for (files) |file| try util.writeAll(t.io, try util.join(arena, &.{ root, file[0] }), file[1]);
        return .{ .tmp = tmp, .site = try pipeline.build(t.io, t.allocator, root, false), .arena_state = arena_state };
    }

    pub fn deinit(self: *Fixture) void {
        self.site.deinit();
        self.arena_state.deinit();
        self.tmp.cleanup();
    }

    pub fn expect(self: *Fixture, path: []const u8, needle: []const u8, present: bool) !void {
        const text = self.site.files.get(path) orelse {
            std.debug.print("no file {s}\n", .{path});
            return error.TestExpectedEqual;
        };
        if ((std.mem.find(u8, text, needle) != null) == present) return;
        std.debug.print("{s}: {s} \"{s}\"\n{s}\n", .{ path, if (present) "missing" else "unexpected", needle, text[0..@min(text.len, 3000)] });
        return error.TestExpectedEqual;
    }
};

const robots_tag = "<meta name=\"robots\" content=\"noindex\">";

const matrix_nav =
    \\ "navigation":{"tabs":[
    \\  {"tab":"Docs","groups":[
    \\   {"group":"Main","boost":2,"pages":["index","own-hidden","own-noindex","own-quiet","own-boost"]},
    \\   {"group":"Secret","hidden":true,"pages":["group-hidden","group-back"]},
    \\   {"group":"Quiet","hidden":true,"searchable":true,"pages":["group-admitted"]}]},
    \\  {"tab":"Old","hidden":true,"pages":["tab-hidden"]}]}}
;

fn matrix(comptime seo: []const u8) !Fixture {
    return Fixture.init(&.{
        .{ "docs.json", "{\"name\":\"T\",\"theme\":\"mint\",\"colors\":{\"primary\":\"#0D9373\"},\"seo\":{" ++ seo ++ "\"metatags\":{\"canonical\":\"https://e.test\"}}," ++ matrix_nav },
        .{ "index.mdx", "---\ntitle: Home\n---\nSome body wording." },
        .{ "own-hidden.mdx", "---\ntitle: A\nhidden: true\n---\n" },
        .{ "own-noindex.mdx", "---\ntitle: B\nnoindex: true\n---\n" },
        .{ "own-quiet.mdx", "---\ntitle: C\nsearchable: false\n---\n" },
        .{ "own-boost.mdx", "---\ntitle: D\nboost: 0.5\nkeywords: [zebra, okapi]\nhideFooterPagination: true\nrelated:\n  - /own-quiet\n  - Status: https://status.test\n---\n" },
        .{ "group-hidden.mdx", "---\ntitle: E\n---\n" },
        .{ "group-back.mdx", "---\ntitle: F\nhidden: false\n---\n" },
        .{ "group-admitted.mdx", "---\ntitle: G\n---\n" },
        .{ "tab-hidden.mdx", "---\ntitle: H\n---\n" },
        .{ "unlisted-page.mdx", "Text." },
        .{ ".mintignore", "drafts/\n" },
        .{ "drafts/x.mdx", "Draft." },
        .{ "drafts/x.png", "png" },
        .{ "README.md", "Not a page." },
    });
}

test "the visibility table" {
    var site = try matrix("");
    defer site.deinit();
    const Row = struct { page: []const u8, nav: bool, search: bool, listed: bool, noindex: bool };
    for ([_]Row{
        .{ .page = "own-hidden", .nav = false, .search = false, .listed = false, .noindex = true },
        .{ .page = "own-noindex", .nav = true, .search = false, .listed = false, .noindex = true },
        .{ .page = "own-quiet", .nav = true, .search = false, .listed = true, .noindex = false },
        .{ .page = "own-boost", .nav = true, .search = true, .listed = true, .noindex = false },
        .{ .page = "group-hidden", .nav = false, .search = false, .listed = false, .noindex = true },
        .{ .page = "group-back", .nav = false, .search = true, .listed = true, .noindex = false },
        .{ .page = "group-admitted", .nav = false, .search = true, .listed = true, .noindex = false },
        .{ .page = "tab-hidden", .nav = false, .search = false, .listed = false, .noindex = true },
        .{ .page = "unlisted-page", .nav = false, .search = false, .listed = false, .noindex = false },
    }) |row| {
        const arena = site.arena_state.allocator();
        errdefer std.debug.print("in row {s}\n", .{row.page});
        try site.expect("index.html", try std.fmt.allocPrint(arena, "data-layout-item=\"sidebar-item\" href=\"/{s}/\"", .{row.page}), row.nav);
        try site.expect("search.json", try std.fmt.allocPrint(arena, "\"h\":\"/{s}/\"", .{row.page}), row.search);
        try site.expect("sitemap.xml", try std.fmt.allocPrint(arena, "<loc>https://e.test/{s}/</loc>", .{row.page}), row.listed);
        try site.expect("llms.txt", try std.fmt.allocPrint(arena, "(https://e.test/{s}.md)", .{row.page}), row.listed);
        try site.expect("llms-full.txt", try std.fmt.allocPrint(arena, "Source: https://e.test/{s}/\n", .{row.page}), row.listed);
        try site.expect(try std.fmt.allocPrint(arena, "{s}/index.html", .{row.page}), robots_tag, row.noindex);
        try site.expect(try std.fmt.allocPrint(arena, "{s}/index.html", .{row.page}), "application/ld+json", !row.noindex);
    }
    try site.expect("index.html", ">Secret<", false);
    try site.expect("index.html", ">Old<", false);
    try t.expect(!site.site.files.contains("drafts/x/index.html"));
    try t.expect(!site.site.files.contains("drafts/x.png"));
    try t.expect(!site.site.files.contains("README/index.html"));
    // A title comes from the file name when the page has none.
    try site.expect("unlisted-page/index.html", "<title>Unlisted page - T</title>", true);
}

test "seo.indexing all lists hidden pages, not noindex ones" {
    var site = try matrix("\"indexing\":\"all\",");
    defer site.deinit();
    for ([_][]const u8{ "own-hidden", "group-hidden", "tab-hidden", "unlisted-page" }) |page| {
        const arena = site.arena_state.allocator();
        try site.expect("search.json", try std.fmt.allocPrint(arena, "\"h\":\"/{s}/\"", .{page}), true);
        try site.expect("sitemap.xml", try std.fmt.allocPrint(arena, "/{s}/<", .{page}), true);
        try site.expect(try std.fmt.allocPrint(arena, "{s}/index.html", .{page}), robots_tag, false);
    }
    try site.expect("sitemap.xml", "/own-noindex/", false);
    try site.expect("own-noindex/index.html", robots_tag, true);
}

test "boost, keywords, related links and pagination" {
    var site = try matrix("");
    defer site.deinit();
    // The group gives 2, the page's own value wins.
    try site.expect("search.json", "\"x\":\"Some body wording.\",\"b\":2", true);
    try site.expect("search.json", "\"w\":\"zebra, okapi\",\"b\":0.5", true);
    try site.expect("own-boost/index.html", "<meta name=\"keywords\" content=\"zebra, okapi\">", true);
    try site.expect("own-boost/index.html", "<li><a href=\"/own-quiet/\">C</a></li>", true);
    try site.expect("own-boost/index.html", "<a href=\"https://status.test\" target=\"_blank\"", true);
    try site.expect("own-boost/index.html", "id=\"pagination\"", false);
    // Hidden pages are not a previous or next page either.
    try site.expect("index.html", "href=\"/own-noindex/\" data-layout-item=\"pagination-next\"", true);
}

test "ignored pages are missing pages" {
    var site = try Fixture.init(&.{
        .{ "docs.json", "{\"name\":\"T\",\"theme\":\"mint\",\"colors\":{\"primary\":\"#0D9373\"},\"navigation\":{\"pages\":[\"index\"]}}" },
        .{ "index.mdx", "[draft](/drafts/x) [map](/llms.txt)" },
        .{ ".mintignore", "drafts/" },
        .{ "drafts/x.mdx", "Draft." },
    });
    defer site.deinit();
    try t.expectEqual(@as(usize, 1), site.site.diagnostics.len);
    try t.expectEqualStrings("broken-link", site.site.diagnostics[0].rule);
    // Without an address there is nothing absolute to write.
    try t.expect(!site.site.files.contains("sitemap.xml"));
    try site.expect("robots.txt", "Sitemap:", false);
    try site.expect("index.html", "rel=\"canonical\"", false);
    try site.expect("llms.txt", "- [Index](/index.md)\n", true);
}

test "meta tags: site, folder, page" {
    var site = try Fixture.init(&.{
        .{
            "docs.json",
            \\{"name":"T","description":"About T","theme":"mint","colors":{"primary":"#0D9373"},"logo":"/logo.svg",
            \\ "markdown":{"instructions":["Be brief.","Cite pages."]},
            \\ "seo":{"metatags":{"canonical":"https://e.test/","author":"Site","og:image":"/card.png","og:locale":"en"},
            \\  "paths":[{"path":"guides/deep","metatags":{"author":"Deep"}},{"path":"guides","metatags":{"author":"Folder","canonical":"https://no.test"}}],
            \\  "organization":{"legalName":"T Ltd"}},
            \\ "navigation":{"global":{"anchors":[{"anchor":"Forum","href":"https://forum.test"}]},"pages":["index","guides/a","guides/deep/b"]}}
        },
        .{ "index.mdx", "---\ntitle: \"Home </script>\"\ndescription: Start here\n\"og:title\": Social\n\"article:tag\": nope\n---\n" },
        .{ "guides/a.mdx", "---\ntitle: A\ncanonical: https://other.test/a\n---\n" },
        .{ "guides/deep/b.mdx", "---\ntitle: B\nauthor: Me\n---\n" },
        .{ "guidesx.mdx", "Not in the folder." },
    });
    defer site.deinit();
    for ([_][]const u8{
        "<meta property=\"og:title\" content=\"Social\">",              "<meta name=\"twitter:title\" content=\"Social\">",
        "<meta name=\"description\" content=\"Start here\">",           "<meta property=\"og:image\" content=\"https://e.test/card.png\">",
        "<meta name=\"twitter:card\" content=\"summary_large_image\">", "<meta name=\"author\" content=\"Site\">",
        "<link rel=\"canonical\" href=\"https://e.test/\">",            "<link rel=\"alternate\" type=\"text/markdown\" href=\"/index.md\">",
        "\"legalName\":\"T Ltd\"",                                      "\"headline\":\"Home \\u003c/script>\"",
        "\"logo\":\"https://e.test/logo.svg\"",
    }) |part| try site.expect("index.html", part, true);
    try site.expect("index.html", "article:tag", false);
    try site.expect("guides/a/index.html", "name=\"author\" content=\"Folder\"", true);
    try site.expect("guides/a/index.html", "<link rel=\"canonical\" href=\"https://other.test/a\">", true);
    try site.expect("guides/deep/b/index.html", "name=\"author\" content=\"Me\"", true);
    try site.expect("guidesx/index.html", "name=\"author\" content=\"Site\"", true);
    const note = "> ## Agent Instructions\n>\n> Be brief.\n> Cite pages.\n\n";
    try t.expectEqualStrings("# T\n\n> About T\n\n" ++ note ++
        \\## Docs
        \\
        \\- [Home </script>](https://e.test/index.md): Start here
        \\- [A](https://e.test/guides/a.md)
        \\- [B](https://e.test/guides/deep/b.md)
        \\
        \\## Optional
        \\
        \\- [Forum](https://forum.test)
        \\
    , site.site.files.get("llms.txt").?);
    try site.expect("index.md", note, true);
    try site.expect("llms-full.txt", note ++ "# Home </script>\n\nSource: https://e.test/\n\n> Start here\n", true);
    try t.expectEqualStrings(site.site.files.get("llms.txt").?, site.site.files.get(".well-known/llms.txt").?);
    try site.expect("robots.txt", "Content-Signal: ai-train=yes, search=yes, ai-input=yes", true);
    try site.expect("robots.txt", "Sitemap: https://e.test/sitemap.xml", true);
}

test "languages: alternates, and llms.txt covers the default one" {
    var site = try Fixture.init(&.{
        .{
            "docs.json",
            \\{"name":"T","theme":"mint","colors":{"primary":"#0D9373"},"seo":{"metatags":{"canonical":"https://e.test"}},
            \\ "navigation":{"languages":[{"language":"en","pages":["index","only"]},{"language":"fr","pages":["fr/index"]}]}}
        },
        .{ "index.mdx", "Hello" },
        .{ "only.mdx", "Hello" },
        .{ "fr/index.mdx", "Bonjour" },
    });
    defer site.deinit();
    try site.expect("index.html", "hreflang=\"fr\" href=\"https://e.test/fr/\"", true);
    try site.expect("fr/index.html", "hreflang=\"x-default\" href=\"https://e.test/\"", true);
    try site.expect("only/index.html", "hreflang=\"fr\"", false);
    try site.expect("llms.txt", "/fr", false);
    try site.expect("sitemap.xml", "https://e.test/fr/", true);
}

test "the author's files win, and skills are listed" {
    var site = try Fixture.init(&.{
        .{ "docs.json", "{\"name\":\"T\",\"theme\":\"mint\",\"colors\":{\"primary\":\"#0D9373\"},\"navigation\":{\"pages\":[\"index\"]}}" },
        .{ "index.mdx", "Hello" },
        .{ "llms.txt", "# Mine\n" },
        .{ "robots.txt", "User-agent: *\nDisallow: /\n" },
        .{ "sitemap.xml", "<urlset/>" },
        .{ "skill.md", "---\nname: Acme Docs\ndescription: Use Acme\n---\nBody" },
        .{ ".mintlify/skills/deploy/SKILL.md", "---\ndescription: Ship it\n---\nBody" },
        .{ ".mintlify/secret.txt", "no" },
    });
    defer site.deinit();
    try t.expectEqualStrings("# Mine\n", site.site.files.get("llms.txt").?);
    try t.expectEqualStrings("# Mine\n", site.site.files.get(".well-known/llms.txt").?);
    try t.expectEqualStrings("User-agent: *\nDisallow: /\n", site.site.files.get("robots.txt").?);
    try t.expectEqualStrings("<urlset/>", site.site.files.get("sitemap.xml").?);
    try site.expect("skill.md", "name: Acme Docs", true);
    try site.expect(".well-known/agent-skills/index.json", "/.well-known/agent-skills/acme-docs/SKILL.md", true);
    try site.expect(".well-known/agent-skills/index.json", "\"digest\": \"sha256:", true);
    try site.expect(".well-known/skills/index.json", "\"name\": \"deploy\"", true);
    try site.expect(".well-known/agent-skills/deploy/SKILL.md", "Ship it", true);
    try t.expect(!site.site.files.contains(".mintlify/secret.txt"));
    try t.expect(!site.site.files.contains("skill/index.html"));
}
