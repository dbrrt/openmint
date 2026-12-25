const std = @import("std");
const pipeline = @import("../pipeline.zig");
const store_mod = @import("store.zig");
const Vault = @import("vault.zig").Vault;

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
    /// What the queued build is called in the list of publishes.
    queued_update: []const u8 = manual_update,
};

pub const manual_update = "Manual update";
pub const git_push = "Git push";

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

/// Projects and their builds. One thread builds while others answer requests, so
/// `mutex` is held to read or change the lists. Functions say when they take it
/// themselves; the others expect it held. Texts live as long as the catalog.
pub const Catalog = struct {
    io: std.Io,
    gpa: std.mem.Allocator,
    arena: std.heap.ArenaAllocator,
    dir_path: []const u8,
    dir: std.Io.Dir,
    projects: []Project,
    deployments: []Deployment,
    building: bool,
    vault: Vault,
    mutex: std.Io.Mutex = .init,
    worker: ?std.Thread = null,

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
            .vault = try Vault.open(io, dir),
        };
        errdefer catalog.arena.deinit();
        try catalog.reload();
        return catalog;
    }

    /// Waits for a running build.
    pub fn deinit(self: *Catalog) void {
        self.wait();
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
            if (std.mem.eql(u8, deployment.id, project.live_deployment_id) and isPublished(deployment.status)) {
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

    pub fn create(self: *Catalog, name: []const u8, slug: []const u8, source: []const u8, local_path: []const u8, git_url: []const u8, branch: []const u8, content_dir: []const u8) !void {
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
    }

    /// Builds in the background, or after the running build.
    pub fn startBuild(self: *Catalog, slug: []const u8, update: []const u8) !void {
        const project = self.findBySlug(slug) orelse return error.UnknownProject;
        if (self.building) {
            for (self.projects) |*item| {
                if (!std.mem.eql(u8, item.slug, slug)) continue;
                item.queued = true;
                item.queued_update = try self.arena.allocator().dupe(u8, update);
            }
            return self.write();
        }
        // `building` is off, so an earlier worker is done or about to return.
        if (self.worker) |worker| worker.join();
        self.worker = null;
        self.building = true;
        errdefer self.building = false;
        self.worker = try std.Thread.spawn(.{}, work, .{ self, Job{ .slug = project.slug, .update = try self.arena.allocator().dupe(u8, update) } });
    }

    /// Starts what was queued when the server stopped.
    pub fn resumeQueued(self: *Catalog) !void {
        const job = (try self.takeQueued()) orelse return;
        try self.startBuild(job.slug, job.update);
    }

    /// Returns when no build runs. Takes the lock.
    pub fn wait(self: *Catalog) void {
        self.lock();
        const worker = self.worker;
        self.worker = null;
        self.unlock();
        if (worker) |thread| thread.join();
    }

    /// Builds and returns when done. Takes the lock.
    pub fn buildSlug(self: *Catalog, slug: []const u8) !void {
        {
            self.lock();
            defer self.unlock();
            if (self.building) return error.BuildInProgress;
            self.building = true;
        }
        defer {
            self.lock();
            self.building = false;
            self.unlock();
        }
        try self.build(.{ .slug = slug, .update = manual_update });
    }

    fn lock(self: *Catalog) void {
        self.mutex.lockUncancelable(self.io);
    }

    fn unlock(self: *Catalog) void {
        self.mutex.unlock(self.io);
    }

    const Job = struct { slug: []const u8, update: []const u8 };

    /// The builder thread: `first`, then whatever was queued meanwhile.
    fn work(self: *Catalog, first: Job) void {
        var job = first;
        while (true) {
            self.build(job) catch |err| std.debug.print("openmint: build of {s} stopped: {s}\n", .{ job.slug, @errorName(err) });
            self.lock();
            defer self.unlock();
            job = (self.takeQueued() catch null) orelse {
                self.building = false;
                return;
            };
        }
    }

    fn takeQueued(self: *Catalog) !?Job {
        for (self.projects) |*project| {
            if (!project.queued) continue;
            project.queued = false;
            try self.write();
            return .{ .slug = project.slug, .update = project.queued_update };
        }
        return null;
    }

    const Outcome = struct {
        status: []const u8,
        message: []const u8 = "",
        issues: Issues = .{ .failed = "", .skipped = "" },
        commit: Commit = .{},
    };

    /// Takes the lock, but not while it fetches and builds.
    fn build(self: *Catalog, job: Job) !void {
        var scratch_state = std.heap.ArenaAllocator.init(self.gpa);
        defer scratch_state.deinit();
        const scratch = scratch_state.allocator();

        self.lock();
        const started = self.begin(job);
        self.unlock();
        const project, const deployment = try started;

        var commit: Commit = .{};
        var outcome = self.produce(scratch, project, deployment, &commit) catch |err| failed: {
            self.log(deployment.id, @errorName(err)) catch {};
            break :failed Outcome{ .status = "failed", .message = @errorName(err) };
        };
        outcome.commit = commit;

        self.lock();
        defer self.unlock();
        try self.finish(project.slug, deployment.id, outcome);
    }

    fn begin(self: *Catalog, job: Job) !struct { Project, Deployment } {
        const project = self.findBySlug(job.slug) orelse return error.UnknownProject;
        const arena = self.arena.allocator();
        const id = try store_mod.randomHex(self.io, arena, 16);
        const deployment = Deployment{
            .id = id,
            .project_id = project.id,
            .status = "building",
            .artifact_path = try std.fmt.allocPrint(arena, "{s}/builds/{s}/{s}", .{ self.dir_path, project.slug, id }),
            .message = "",
            .created_at = try store_mod.formatTime(arena, store_mod.nowSecs(self.io)),
            .update = if (self.latestDeployment(project.id) == null) "Creating your site" else job.update,
            .log = "Build started\n",
        };
        const next = try arena.alloc(Deployment, self.deployments.len + 1);
        @memcpy(next[0..self.deployments.len], self.deployments);
        next[self.deployments.len] = deployment;
        self.deployments = next;
        try self.write();
        return .{ project.*, deployment };
    }

    fn produce(self: *Catalog, scratch: std.mem.Allocator, project: Project, deployment: Deployment, commit: *Commit) !Outcome {
        const root = try self.resolveRoot(scratch, project, commit);
        try self.log(deployment.id, "Building site\n");
        var site = try pipeline.build(self.io, self.gpa, root, false);
        defer site.deinit();
        const issues = try collectIssues(scratch, site.diagnostics);
        if (site.hasErrors() and site.page_count == 0) {
            try self.log(deployment.id, "Build failed\n");
            return .{ .status = "failed", .message = "build errors", .issues = issues };
        }
        try pipeline.emit(site, self.io, deployment.artifact_path);
        try self.log(deployment.id, "Build finished\n");
        if (site.hasErrors()) return .{ .status = "partially_failed", .message = "build errors", .issues = issues };
        return .{ .status = "succeeded", .issues = issues };
    }

    fn resolveRoot(self: *Catalog, arena: std.mem.Allocator, project: Project, commit: *Commit) ![]const u8 {
        var base: []const u8 = project.local_path;
        if (std.mem.eql(u8, project.source, "git")) {
            const checkout = try std.fmt.allocPrint(arena, "{s}/sources/{s}", .{ self.dir_path, project.slug });
            const auth_file = try std.fmt.allocPrint(arena, "{s}/git-auth-{s}", .{ self.dir_path, project.slug });
            try fetchGit(self.io, arena, project.git_url, project.branch, project.token, auth_file, checkout);
            commit.* = readCommit(self.io, arena, checkout) catch .{};
            base = checkout;
        }
        if (project.content_dir.len != 0) {
            if (std.mem.indexOf(u8, project.content_dir, "..") != null) return error.InvalidContentDir;
            base = try std.fs.path.join(arena, &.{ base, project.content_dir });
        }
        return pipeline.discover(self.io, arena, base);
    }

    /// Adds to the build log. Takes the lock.
    fn log(self: *Catalog, id: []const u8, line: []const u8) !void {
        self.lock();
        defer self.unlock();
        const deployment = self.deploymentPtr(id) orelse return;
        deployment.log = try std.fmt.allocPrint(self.arena.allocator(), "{s}{s}", .{ deployment.log, line });
        try self.write();
    }

    fn finish(self: *Catalog, slug: []const u8, id: []const u8, outcome: Outcome) !void {
        const arena = self.arena.allocator();
        const deployment = self.deploymentPtr(id) orelse return;
        deployment.status = outcome.status;
        deployment.message = try arena.dupe(u8, outcome.message);
        deployment.failed_pages = try arena.dupe(u8, outcome.issues.failed);
        deployment.skipped_pages = try arena.dupe(u8, outcome.issues.skipped);
        deployment.commit_message = try arena.dupe(u8, outcome.commit.message);
        deployment.author = try arena.dupe(u8, outcome.commit.author);
        if (isPublished(outcome.status)) for (self.projects) |*project| {
            if (std.mem.eql(u8, project.slug, slug)) project.live_deployment_id = deployment.id;
        };
        try self.write();
    }

    fn deploymentPtr(self: *Catalog, id: []const u8) ?*Deployment {
        for (self.deployments) |*deployment| if (std.mem.eql(u8, deployment.id, id)) return deployment;
        return null;
    }

    fn reload(self: *Catalog) !void {
        _ = self.arena.reset(.retain_capacity);
        self.projects = &.{};
        self.deployments = &.{};
        const text = self.dir.readFileAlloc(self.io, "projects.json", self.gpa, .limited(256 * 1024 * 1024)) catch |err| switch (err) {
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
        var changed = false;
        for (projects_v.array.items, 0..) |item, i| {
            const token = jsonString(item, "token") orelse "";
            const webhook_secret = jsonString(item, "webhook_secret") orelse "";
            for ([_][]const u8{ token, webhook_secret }) |secret| {
                if (secret.len > 0 and !Vault.isSealed(secret)) changed = true;
            }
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
                .token = try self.vault.unseal(arena, token),
                .webhook_secret = try self.vault.unseal(arena, webhook_secret),
                .queued = jsonBool(item, "queued") orelse false,
                .queued_update = jsonString(item, "queued_update") orelse manual_update,
            };
            // Earlier versions cloned with the token in the address, and Git
            // kept that address in the checkout. The next build clones again.
            if (token.len > 0 and !Vault.isSealed(token)) try self.dropCheckout(projects[i].slug);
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
        for (deployments) |*deployment| {
            if (!std.mem.eql(u8, deployment.status, "building")) continue;
            deployment.status = "failed";
            deployment.message = "interrupted";
            deployment.log = try std.fmt.allocPrint(arena, "{s}The server stopped during this build\n", .{deployment.log});
            changed = true;
        }
        self.projects = projects;
        self.deployments = deployments;
        if (changed) try self.write();
    }

    fn dropCheckout(self: *Catalog, slug: []const u8) !void {
        if (!validSlug(slug)) return;
        const path = try std.fmt.allocPrint(self.arena.allocator(), "sources/{s}", .{slug});
        try self.dir.deleteTree(self.io, path);
    }

    fn write(self: *Catalog) !void {
        var scratch = std.heap.ArenaAllocator.init(self.gpa);
        defer scratch.deinit();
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
            try writeJsonString(w, try self.vault.seal(self.io, self.dir, scratch.allocator(), project.token));
            try w.writeAll(", \"webhook_secret\": ");
            try writeJsonString(w, try self.vault.seal(self.io, self.dir, scratch.allocator(), project.webhook_secret));
            try w.writeAll(", \"queued\": ");
            try w.writeAll(if (project.queued) "true" else "false");
            try w.writeAll(", \"queued_update\": ");
            try writeJsonString(w, project.queued_update);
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
        try store_mod.atomicWrite(self.io, self.dir, "projects.json", aw.written());
    }
};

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

/// A build with some failed pages is published without them.
fn isPublished(status: []const u8) bool {
    return std.mem.eql(u8, status, "succeeded") or std.mem.eql(u8, status, "partially_failed");
}

pub fn statusLabel(status: []const u8) []const u8 {
    if (std.mem.eql(u8, status, "building")) return "Updating";
    if (std.mem.eql(u8, status, "succeeded")) return "Successful";
    if (std.mem.eql(u8, status, "partially_failed")) return "Partially failed";
    if (std.mem.eql(u8, status, "failed")) return "Failed";
    return status;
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

const Commit = struct { message: []const u8 = "", author: []const u8 = "" };

/// Clones into `dest`. The token goes through `auth_file`, which is gone
/// afterwards: an argument is visible to every user of the machine, and Git
/// keeps the address it cloned from in the checkout.
fn fetchGit(io: std.Io, arena: std.mem.Allocator, url: []const u8, branch: []const u8, token: []const u8, auth_file: []const u8, dest: []const u8) !void {
    std.Io.Dir.cwd().deleteTree(io, dest) catch {};
    if (std.fs.path.dirname(dest)) |parent| try std.Io.Dir.cwd().createDirPath(io, parent);
    var argv: std.ArrayList([]const u8) = .empty;
    // An empty answer in place of a prompt that nobody would see.
    try argv.appendSlice(arena, &.{ "git", "-c", "core.askPass=true" });
    const config = if (token.len > 0) try authConfig(arena, url, token) else null;
    if (config) |text| {
        const cwd = try std.process.currentPathAlloc(io, arena);
        const path = try std.fs.path.resolve(arena, &.{ cwd, auth_file });
        try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = path, .data = text, .flags = .{ .permissions = store_mod.private } });
        try argv.appendSlice(arena, &.{ "-c", try std.fmt.allocPrint(arena, "include.path={s}", .{path}) });
    }
    defer if (config != null) std.Io.Dir.cwd().deleteFile(io, auth_file) catch {};
    try argv.appendSlice(arena, &.{ "clone", "--depth", "1", "--branch", branch, "--", url, dest });
    _ = try runGit(io, arena, argv.items);
}

/// Git settings that send the token to the host of `url` and nowhere else. Null
/// when the address is not HTTPS, where the token would be readable on the way.
fn authConfig(arena: std.mem.Allocator, url: []const u8, token: []const u8) !?[]const u8 {
    const scheme = "https://";
    if (!std.mem.startsWith(u8, url, scheme)) return null;
    const rest = url[scheme.len..];
    const authority = rest[0 .. std.mem.findAny(u8, rest, "/?#") orelse rest.len];
    const host = authority[if (std.mem.findScalarLast(u8, authority, '@')) |at| at + 1 else 0..];
    for (host) |c| if (!std.ascii.isAlphanumeric(c) and std.mem.findScalar(u8, ".-_:[]", c) == null) return error.InvalidGitUrl;
    const pair = try std.fmt.allocPrint(arena, "x-access-token:{s}", .{token});
    const encoder = std.base64.standard.Encoder;
    const coded = encoder.encode(try arena.alloc(u8, encoder.calcSize(pair.len)), pair);
    return try std.fmt.allocPrint(arena, "[http \"https://{s}/\"]\n\textraHeader = \"Authorization: Basic {s}\"\n", .{ host, coded });
}

fn readCommit(io: std.Io, arena: std.mem.Allocator, checkout: []const u8) !Commit {
    const text = try runGit(io, arena, &.{ "git", "-C", checkout, "log", "-1", "--format=%s%n%an" });
    var lines = std.mem.splitScalar(u8, text, '\n');
    return .{ .message = lines.next() orelse "", .author = lines.next() orelse "" };
}

fn runGit(io: std.Io, arena: std.mem.Allocator, argv: []const []const u8) ![]const u8 {
    const result = try std.process.run(arena, io, .{
        .argv = argv,
        .stdout_limit = .limited(64 * 1024),
        .stderr_limit = .limited(64 * 1024),
    });
    return switch (result.term) {
        .exited => |code| if (code == 0) result.stdout else error.GitFetchFailed,
        else => error.GitFetchFailed,
    };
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
    try catalog.create("Sample", "sample", "local", src_path, "", "", "");
    try catalog.buildSlug("sample");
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
    try catalog.create("Sample", "sample", "local", src_path, "", "main", "");
    try catalog.buildSlug("sample");
    const first = catalog.findBySlug("sample").?.live_deployment_id;
    try src.dir.deleteFile(io, "docs.json");
    try catalog.buildSlug("sample");
    const project = catalog.findBySlug("sample").?;
    try std.testing.expectEqualStrings(first, project.live_deployment_id);
    const latest = catalog.latestDeployment(project.id).?;
    try std.testing.expectEqualStrings("failed", latest.status);
}

const Bench = struct {
    src: std.testing.TmpDir,
    data: std.testing.TmpDir,
    src_path: []u8,
    data_path: []u8,

    fn init() !Bench {
        const io = std.testing.io;
        var self: Bench = .{ .src = std.testing.tmpDir(.{}), .data = std.testing.tmpDir(.{}), .src_path = undefined, .data_path = undefined };
        try writeSample(io, &self.src);
        self.src_path = try tmpPath(std.testing.allocator, io, &self.src);
        self.data_path = try tmpPath(std.testing.allocator, io, &self.data);
        return self;
    }

    fn deinit(self: *Bench) void {
        std.testing.allocator.free(self.src_path);
        std.testing.allocator.free(self.data_path);
        self.src.cleanup();
        self.data.cleanup();
    }

    fn open(self: *Bench) !Catalog {
        return Catalog.open(std.testing.io, std.testing.allocator, self.data_path);
    }

    fn stored(self: *Bench) ![]u8 {
        return self.data.dir.readFileAlloc(std.testing.io, "projects.json", std.testing.allocator, .limited(1024 * 1024));
    }
};

test "a build with errors on some pages is live" {
    var bench = try Bench.init();
    defer bench.deinit();
    var catalog = try bench.open();
    defer catalog.deinit();
    try catalog.create("Sample", "sample", "local", bench.src_path, "", "main", "");
    try catalog.buildSlug("sample");
    try bench.src.dir.writeFile(std.testing.io, .{
        .sub_path = "docs.json",
        .data =
        \\{"theme":"mint","name":"T","colors":{"primary":"#0D9373"},"navigation":{"pages":["index"]},"api":{"openapi":"none.json"}}
        ,
    });
    try catalog.buildSlug("sample");
    const project = catalog.findBySlug("sample").?;
    const latest = catalog.latestDeployment(project.id).?;
    try std.testing.expectEqualStrings("partially_failed", latest.status);
    try std.testing.expectEqualStrings(latest.artifact_path, catalog.liveArtifact(project).?);
}

test "requests during a build see whole lists, and one more build runs" {
    var bench = try Bench.init();
    defer bench.deinit();
    var catalog = try bench.open();
    defer catalog.deinit();
    catalog.lock();
    try catalog.create("Sample", "sample", "local", bench.src_path, "", "main", "");
    try catalog.startBuild("sample", manual_update);
    // The builder cannot get past its first step while the lock is held.
    for (0..5) |_| try catalog.startBuild("sample", git_push);
    try std.testing.expect(catalog.findBySlug("sample").?.queued);
    catalog.unlock();
    while (true) {
        catalog.lock();
        defer catalog.unlock();
        for (catalog.deployments) |deployment| try std.testing.expect(deployment.log.len > 0);
        if (!catalog.building) break;
    }
    catalog.wait();
    try std.testing.expectEqual(2, catalog.deployments.len);
    for (catalog.deployments) |deployment| try std.testing.expectEqualStrings("succeeded", deployment.status);
    try std.testing.expectEqualStrings(git_push, catalog.deployments[1].update);
}

test "a build that was cut off is closed, and a queued one runs" {
    var bench = try Bench.init();
    defer bench.deinit();
    {
        var catalog = try bench.open();
        defer catalog.deinit();
        try catalog.create("Sample", "sample", "local", bench.src_path, "", "main", "");
        _ = try catalog.begin(.{ .slug = "sample", .update = manual_update });
        catalog.projects[0].queued = true;
        try catalog.write();
    }
    var catalog = try bench.open();
    defer catalog.deinit();
    try std.testing.expectEqualStrings("failed", catalog.deployments[0].status);
    catalog.lock();
    try catalog.resumeQueued();
    catalog.unlock();
    catalog.wait();
    try std.testing.expectEqual(2, catalog.deployments.len);
    try std.testing.expectEqualStrings("succeeded", catalog.deployments[1].status);
}

test "secrets are sealed on disk, also those of an earlier version" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var bench = try Bench.init();
    defer bench.deinit();
    try bench.data.dir.createDirPath(io, "sources/sample/.git");
    try bench.data.dir.writeFile(io, .{ .sub_path = "sources/sample/.git/config", .data = "url = https://x-access-token:old-token@e.test/a" });
    try bench.data.dir.writeFile(io, .{
        .sub_path = "projects.json",
        .data =
        \\{"projects":[{"id":"1","name":"S","slug":"sample","source":"git","created_at":"2026-12-20T10:00:00Z","token":"old-token","webhook_secret":"old-secret"}],"deployments":[]}
        ,
    });
    for (0..2) |_| {
        var catalog = try bench.open();
        defer catalog.deinit();
        try std.testing.expectEqualStrings("old-token", catalog.projects[0].token);
        try std.testing.expectEqualStrings("old-secret", catalog.projects[0].webhook_secret);
        const text = try bench.stored();
        defer gpa.free(text);
        try std.testing.expect(std.mem.find(u8, text, "old-") == null);
        try std.testing.expectError(error.FileNotFound, bench.data.dir.access(io, "sources/sample", .{}));
    }
    try bench.data.dir.deleteFile(io, "key");
    try std.testing.expectError(error.SecretsUnreadable, bench.open());
}

test "the token is only for the host of the repository" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    try std.testing.expectEqualStrings(
        "[http \"https://git.e.test:8443/\"]\n\textraHeader = \"Authorization: Basic eC1hY2Nlc3MtdG9rZW46dA==\"\n",
        (try authConfig(arena, "https://me@git.e.test:8443/a/b.git", "t")).?,
    );
    try std.testing.expect(try authConfig(arena, "http://git.e.test/a", "t") == null);
    try std.testing.expectError(error.InvalidGitUrl, authConfig(arena, "https://e.test\"]\n[core]/a", "t"));
}
