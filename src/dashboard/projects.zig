const std = @import("std");
const pipeline = @import("../pipeline.zig");
const store_mod = @import("store.zig");

pub const Project = struct {
    id: []const u8,
    name: []const u8,
    slug: []const u8,
    source: []const u8,
    local_path: []const u8,
    git_url: []const u8,
    branch: []const u8,
    content_dir: []const u8,
    live_deployment_id: []const u8,
    created_at: []const u8,
    token: []const u8 = "",
    webhook_secret: []const u8 = "",
    queued: bool = false,
};

pub const Deployment = struct {
    id: []const u8,
    project_id: []const u8,
    status: []const u8,
    artifact_path: []const u8,
    message: []const u8,
    created_at: []const u8,
    update: []const u8 = "Manual update",
    changes: []const u8 = "—",
    commit_message: []const u8 = "",
    author: []const u8 = "",
    log: []const u8 = "",
    failed_pages: []const u8 = "",
    skipped_pages: []const u8 = "",
};

pub const Catalog = struct {
    io: std.Io,
    gpa: std.mem.Allocator,
    arena: std.heap.ArenaAllocator,
    dir_path: []const u8,
    dir: std.Io.Dir,
    projects: []Project,
    deployments: []Deployment,
    building: bool,

    pub fn open(io: std.Io, gpa: std.mem.Allocator, dir_path: []const u8) !Catalog {
        var dir = try std.Io.Dir.cwd().openDir(io, dir_path, .{});
        errdefer dir.close(io);
        var catalog = Catalog{
            .io = io,
            .gpa = gpa,
            .arena = std.heap.ArenaAllocator.init(gpa),
            .dir_path = dir_path,
            .dir = dir,
            .projects = &.{},
            .deployments = &.{},
            .building = false,
        };
        errdefer catalog.arena.deinit();
        try catalog.reload();
        return catalog;
    }

    pub fn deinit(self: *Catalog) void {
        self.dir.close(self.io);
        self.arena.deinit();
    }

    pub fn findBySlug(self: *const Catalog, slug: []const u8) ?*const Project {
        for (self.projects) |*project| {
            if (std.mem.eql(u8, project.slug, slug)) return project;
        }
        return null;
    }

    pub fn liveArtifact(self: *const Catalog, project: *const Project) ?[]const u8 {
        if (project.live_deployment_id.len == 0) return null;
        for (self.deployments) |deployment| {
            if (std.mem.eql(u8, deployment.id, project.live_deployment_id) and std.mem.eql(u8, deployment.status, "succeeded")) {
                return deployment.artifact_path;
            }
        }
        return null;
    }

    pub fn findDeployment(self: *const Catalog, id: []const u8) ?*const Deployment {
        for (self.deployments) |*deployment| {
            if (std.mem.eql(u8, deployment.id, id)) return deployment;
        }
        return null;
    }

    pub fn latestDeployment(self: *const Catalog, project_id: []const u8) ?*const Deployment {
        var found: ?*const Deployment = null;
        for (self.deployments) |*deployment| {
            if (std.mem.eql(u8, deployment.project_id, project_id)) found = deployment;
        }
        return found;
    }

    pub fn createAndBuild(self: *Catalog, name: []const u8, slug: []const u8, source: []const u8, local_path: []const u8, git_url: []const u8, branch: []const u8, content_dir: []const u8) !void {
        if (!validSlug(slug)) return error.InvalidSlug;
        if (self.findBySlug(slug) != null) return error.SlugTaken;
        if (!std.mem.eql(u8, source, "local") and !std.mem.eql(u8, source, "git")) return error.InvalidSource;
        const arena = self.arena.allocator();
        const now = store_mod.nowSecs(self.io);
        const project = Project{
            .id = try store_mod.randomHex(self.io, arena, 16),
            .name = try arena.dupe(u8, name),
            .slug = try arena.dupe(u8, slug),
            .source = try arena.dupe(u8, source),
            .local_path = try arena.dupe(u8, local_path),
            .git_url = try arena.dupe(u8, git_url),
            .branch = try arena.dupe(u8, if (branch.len == 0) "main" else branch),
            .content_dir = try arena.dupe(u8, content_dir),
            .live_deployment_id = "",
            .created_at = try store_mod.formatTime(arena, now),
            .token = "",
            .webhook_secret = try store_mod.randomToken(self.io, arena, 32),
            .queued = false,
        };
        if (std.mem.eql(u8, source, "local")) {
            const found = pipeline.discover(self.io, self.gpa, local_path) catch return error.DocsNotFound;
            self.gpa.free(found);
        }
        var next = try self.gpa.alloc(Project, self.projects.len + 1);
        defer self.gpa.free(next);
        @memcpy(next[0..self.projects.len], self.projects);
        next[self.projects.len] = project;
        self.projects = try arena.dupe(Project, next);
        try self.write();
        try self.buildSlug(slug);
    }

    pub fn startBuild(self: *Catalog, slug: []const u8) !void {
        if (self.findBySlug(slug) == null) return error.UnknownProject;
        if (self.building) {
            for (self.projects) |*project| {
                if (!std.mem.eql(u8, project.slug, slug)) continue;
                project.queued = true;
                try self.write();
                return;
            }
        }
        self.building = true;
        const owned = try self.gpa.dupe(u8, slug);
        const thread = std.Thread.spawn(.{}, runBuild, .{ self, owned }) catch |err| {
            self.building = false;
            self.gpa.free(owned);
            return err;
        };
        thread.detach();
    }

    pub fn buildSlug(self: *Catalog, slug: []const u8) !void {
        const project = self.findBySlug(slug) orelse return error.UnknownProject;
        if (self.building) return error.BuildInProgress;
        self.building = true;
        defer self.building = false;
        try self.buildNow(project.slug);
    }

    fn buildNow(self: *Catalog, slug: []const u8) !void {
        const project = self.findBySlug(slug) orelse return error.UnknownProject;
        const arena = self.arena.allocator();
        const deployment_id = try store_mod.randomHex(self.io, arena, 16);
        const artifact = try std.fmt.allocPrint(arena, "{s}/builds/{s}/{s}", .{ self.dir_path, project.slug, deployment_id });
        const now = store_mod.nowSecs(self.io);
        const first = self.latestDeployment(project.id) == null;
        try self.record(project.id, deployment_id, "building", artifact, "", now, if (first) "Creating your site" else "Manual update");
        try appendLog(self, deployment_id, "Build started\n");

        const root = self.resolveRoot(project) catch |err| {
            try appendLog(self, deployment_id, @errorName(err));
            try finish(self, deployment_id, "failed", @errorName(err), "", "");
            return;
        };
        try appendLog(self, deployment_id, "Building site\n");
        var site = pipeline.build(self.io, self.gpa, root, false) catch |err| {
            try appendLog(self, deployment_id, @errorName(err));
            try finish(self, deployment_id, "failed", @errorName(err), "", "");
            return;
        };
        defer site.deinit();
        const issues = try collectIssues(arena, site.diagnostics);
        if (site.hasErrors() and site.page_count == 0) {
            try appendLog(self, deployment_id, "Build failed\n");
            try finish(self, deployment_id, "failed", "build errors", issues.failed, issues.skipped);
            return;
        }
        pipeline.emit(site, self.io, artifact) catch |err| {
            try appendLog(self, deployment_id, @errorName(err));
            try finish(self, deployment_id, "failed", @errorName(err), issues.failed, issues.skipped);
            return;
        };
        const status: []const u8 = if (site.hasErrors()) "partially_failed" else "succeeded";
        try appendLog(self, deployment_id, "Build finished\n");
        try finish(self, deployment_id, status, if (site.hasErrors()) "build errors" else "", issues.failed, issues.skipped);
        try self.setLive(project.slug, deployment_id);
    }

    fn resolveRoot(self: *Catalog, project: *const Project) ![]const u8 {
        const arena = self.arena.allocator();
        var base: []const u8 = project.local_path;
        if (std.mem.eql(u8, project.source, "git")) {
            const checkout = try std.fmt.allocPrint(arena, "{s}/sources/{s}", .{ self.dir_path, project.slug });
            try fetchGit(self.io, self.gpa, project.git_url, project.branch, project.token, checkout);
            base = checkout;
        }
        if (project.content_dir.len != 0) {
            if (std.mem.indexOf(u8, project.content_dir, "..") != null) return error.InvalidContentDir;
            base = try std.fs.path.join(arena, &.{ base, project.content_dir });
        }
        return pipeline.discover(self.io, arena, base);
    }

    fn record(self: *Catalog, project_id: []const u8, id: []const u8, status: []const u8, artifact: []const u8, err: []const u8, now: i64, update: []const u8) !void {
        const arena = self.arena.allocator();
        const deployment = Deployment{
            .id = id,
            .project_id = try arena.dupe(u8, project_id),
            .status = try arena.dupe(u8, status),
            .artifact_path = artifact,
            .message = try arena.dupe(u8, err),
            .created_at = try store_mod.formatTime(arena, now),
            .update = try arena.dupe(u8, update),
            .changes = "—",
            .commit_message = "",
            .author = "",
            .log = "",
            .failed_pages = "",
            .skipped_pages = "",
        };
        var next = try self.gpa.alloc(Deployment, self.deployments.len + 1);
        defer self.gpa.free(next);
        @memcpy(next[0..self.deployments.len], self.deployments);
        next[self.deployments.len] = deployment;
        self.deployments = try arena.dupe(Deployment, next);
        try self.write();
    }

    fn setLive(self: *Catalog, slug: []const u8, deployment_id: []const u8) !void {
        for (self.projects) |*project| {
            if (!std.mem.eql(u8, project.slug, slug)) continue;
            project.live_deployment_id = deployment_id;
            try self.write();
            return;
        }
    }

    fn reload(self: *Catalog) !void {
        _ = self.arena.reset(.retain_capacity);
        self.projects = &.{};
        self.deployments = &.{};
        const text = self.dir.readFileAlloc(self.io, "projects.json", self.gpa, .limited(4 * 1024 * 1024)) catch |err| switch (err) {
            error.FileNotFound => return,
            else => return err,
        };
        defer self.gpa.free(text);
        const arena = self.arena.allocator();
        const root = std.json.parseFromSliceLeaky(std.json.Value, arena, text, .{}) catch return error.Corrupt;
        const projects_v = jsonGet(root, "projects") orelse return error.Corrupt;
        const deployments_v = jsonGet(root, "deployments") orelse return error.Corrupt;
        if (projects_v != .array or deployments_v != .array) return error.Corrupt;
        var projects = try arena.alloc(Project, projects_v.array.items.len);
        for (projects_v.array.items, 0..) |item, i| {
            projects[i] = .{
                .id = jsonString(item, "id") orelse return error.Corrupt,
                .name = jsonString(item, "name") orelse return error.Corrupt,
                .slug = jsonString(item, "slug") orelse return error.Corrupt,
                .source = jsonString(item, "source") orelse return error.Corrupt,
                .local_path = jsonString(item, "local_path") orelse "",
                .git_url = jsonString(item, "git_url") orelse "",
                .branch = jsonString(item, "branch") orelse "main",
                .content_dir = jsonString(item, "content_dir") orelse "",
                .live_deployment_id = jsonString(item, "live_deployment_id") orelse "",
                .created_at = jsonString(item, "created_at") orelse return error.Corrupt,
                .token = jsonString(item, "token") orelse "",
                .webhook_secret = jsonString(item, "webhook_secret") orelse "",
                .queued = jsonBool(item, "queued") orelse false,
            };
        }
        var deployments = try arena.alloc(Deployment, deployments_v.array.items.len);
        for (deployments_v.array.items, 0..) |item, i| {
            deployments[i] = .{
                .id = jsonString(item, "id") orelse return error.Corrupt,
                .project_id = jsonString(item, "project_id") orelse return error.Corrupt,
                .status = jsonString(item, "status") orelse return error.Corrupt,
                .artifact_path = jsonString(item, "artifact_path") orelse return error.Corrupt,
                .message = jsonString(item, "error") orelse "",
                .created_at = jsonString(item, "created_at") orelse return error.Corrupt,
                .update = jsonString(item, "update") orelse "Manual update",
                .changes = jsonString(item, "changes") orelse "—",
                .commit_message = jsonString(item, "commit_message") orelse "",
                .author = jsonString(item, "author") orelse "",
                .log = jsonString(item, "log") orelse "",
                .failed_pages = jsonString(item, "failed_pages") orelse "",
                .skipped_pages = jsonString(item, "skipped_pages") orelse "",
            };
        }
        self.projects = projects;
        self.deployments = deployments;
    }

    fn write(self: *Catalog) !void {
        var aw: std.Io.Writer.Allocating = .init(self.gpa);
        defer aw.deinit();
        const w = &aw.writer;
        try w.writeAll("{\n  \"projects\": [\n");
        for (self.projects, 0..) |project, i| {
            if (i != 0) try w.writeAll(",\n");
            try w.writeAll("    {\"id\": ");
            try writeJsonString(w, project.id);
            try w.writeAll(", \"name\": ");
            try writeJsonString(w, project.name);
            try w.writeAll(", \"slug\": ");
            try writeJsonString(w, project.slug);
            try w.writeAll(", \"source\": ");
            try writeJsonString(w, project.source);
            try w.writeAll(", \"local_path\": ");
            try writeJsonString(w, project.local_path);
            try w.writeAll(", \"git_url\": ");
            try writeJsonString(w, project.git_url);
            try w.writeAll(", \"branch\": ");
            try writeJsonString(w, project.branch);
            try w.writeAll(", \"content_dir\": ");
            try writeJsonString(w, project.content_dir);
            try w.writeAll(", \"live_deployment_id\": ");
            try writeJsonString(w, project.live_deployment_id);
            try w.writeAll(", \"created_at\": ");
            try writeJsonString(w, project.created_at);
            try w.writeAll(", \"token\": ");
            try writeJsonString(w, project.token);
            try w.writeAll(", \"webhook_secret\": ");
            try writeJsonString(w, project.webhook_secret);
            try w.writeAll(", \"queued\": ");
            try w.writeAll(if (project.queued) "true" else "false");
            try w.writeAll("}");
        }
        try w.writeAll("\n  ],\n  \"deployments\": [\n");
        for (self.deployments, 0..) |deployment, i| {
            if (i != 0) try w.writeAll(",\n");
            try w.writeAll("    {\"id\": ");
            try writeJsonString(w, deployment.id);
            try w.writeAll(", \"project_id\": ");
            try writeJsonString(w, deployment.project_id);
            try w.writeAll(", \"status\": ");
            try writeJsonString(w, deployment.status);
            try w.writeAll(", \"artifact_path\": ");
            try writeJsonString(w, deployment.artifact_path);
            try w.writeAll(", \"error\": ");
            try writeJsonString(w, deployment.message);
            try w.writeAll(", \"created_at\": ");
            try writeJsonString(w, deployment.created_at);
            try w.writeAll(", \"update\": ");
            try writeJsonString(w, deployment.update);
            try w.writeAll(", \"changes\": ");
            try writeJsonString(w, deployment.changes);
            try w.writeAll(", \"commit_message\": ");
            try writeJsonString(w, deployment.commit_message);
            try w.writeAll(", \"author\": ");
            try writeJsonString(w, deployment.author);
            try w.writeAll(", \"log\": ");
            try writeJsonString(w, deployment.log);
            try w.writeAll(", \"failed_pages\": ");
            try writeJsonString(w, deployment.failed_pages);
            try w.writeAll(", \"skipped_pages\": ");
            try writeJsonString(w, deployment.skipped_pages);
            try w.writeAll("}");
        }
        try w.writeAll("\n  ]\n}\n");
        var atomic = try self.dir.createFileAtomic(self.io, "projects.json", .{ .replace = true });
        defer atomic.deinit(self.io);
        try atomic.file.writeStreamingAll(self.io, aw.written());
        try atomic.file.sync(self.io);
        try atomic.replace(self.io);
    }
};

fn runBuild(catalog: *Catalog, slug: []u8) void {
    defer catalog.gpa.free(slug);
    catalog.buildNow(slug) catch {};
    catalog.building = false;
    for (catalog.projects) |*project| {
        if (!project.queued) continue;
        project.queued = false;
        catalog.write() catch {};
        catalog.startBuild(project.slug) catch {};
        break;
    }
}

const Issues = struct { failed: []const u8, skipped: []const u8 };

fn collectIssues(arena: std.mem.Allocator, diagnostics: []const @import("../config.zig").Diagnostic) !Issues {
    var failed: std.ArrayList(u8) = .empty;
    var skipped: std.ArrayList(u8) = .empty;
    var failed_n: usize = 0;
    var skipped_n: usize = 0;
    for (diagnostics) |item| {
        if (item.severity == .@"error" and failed_n < 10) {
            if (failed.items.len != 0) try failed.append(arena, '\n');
            try failed.appendSlice(arena, item.message);
            failed_n += 1;
        } else if (std.mem.indexOf(u8, item.message, "search") != null and skipped_n < 10) {
            if (skipped.items.len != 0) try skipped.append(arena, '\n');
            try skipped.appendSlice(arena, item.message);
            skipped_n += 1;
        }
    }
    return .{ .failed = failed.items, .skipped = skipped.items };
}

fn appendLog(self: *Catalog, id: []const u8, line: []const u8) !void {
    const arena = self.arena.allocator();
    for (self.deployments) |*deployment| {
        if (!std.mem.eql(u8, deployment.id, id)) continue;
        deployment.log = try std.fmt.allocPrint(arena, "{s}{s}", .{ deployment.log, line });
        try self.write();
        return;
    }
}

fn finish(self: *Catalog, id: []const u8, status: []const u8, message: []const u8, failed: []const u8, skipped: []const u8) !void {
    const arena = self.arena.allocator();
    for (self.deployments) |*deployment| {
        if (!std.mem.eql(u8, deployment.id, id)) continue;
        deployment.status = try arena.dupe(u8, status);
        deployment.message = try arena.dupe(u8, message);
        deployment.failed_pages = try arena.dupe(u8, failed);
        deployment.skipped_pages = try arena.dupe(u8, skipped);
        try self.write();
        return;
    }
}

pub fn statusLabel(status: []const u8) []const u8 {
    if (std.mem.eql(u8, status, "building")) return "Updating";
    if (std.mem.eql(u8, status, "succeeded")) return "Successful";
    if (std.mem.eql(u8, status, "partially_failed")) return "Partially failed";
    if (std.mem.eql(u8, status, "failed")) return "Failed";
    return status;
}

fn authenticatedUrl(gpa: std.mem.Allocator, url: []const u8, token: []const u8) ![]u8 {
    if (token.len == 0 or !std.mem.startsWith(u8, url, "https://")) return gpa.dupe(u8, url);
    return std.fmt.allocPrint(gpa, "https://x-access-token:{s}@{s}", .{ token, url["https://".len..] });
}

pub fn saveGitSettings(self: *Catalog, slug: []const u8, git_url: []const u8, branch: []const u8, content_dir: []const u8, token: []const u8) !void {
    const arena = self.arena.allocator();
    var dir = std.mem.trim(u8, content_dir, " \t\r\n");
    while (dir.len > 0 and dir[dir.len - 1] == '/') dir = dir[0 .. dir.len - 1];
    if (std.mem.indexOf(u8, dir, "..") != null) return error.InvalidContentDir;
    for (self.projects) |*project| {
        if (!std.mem.eql(u8, project.slug, slug)) continue;
        project.git_url = try arena.dupe(u8, git_url);
        project.branch = try arena.dupe(u8, if (branch.len == 0) "main" else branch);
        project.content_dir = try arena.dupe(u8, dir);
        if (token.len != 0) project.token = try arena.dupe(u8, token);
        if (git_url.len != 0) project.source = "git";
        if (project.webhook_secret.len < 32) project.webhook_secret = try store_mod.randomToken(self.io, arena, 32);
        try self.write();
        return;
    }
    return error.UnknownProject;
}

fn jsonBool(v: std.json.Value, key: []const u8) ?bool {
    const value = jsonGet(v, key) orelse return null;
    return switch (value) {
        .bool => |b| b,
        else => null,
    };
}

pub fn validSlug(slug: []const u8) bool {
    if (slug.len == 0 or slug.len > 63) return false;
    for (slug) |c| {
        if (!(std.ascii.isLower(c) or std.ascii.isDigit(c) or c == '-')) return false;
    }
    return true;
}

fn fetchGit(io: std.Io, gpa: std.mem.Allocator, url: []const u8, branch: []const u8, token: []const u8, dest: []const u8) !void {
    std.Io.Dir.cwd().deleteTree(io, dest) catch {};
    if (std.fs.path.dirname(dest)) |parent| try std.Io.Dir.cwd().createDirPath(io, parent);
    const clone_url = try authenticatedUrl(gpa, url, token);
    defer gpa.free(clone_url);
    const result = try std.process.run(gpa, io, .{
        .argv = &.{ "git", "clone", "--depth", "1", "--branch", branch, clone_url, dest },
        .stdout_limit = .limited(64 * 1024),
        .stderr_limit = .limited(64 * 1024),
    });
    defer gpa.free(result.stdout);
    defer gpa.free(result.stderr);
    switch (result.term) {
        .exited => |code| if (code != 0) return error.GitFetchFailed,
        else => return error.GitFetchFailed,
    }
}

fn jsonGet(v: std.json.Value, key: []const u8) ?std.json.Value {
    return switch (v) {
        .object => |o| o.get(key),
        else => null,
    };
}

fn jsonString(v: std.json.Value, key: []const u8) ?[]const u8 {
    const value = jsonGet(v, key) orelse return null;
    return switch (value) {
        .string => |s| s,
        else => null,
    };
}

fn writeJsonString(w: *std.Io.Writer, s: []const u8) !void {
    try w.writeByte('"');
    for (s) |c| switch (c) {
        '"' => try w.writeAll("\\\""),
        '\\' => try w.writeAll("\\\\"),
        '\n' => try w.writeAll("\\n"),
        else => try w.writeByte(c),
    };
    try w.writeByte('"');
}

fn tmpPath(gpa: std.mem.Allocator, io: std.Io, tmp: *std.testing.TmpDir) ![]u8 {
    const cwd = try std.process.currentPathAlloc(io, gpa);
    defer gpa.free(cwd);
    return std.fs.path.join(gpa, &.{ cwd, ".zig-cache", "tmp", &tmp.sub_path });
}

fn writeSample(io: std.Io, tmp: *std.testing.TmpDir) !void {
    try tmp.dir.writeFile(io, .{
        .sub_path = "docs.json",
        .data =
        \\{"theme":"mint","name":"T","colors":{"primary":"#0D9373"},"navigation":{"pages":["index"]},"redirects":[{"source":"/old","destination":"/"}]}
        ,
    });
    try tmp.dir.writeFile(io, .{
        .sub_path = "index.mdx",
        .data =
        \\---
        \\title: Hello
        \\---
        \\OpenMint sample.
        ,
    });
}

test "slug rules" {
    try std.testing.expect(validSlug("sample-docs"));
    try std.testing.expect(!validSlug(""));
    try std.testing.expect(!validSlug("Sample"));
    try std.testing.expect(!validSlug("has_underscore"));
}

test "local project builds and matches pipeline output" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var src = std.testing.tmpDir(.{});
    defer src.cleanup();
    try writeSample(io, &src);
    var data = std.testing.tmpDir(.{});
    defer data.cleanup();
    const src_path = try tmpPath(gpa, io, &src);
    defer gpa.free(src_path);
    const data_path = try tmpPath(gpa, io, &data);
    defer gpa.free(data_path);

    var catalog = try Catalog.open(io, gpa, data_path);
    defer catalog.deinit();
    try catalog.createAndBuild("Sample", "sample", "local", src_path, "", "", "");
    const project = catalog.findBySlug("sample").?;
    try std.testing.expectEqualStrings("main", project.branch);
    const artifact = catalog.liveArtifact(project).?;

    var site = try pipeline.build(io, gpa, src_path, false);
    defer site.deinit();
    const built = site.files.get("index.html").?;
    const served_path = try std.fs.path.join(gpa, &.{ artifact, "index.html" });
    defer gpa.free(served_path);
    const served = try std.Io.Dir.cwd().readFileAlloc(io, served_path, gpa, .limited(1024 * 1024));
    defer gpa.free(served);
    try std.testing.expectEqualStrings(built, served);
}

test "failed rebuild keeps the previous live artifact" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var src = std.testing.tmpDir(.{});
    defer src.cleanup();
    try writeSample(io, &src);
    var data = std.testing.tmpDir(.{});
    defer data.cleanup();
    const src_path = try tmpPath(gpa, io, &src);
    defer gpa.free(src_path);
    const data_path = try tmpPath(gpa, io, &data);
    defer gpa.free(data_path);

    var catalog = try Catalog.open(io, gpa, data_path);
    defer catalog.deinit();
    try catalog.createAndBuild("Sample", "sample", "local", src_path, "", "main", "");
    const first = catalog.findBySlug("sample").?.live_deployment_id;
    try src.dir.deleteFile(io, "docs.json");
    try catalog.buildSlug("sample");
    const project = catalog.findBySlug("sample").?;
    try std.testing.expectEqualStrings(first, project.live_deployment_id);
    const latest = catalog.latestDeployment(project.id).?;
    try std.testing.expectEqualStrings("failed", latest.status);
}
