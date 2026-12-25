const std = @import("std");
const util = @import("../util.zig");
const http = @import("http.zig");
const projects = @import("projects.zig");

/// Sites share the dashboard's address, and the scripts of a project must not
/// act as the person signed in. The sandbox gives every page an origin of its
/// own; the second header lets that origin read the site's own files.
const isolation = [_]http.Header{
    .{ .name = "content-security-policy", .value = "sandbox allow-scripts allow-forms allow-modals allow-downloads allow-popups allow-popups-to-escape-sandbox" },
    .{ .name = "access-control-allow-origin", .value = "*" },
};

pub fn serve(io: std.Io, gpa: std.mem.Allocator, arena: std.mem.Allocator, catalog: *projects.Catalog, path: []const u8) !http.Outgoing {
    var out = try find(io, gpa, arena, catalog, path);
    const rest = path["/sites/".len..];
    const slug = rest[0 .. std.mem.findScalar(u8, rest, '/') orelse rest.len];
    if (projects.validSlug(slug)) {
        const base = try std.fmt.allocPrint(arena, "/sites/{s}", .{slug});
        if (util.starts(out.content_type, "text/html")) out.body = try moveHtml(arena, out.body, base);
        if (util.starts(out.content_type, "text/css")) out.body = try prefix(arena, out.body, &.{ "url(/", "url(\"/", "url('/" }, base);
    }
    out.headers = &isolation;
    return out;
}

/// Sites are built for the root of a host. Here they are in a folder, so
/// addresses that start with `/` get it in front, and the site's script is told.
fn moveHtml(arena: std.mem.Allocator, html: []const u8, base: []const u8) ![]const u8 {
    const moved = try prefix(arena, html, &.{ " href=\"/", " src=\"/", " srcset=\"/", " poster=\"/", " data-markdown=\"/", " content=\"0;url=/", " content=\"0; url=/" }, base);
    const at = std.mem.find(u8, moved, "<html ") orelse return moved;
    const cut = at + "<html ".len;
    return std.fmt.allocPrint(arena, "{s}data-base=\"{s}\" {s}", .{ moved[0..cut], base, moved[cut..] });
}

/// Puts `base` before the slash that ends each marker. `//host` stays as it is.
fn prefix(arena: std.mem.Allocator, text: []const u8, markers: []const []const u8, base: []const u8) ![]const u8 {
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

fn find(io: std.Io, gpa: std.mem.Allocator, arena: std.mem.Allocator, catalog: *projects.Catalog, path: []const u8) !http.Outgoing {
    const rest = path["/sites/".len..];
    const slash = std.mem.indexOfScalar(u8, rest, '/') orelse rest.len;
    const slug = rest[0..slash];
    const sub = if (slash < rest.len) rest[slash..] else "/";
    if (!projects.validSlug(slug)) return notPublished(arena);
    const project = catalog.findBySlug(slug) orelse return notPublished(arena);
    const artifact = catalog.liveArtifact(project) orelse return notPublished(arena);

    if (std.mem.indexOf(u8, sub, "..") != null) {
        return .{ .status = .bad_request, .content_type = "text/plain; charset=utf-8", .body = "Bad path\n", .headers = &.{} };
    }

    if (try readMapped(io, gpa, arena, artifact, sub)) |found| return found;
    if (try readFile(io, gpa, arena, artifact, "404.html")) |body| {
        return .{ .status = .not_found, .content_type = "text/html; charset=utf-8", .body = body, .headers = &.{} };
    }
    return .{ .status = .not_found, .content_type = "text/plain; charset=utf-8", .body = "Not found\n", .headers = &.{} };
}

fn readMapped(io: std.Io, gpa: std.mem.Allocator, arena: std.mem.Allocator, artifact: []const u8, sub: []const u8) !?http.Outgoing {
    var rel = if (sub.len > 0 and sub[0] == '/') sub[1..] else sub;
    if (rel.len > 0 and rel[rel.len - 1] == '/') rel = rel[0 .. rel.len - 1];
    if (rel.len == 0) return fileResponse(io, gpa, arena, artifact, "index.html", .ok);
    if (try fileResponse(io, gpa, arena, artifact, rel, .ok)) |found| return found;
    const as_index = try std.fmt.allocPrint(arena, "{s}/index.html", .{rel});
    if (try fileResponse(io, gpa, arena, artifact, as_index, .ok)) |found| return found;
    const as_html = try std.fmt.allocPrint(arena, "{s}.html", .{rel});
    if (try fileResponse(io, gpa, arena, artifact, as_html, .ok)) |found| return found;
    return null;
}

fn fileResponse(io: std.Io, gpa: std.mem.Allocator, arena: std.mem.Allocator, artifact: []const u8, rel: []const u8, status: std.http.Status) !?http.Outgoing {
    const body = (try readFile(io, gpa, arena, artifact, rel)) orelse return null;
    const content_type = if (std.mem.endsWith(u8, rel, ".md")) "text/markdown; charset=utf-8" else util.contentType(rel);
    return .{ .status = status, .content_type = content_type, .body = body, .headers = &.{} };
}

fn readFile(io: std.Io, gpa: std.mem.Allocator, arena: std.mem.Allocator, artifact: []const u8, rel: []const u8) !?[]const u8 {
    const path = try std.fs.path.join(gpa, &.{ artifact, rel });
    defer gpa.free(path);
    const body = std.Io.Dir.cwd().readFileAlloc(io, path, gpa, .limited(32 * 1024 * 1024)) catch |err| switch (err) {
        error.FileNotFound, error.NotDir, error.IsDir => return null,
        else => return err,
    };
    defer gpa.free(body);
    return try arena.dupe(u8, body);
}

fn notPublished(arena: std.mem.Allocator) !http.Outgoing {
    _ = arena;
    return .{
        .status = .not_found,
        .content_type = "text/html; charset=utf-8",
        .body = "<!doctype html><title>Not published</title><p>This site is not published.</p>",
        .headers = &.{},
    };
}

fn tmpPath(gpa: std.mem.Allocator, io: std.Io, tmp: *std.testing.TmpDir) ![]u8 {
    const cwd = try std.process.currentPathAlloc(io, gpa);
    defer gpa.free(cwd);
    return std.fs.path.join(gpa, &.{ cwd, ".zig-cache", "tmp", &tmp.sub_path });
}

test "root addresses move into the folder of the site" {
    var arena_impl = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_impl.deinit();
    const arena = arena_impl.allocator();
    try std.testing.expectEqualStrings(
        "<html data-base=\"/sites/a\" lang=\"en\"><a href=\"/sites/a/x/\"><a href=\"//cdn.test/x\"><a href=\"#top\"><img src=\"/sites/a/i.png\"><code>href=&quot;/x</code>",
        try moveHtml(arena, "<html lang=\"en\"><a href=\"/x/\"><a href=\"//cdn.test/x\"><a href=\"#top\"><img src=\"/i.png\"><code>href=&quot;/x</code>", "/sites/a"),
    );
}

test "live site serves index, redirect, markdown and 404" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var src = std.testing.tmpDir(.{});
    defer src.cleanup();
    try src.dir.writeFile(io, .{
        .sub_path = "docs.json",
        .data =
        \\{"theme":"mint","name":"T","colors":{"primary":"#0D9373"},"navigation":{"pages":["index"]},"redirects":[{"source":"/old","destination":"/"}]}
        ,
    });
    try src.dir.writeFile(io, .{
        .sub_path = "index.mdx",
        .data =
        \\---
        \\title: Hello
        \\---
        \\OpenMint sample.
        ,
    });
    var data = std.testing.tmpDir(.{});
    defer data.cleanup();
    const src_path = try tmpPath(gpa, io, &src);
    defer gpa.free(src_path);
    const data_path = try tmpPath(gpa, io, &data);
    defer gpa.free(data_path);

    var catalog = try projects.Catalog.open(io, gpa, data_path);
    defer catalog.deinit();
    try catalog.createAndBuild("Sample", "sample", "local", src_path, "", "main", "");
    const artifact = catalog.liveArtifact(catalog.findBySlug("sample").?).?;
    const md_path = try std.fs.path.join(gpa, &.{ artifact, "index.md" });
    defer gpa.free(md_path);
    try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = md_path, .data = "# Hello\n" });

    var arena_impl = std.heap.ArenaAllocator.init(gpa);
    defer arena_impl.deinit();
    const arena = arena_impl.allocator();

    const home = try serve(io, gpa, arena, &catalog, "/sites/sample/");
    try std.testing.expectEqual(std.http.Status.ok, home.status);
    try std.testing.expect(std.mem.find(u8, home.body, "Hello") != null);
    try std.testing.expectEqualStrings("content-security-policy", home.headers[0].name);
    try std.testing.expect(std.mem.find(u8, home.headers[0].value, "allow-same-origin") == null);

    const redirect = try serve(io, gpa, arena, &catalog, "/sites/sample/old");
    try std.testing.expectEqual(std.http.Status.ok, redirect.status);
    try std.testing.expect(std.mem.find(u8, redirect.body, "Redirect") != null);
    try std.testing.expect(std.mem.find(u8, redirect.body, "url=/sites/sample/") != null);

    const markdown = try serve(io, gpa, arena, &catalog, "/sites/sample/index.md");
    try std.testing.expectEqual(std.http.Status.ok, markdown.status);
    try std.testing.expectEqualStrings("text/markdown; charset=utf-8", markdown.content_type);

    const missing = try serve(io, gpa, arena, &catalog, "/sites/sample/no-such-page");
    try std.testing.expectEqual(std.http.Status.not_found, missing.status);
    try std.testing.expect(std.mem.find(u8, missing.body, "Page not found") != null or std.mem.find(u8, missing.body, "not in this site") != null);
}
