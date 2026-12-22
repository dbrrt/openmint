const std = @import("std");
const http = @import("http.zig");
const projects = @import("projects.zig");
const store_mod = @import("store.zig");

pub const page_size = 10;

pub fn overview(arena: std.mem.Allocator, catalog: *projects.Catalog, csrf: []const u8, page: usize) ![]const u8 {
    var buf: std.ArrayList(u8) = .empty;
    if (catalog.projects.len == 0) {
        try buf.appendSlice(arena, "<section class=\"card\"><h1>Publishes</h1><p class=\"muted\">No project is set up yet.</p><p><a href=\"/projects/new\">New project</a></p></section>");
        return buf.toOwnedSlice(arena);
    }
    const project = catalog.projects[0];
    const latest = catalog.latestDeployment(project.id);
    const live = catalog.liveArtifact(&project) != null;
    try buf.appendSlice(arena, "<section class=\"project-card card\"><div class=\"preview\"><div class=\"wire\"><span></span><span></span><span></span></div>");
    if (latest) |deployment| {
        if (std.mem.eql(u8, deployment.status, "building")) try buf.appendSlice(arena, "<div class=\"pill\">Updating</div>");
    }
    try buf.appendSlice(arena, "</div><div class=\"project-meta\"><div class=\"project-title\"><h1>");
    try http.appendEscaped(&buf, arena, project.name);
    try buf.appendSlice(arena, "</h1>");
    if (latest) |deployment| {
        try buf.appendSlice(arena, "<span class=\"badge");
        if (std.mem.eql(u8, deployment.status, "building")) try buf.appendSlice(arena, " updating");
        try buf.appendSlice(arena, "\">");
        try buf.appendSlice(arena, projects.statusLabel(deployment.status));
        try buf.appendSlice(arena, "</span>");
    }
    try buf.appendSlice(arena, "</div>");
    if (live) {
        try buf.appendSlice(arena, "<p><a class=\"button\" href=\"/sites/");
        try buf.appendSlice(arena, project.slug);
        try buf.appendSlice(arena, "/\">Visit site</a></p>");
    } else {
        try buf.appendSlice(arena, "<p><button type=\"button\" disabled>Visit site</button></p>");
    }
    if (latest) |deployment| {
        try buf.appendSlice(arena, "<p class=\"muted\">");
        try http.appendEscaped(&buf, arena, deployment.update);
        try buf.appendSlice(arena, " · ");
        try http.appendEscaped(&buf, arena, relativeTime(deployment.created_at));
        try buf.appendSlice(arena, "</p>");
    }
    try buf.appendSlice(arena, "<p>Site address <a href=\"/sites/");
    try buf.appendSlice(arena, project.slug);
    try buf.appendSlice(arena, "/\">/sites/");
    try buf.appendSlice(arena, project.slug);
    try buf.appendSlice(arena, "/</a></p>");
    if (std.mem.eql(u8, project.source, "local")) {
        try buf.appendSlice(arena, "<p><a href=\"/projects/new\">Set up Git repository</a></p>");
    }
    try buf.appendSlice(arena, "</div></section>");

    try buf.appendSlice(arena, "<section class=\"card\"><div class=\"table-head\"><h2>Publishes</h2>");
    try buf.appendSlice(arena, "<form method=\"post\" action=\"/projects/");
    try buf.appendSlice(arena, project.slug);
    try buf.appendSlice(arena, "/rebuild\"><input type=\"hidden\" name=\"csrf\" value=\"");
    try http.appendEscaped(&buf, arena, csrf);
    try buf.appendSlice(arena, "\"><button type=\"submit\"");
    if (catalog.building) try buf.appendSlice(arena, " disabled");
    try buf.appendSlice(arena, ">Manual update</button></form></div>");
    try buf.appendSlice(arena, "<table><thead><tr><th>Update</th><th>Changes</th><th>Status</th><th>Time</th><th></th></tr></thead><tbody>");

    var rows: std.ArrayList(projects.Deployment) = .empty;
    defer rows.deinit(arena);
    var i = catalog.deployments.len;
    while (i > 0) {
        i -= 1;
        if (std.mem.eql(u8, catalog.deployments[i].project_id, project.id)) try rows.append(arena, catalog.deployments[i]);
    }
    const total = rows.items.len;
    const pages = if (total == 0) 1 else (total + page_size - 1) / page_size;
    const current = if (page == 0) 1 else @min(page, pages);
    const start = (current - 1) * page_size;
    const end = @min(start + page_size, total);
    const shown = if (total == 0) 0 else end - start;
    for (rows.items[start..end]) |deployment| {
        try buf.appendSlice(arena, "<tr><td>");
        try http.appendEscaped(&buf, arena, deployment.update);
        try buf.appendSlice(arena, "</td><td>");
        try http.appendEscaped(&buf, arena, deployment.changes);
        try buf.appendSlice(arena, "</td><td>");
        try buf.appendSlice(arena, projects.statusLabel(deployment.status));
        try buf.appendSlice(arena, "</td><td>");
        try http.appendEscaped(&buf, arena, relativeTime(deployment.created_at));
        try buf.appendSlice(arena, "</td><td><a href=\"/publishes/deployments/");
        try buf.appendSlice(arena, deployment.id);
        try buf.appendSlice(arena, "\" aria-label=\"Open publish\">›</a></td></tr>");
    }
    try buf.appendSlice(arena, "</tbody></table><div class=\"table-foot\"><span>Showing ");
    try buf.print(arena, "{d}", .{shown});
    try buf.appendSlice(arena, " out of ");
    try buf.print(arena, "{d}", .{total});
    try buf.appendSlice(arena, " items</span><span>");
    if (current > 1) {
        try buf.appendSlice(arena, "<a href=\"/publishes?page=");
        try buf.print(arena, "{d}", .{current - 1});
        try buf.appendSlice(arena, "\">Previous</a> ");
    }
    try buf.print(arena, "{d} / {d}", .{ current, pages });
    if (current < pages) {
        try buf.appendSlice(arena, " <a href=\"/publishes?page=");
        try buf.print(arena, "{d}", .{current + 1});
        try buf.appendSlice(arena, "\">Next</a>");
    }
    try buf.appendSlice(arena, "</span></div></section>");
    return buf.toOwnedSlice(arena);
}

pub fn detail(arena: std.mem.Allocator, deployment: projects.Deployment) ![]const u8 {
    var buf: std.ArrayList(u8) = .empty;
    try buf.appendSlice(arena, "<section class=\"card\"><h1>");
    try http.appendEscaped(&buf, arena, deployment.update);
    try buf.appendSlice(arena, "</h1><p>");
    try buf.appendSlice(arena, projects.statusLabel(deployment.status));
    try buf.appendSlice(arena, "</p><p>Commit: ");
    try http.appendEscaped(&buf, arena, if (deployment.commit_message.len == 0) "—" else deployment.commit_message);
    try buf.appendSlice(arena, "</p><p>Author: ");
    try http.appendEscaped(&buf, arena, if (deployment.author.len == 0) "—" else deployment.author);
    try buf.appendSlice(arena, "</p><h2>Details</h2><h3>Failed pages</h3>");
    try writeList(&buf, arena, deployment.failed_pages);
    try buf.appendSlice(arena, "<h3>Skipped from search</h3>");
    try writeList(&buf, arena, deployment.skipped_pages);
    try buf.appendSlice(arena, "<h2>Build log</h2><pre id=\"build-log\">");
    try http.appendEscaped(&buf, arena, deployment.log);
    try buf.appendSlice(arena, "</pre>");
    if (std.mem.eql(u8, deployment.status, "building")) {
        try buf.appendSlice(arena, "<script>const log=document.getElementById('build-log');setInterval(async()=>{const r=await fetch('/publishes/deployments/");
        try buf.appendSlice(arena, deployment.id);
        try buf.appendSlice(arena, "/log');log.textContent=await r.text();},500);</script>");
    }
    try buf.appendSlice(arena, "<p><a href=\"/publishes\">Back to Publishes</a></p></section>");
    return buf.toOwnedSlice(arena);
}

fn writeList(buf: *std.ArrayList(u8), arena: std.mem.Allocator, text: []const u8) !void {
    if (text.len == 0) {
        try buf.appendSlice(arena, "<p class=\"muted\">None</p>");
        return;
    }
    try buf.appendSlice(arena, "<ul>");
    var it = std.mem.splitScalar(u8, text, '\n');
    var n: usize = 0;
    while (it.next()) |line| {
        if (line.len == 0 or n >= 10) continue;
        try buf.appendSlice(arena, "<li>");
        try http.appendEscaped(buf, arena, line);
        try buf.appendSlice(arena, "</li>");
        n += 1;
    }
    try buf.appendSlice(arena, "</ul>");
}

fn relativeTime(created_at: []const u8) []const u8 {
    _ = created_at;
    _ = store_mod.nowSecs;
    return "just now";
}

test "overview shows card, columns, and first publish text" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var src = std.testing.tmpDir(.{});
    defer src.cleanup();
    try src.dir.writeFile(io, .{
        .sub_path = "docs.json",
        .data =
        \\{"theme":"mint","name":"T","colors":{"primary":"#0D9373"},"navigation":{"pages":["index"]}}
        ,
    });
    try src.dir.writeFile(io, .{ .sub_path = "index.mdx", .data = "---\ntitle: Hello\n---\nHi.\n" });
    var data = std.testing.tmpDir(.{});
    defer data.cleanup();
    const cwd = try std.process.currentPathAlloc(io, gpa);
    defer gpa.free(cwd);
    const src_path = try std.fs.path.join(gpa, &.{ cwd, ".zig-cache", "tmp", &src.sub_path });
    defer gpa.free(src_path);
    const data_path = try std.fs.path.join(gpa, &.{ cwd, ".zig-cache", "tmp", &data.sub_path });
    defer gpa.free(data_path);
    var catalog = try projects.Catalog.open(io, gpa, data_path);
    defer catalog.deinit();
    try catalog.createAndBuild("Sample", "sample", "local", src_path, "", "main", "");
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const html = try overview(arena.allocator(), &catalog, "csrf", 1);
    try std.testing.expect(std.mem.find(u8, html, "Visit site") != null);
    try std.testing.expect(std.mem.find(u8, html, "Set up Git repository") != null);
    try std.testing.expect(std.mem.find(u8, html, ">Update<") != null);
    try std.testing.expect(std.mem.find(u8, html, ">Changes<") != null);
    try std.testing.expect(std.mem.find(u8, html, ">Status<") != null);
    try std.testing.expect(std.mem.find(u8, html, ">Time<") != null);
    try std.testing.expect(std.mem.find(u8, html, "Manual update") != null);
    try std.testing.expect(std.mem.find(u8, html, "Creating your site") != null);
    try std.testing.expect(std.mem.find(u8, html, "Successful") != null);
    try std.testing.expect(std.mem.find(u8, html, "Showing 1 out of 1 items") != null);
    try std.testing.expect(std.mem.find(u8, html, "/sites/sample/") != null);
}
