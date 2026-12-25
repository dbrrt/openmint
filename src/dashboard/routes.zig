const std = @import("std");
const http = @import("http.zig");
const auth = @import("auth.zig");
const store_mod = @import("store.zig");
const pages = @import("pages.zig");
const shell = @import("shell.zig");
const assets = @import("assets.zig");
const projects = @import("projects.zig");
const sites = @import("sites.zig");
const publishes = @import("publishes.zig");
const hooks = @import("hooks.zig");

pub const App = struct {
    io: std.Io,
    gpa: std.mem.Allocator,
    store: *store_mod.Store,
    catalog: *projects.Catalog,
    limiter: *auth.RateLimiter,
    secure_cookies: bool,
    hash_params: auth.HashParams,
    version: []const u8,
    mutex: std.Io.Mutex = .init,

    pub fn handle(self: *App, arena: std.mem.Allocator, incoming: http.Incoming) !http.Outgoing {
        try self.mutex.lock(self.io);
        defer self.mutex.unlock(self.io);
        try self.catalog.mutex.lock(self.io);
        defer self.catalog.mutex.unlock(self.io);
        return self.handleLocked(arena, incoming);
    }

    fn handleLocked(self: *App, arena: std.mem.Allocator, incoming: http.Incoming) !http.Outgoing {
        const now = store_mod.nowSecs(self.io);
        try self.store.dropExpired(now);

        if (std.mem.eql(u8, incoming.path, "/_/app.css")) {
            return .{ .status = .ok, .content_type = "text/css; charset=utf-8", .body = assets.css, .headers = &.{.{ .name = "cache-control", .value = "public, max-age=31536000, immutable" }} };
        }
        if (std.mem.eql(u8, incoming.path, "/_/app.js")) {
            return .{ .status = .ok, .content_type = "text/javascript; charset=utf-8", .body = assets.js, .headers = &.{.{ .name = "cache-control", .value = "public, max-age=31536000, immutable" }} };
        }
        if (std.mem.startsWith(u8, incoming.path, "/sites/")) {
            return sites.serve(self.io, self.gpa, arena, self.catalog, incoming.path);
        }
        if (std.mem.startsWith(u8, incoming.path, "/hooks/") and incoming.method == .post) {
            return self.handleHook(arena, incoming);
        }

        if (incoming.method == .post and !http.originAllowed(incoming.origin, incoming.referer, incoming.host)) {
            return http.html(arena, .forbidden, try pages.messagePage(arena, "Forbidden", "This form was submitted from another site."), &.{});
        }

        if (!self.store.setupComplete()) return self.handleSetup(arena, incoming, now);
        return self.handleClaimed(arena, incoming, now);
    }

    fn handleSetup(self: *App, arena: std.mem.Allocator, incoming: http.Incoming, now: i64) !http.Outgoing {
        if (std.mem.eql(u8, incoming.path, "/setup") and incoming.method == .get) {
            return self.setupForm(arena, incoming, .{}, &.{});
        }
        if (std.mem.eql(u8, incoming.path, "/setup") and incoming.method == .post) {
            return self.submitSetup(arena, incoming, now);
        }
        return http.redirect(arena, "/setup", &.{});
    }

    fn handleClaimed(self: *App, arena: std.mem.Allocator, incoming: http.Incoming, now: i64) !http.Outgoing {
        if (std.mem.eql(u8, incoming.path, "/setup")) {
            if (incoming.method == .post) {
                return http.html(arena, .conflict, try pages.messagePage(arena, "Already set up", "This instance is already set up."), &.{});
            }
            return http.redirect(arena, "/sign-in", &.{});
        }
        if (std.mem.eql(u8, incoming.path, "/sign-in") and incoming.method == .get) {
            if (try self.currentUser(incoming, now)) |_| return http.redirect(arena, "/publishes", &.{});
            const next = http.safeNext((try http.queryValue(arena, incoming.query, "next")) orelse "/publishes");
            return self.signInForm(arena, incoming, next, null);
        }
        if (std.mem.eql(u8, incoming.path, "/sign-in") and incoming.method == .post) {
            return self.submitSignIn(arena, incoming, now);
        }
        if (std.mem.eql(u8, incoming.path, "/sign-out") and incoming.method == .post) {
            return self.submitSignOut(arena, incoming, now);
        }

        const user = (try self.currentUser(incoming, now)) orelse {
            const next = try arena.dupe(u8, incoming.path);
            const location = try std.fmt.allocPrint(arena, "/sign-in?next={s}", .{next});
            return http.redirect(arena, location, &.{});
        };

        if (std.mem.eql(u8, incoming.path, "/")) return http.redirect(arena, "/publishes", &.{});
        if (std.mem.eql(u8, incoming.path, "/projects/new") and incoming.method == .get) {
            const csrf = try self.sessionCsrf(arena, incoming);
            const content = try pages.projectForm(arena, csrf, &.{});
            return self.shellPage(arena, incoming, user, shell.findRoute("/publishes").?, content, .ok);
        }
        if (std.mem.eql(u8, incoming.path, "/projects/new") and incoming.method == .post) {
            return self.submitProject(arena, incoming, user);
        }
        if (std.mem.startsWith(u8, incoming.path, "/projects/") and std.mem.endsWith(u8, incoming.path, "/rebuild") and incoming.method == .post) {
            return self.submitRebuild(arena, incoming);
        }
        if (std.mem.startsWith(u8, incoming.path, "/publishes/deployments/")) {
            return self.deploymentPage(arena, incoming);
        }
        if (std.mem.eql(u8, incoming.path, "/sidebar") and incoming.method == .post) {
            return self.submitSidebar(arena, incoming, user);
        }
        if (std.mem.eql(u8, incoming.path, "/settings/account/profile") and incoming.method == .post) {
            return self.submitProfile(arena, incoming, user);
        }
        if (std.mem.eql(u8, incoming.path, "/settings/account/password") and incoming.method == .post) {
            return self.submitPassword(arena, incoming, user, now);
        }
        if (std.mem.eql(u8, incoming.path, "/settings/project/git-settings") and incoming.method == .post) {
            return self.submitGitSettings(arena, incoming);
        }

        const route = shell.findRoute(incoming.path) orelse {
            const content = try shell.emptyState(arena, "Not found", "That dashboard address does not exist.");
            return self.shellPage(arena, incoming, user, .{
                .path = incoming.path,
                .area = "publishes",
                .title = "Publishes",
                .crumb_area = "Publishes",
                .crumb_page = "Not found",
                .rail = "home",
            }, content, .not_found);
        };

        if (std.mem.eql(u8, route.path, "/settings/account")) {
            const csrf = try self.sessionCsrf(arena, incoming);
            const content = try pages.accountForms(arena, csrf, user.name, user.email, &.{});
            return self.shellPage(arena, incoming, user, route, content, .ok);
        }

        if (std.mem.eql(u8, route.path, "/settings/project/git-settings")) {
            const csrf = try self.sessionCsrf(arena, incoming);
            const content = try self.gitSettingsContent(arena, csrf, incoming);
            return self.remember(arena, incoming, try self.shellPage(arena, incoming, user, route, content, .ok));
        }

        if (std.mem.eql(u8, route.path, "/publishes")) {
            const csrf = try self.sessionCsrf(arena, incoming);
            const page_text = (try http.queryValue(arena, incoming.query, "page")) orelse "1";
            const page = std.fmt.parseInt(usize, page_text, 10) catch 1;
            const content = try publishes.overview(arena, self.catalog, try self.currentProject(arena, incoming), csrf, page, now);
            return self.remember(arena, incoming, try self.shellPage(arena, incoming, user, route, content, .ok));
        }

        const content = try shell.emptyState(arena, crumb_pageOrTitle(route), emptyMessage(route.path));
        return self.shellPage(arena, incoming, user, route, content, .ok);
    }

    fn handleHook(self: *App, arena: std.mem.Allocator, incoming: http.Incoming) !http.Outgoing {
        const slug = incoming.path["/hooks/".len..];
        const project = self.catalog.findBySlug(slug) orelse {
            return .{ .status = .not_found, .content_type = "text/plain; charset=utf-8", .body = "Unknown project\n", .headers = &.{} };
        };
        if (!hooks.secretMatches(project.webhook_secret, incoming.body, incoming.hub_signature, incoming.gitlab_token, incoming.openmint_token)) {
            return .{ .status = .forbidden, .content_type = "text/plain; charset=utf-8", .body = "Invalid webhook secret\n", .headers = &.{} };
        }
        const branch = (try hooks.pushBranch(arena, incoming.body)) orelse {
            return .{ .status = .ok, .content_type = "text/plain; charset=utf-8", .body = "Ignored\n", .headers = &.{} };
        };
        if (!hooks.shouldDeploy(project.*, branch)) {
            return .{ .status = .ok, .content_type = "text/plain; charset=utf-8", .body = "Ignored\n", .headers = &.{} };
        }
        // The Git host shows this answer, so a push that starts nothing must not look accepted.
        self.catalog.startBuild(slug, projects.git_push) catch {
            return .{ .status = .internal_server_error, .content_type = "text/plain; charset=utf-8", .body = "The build could not start\n", .headers = &.{} };
        };
        return .{ .status = .ok, .content_type = "text/plain; charset=utf-8", .body = "Accepted\n", .headers = &.{} };
    }

    /// The project named in the address, else the one looked at last, else the first.
    fn currentProject(self: *App, arena: std.mem.Allocator, incoming: http.Incoming) !?projects.Project {
        if (try http.queryValue(arena, incoming.query, "project")) |slug| if (self.catalog.findBySlug(slug)) |project| return project.*;
        if (http.cookieValue(incoming.cookie, "omproject")) |slug| if (self.catalog.findBySlug(slug)) |project| return project.*;
        return if (self.catalog.projects.len == 0) null else self.catalog.projects[0];
    }

    /// Keeps the project of the address for pages that do not name one.
    fn remember(self: *App, arena: std.mem.Allocator, incoming: http.Incoming, out: http.Outgoing) !http.Outgoing {
        const slug = (try http.queryValue(arena, incoming.query, "project")) orelse return out;
        const project = self.catalog.findBySlug(slug) orelse return out;
        const headers = try arena.alloc(http.Header, out.headers.len + 1);
        @memcpy(headers[1..], out.headers);
        headers[0] = .{ .name = "set-cookie", .value = try std.fmt.allocPrint(arena, "omproject={s}; HttpOnly; SameSite=Lax; Path=/; Max-Age=31536000{s}", .{ project.slug, if (self.secure_cookies) "; Secure" else "" }) };
        var with = out;
        with.headers = headers;
        return with;
    }

    fn gitSettingsContent(self: *App, arena: std.mem.Allocator, csrf: []const u8, incoming: http.Incoming) ![]const u8 {
        var project = (try self.currentProject(arena, incoming)) orelse return pages.gitSettingsForm(arena, csrf, .{});
        if (project.webhook_secret.len < 32) {
            try projects.saveGitSettings(self.catalog, project.slug, project.git_url, project.branch, project.content_dir, "");
            project = self.catalog.findBySlug(project.slug).?.*;
        }
        const nav = try publishes.projectNav(arena, self.catalog, project.slug, "/settings/project/git-settings");
        const form = try pages.gitSettingsForm(arena, csrf, .{
            .project = project.slug,
            .git_url = project.git_url,
            .branch = project.branch,
            .content_dir = project.content_dir,
            .webhook_url = try std.fmt.allocPrint(arena, "{s}://{s}/hooks/{s}", .{ if (self.secure_cookies) "https" else "http", incoming.host, project.slug }),
            .secret = project.webhook_secret,
        });
        return std.mem.concat(arena, u8, &.{ nav, form });
    }

    fn submitGitSettings(self: *App, arena: std.mem.Allocator, incoming: http.Incoming) !http.Outgoing {
        if (!try self.checkSessionCsrf(arena, incoming)) {
            return http.html(arena, .forbidden, try pages.messagePage(arena, "Forbidden", "The form token was missing or invalid."), &.{});
        }
        if (self.catalog.projects.len == 0) return http.redirect(arena, "/projects/new", &.{});
        const slug = (try http.formValue(arena, incoming.body, "project")) orelse self.catalog.projects[0].slug;
        if (self.catalog.findBySlug(slug) == null) return http.html(arena, .not_found, try pages.messagePage(arena, "Not found", "That project does not exist."), &.{});
        const git_url = std.mem.trim(u8, (try http.formValue(arena, incoming.body, "git_url")) orelse "", " \t\r\n");
        const branch = std.mem.trim(u8, (try http.formValue(arena, incoming.body, "branch")) orelse "main", " \t\r\n");
        const content_dir = (try http.formValue(arena, incoming.body, "content_dir")) orelse "";
        const token = (try http.formValue(arena, incoming.body, "token")) orelse "";
        try projects.saveGitSettings(self.catalog, slug, git_url, branch, content_dir, token);
        self.catalog.startBuild(slug, "Git settings changed") catch {};
        return http.redirect(arena, try std.fmt.allocPrint(arena, "/settings/project/git-settings?project={s}", .{slug}), &.{});
    }

    fn deploymentPage(self: *App, arena: std.mem.Allocator, incoming: http.Incoming) !http.Outgoing {
        const rest = incoming.path["/publishes/deployments/".len..];
        const log = std.mem.endsWith(u8, rest, "/log");
        const id = if (log) rest[0 .. rest.len - 4] else rest;
        const deployment = self.catalog.findDeployment(id) orelse {
            return http.html(arena, .not_found, try pages.messagePage(arena, "Not found", "That publish does not exist."), &.{});
        };
        if (log) {
            return .{ .status = .ok, .content_type = "text/plain; charset=utf-8", .body = deployment.log, .headers = &.{} };
        }
        const user = (try self.currentUser(incoming, store_mod.nowSecs(self.io))) orelse {
            return http.redirect(arena, "/sign-in?next=/publishes", &.{});
        };
        const content = try publishes.detail(arena, deployment.*);
        return self.shellPage(arena, incoming, user, shell.findRoute("/publishes").?, content, .ok);
    }

    fn publishesContent(self: *App, arena: std.mem.Allocator) ![]const u8 {
        var buf: std.ArrayList(u8) = .empty;
        try buf.appendSlice(arena, "<section class=\"card\"><h1>Overview</h1>");
        if (self.catalog.projects.len == 0) {
            try buf.appendSlice(arena, "<p class=\"muted\">No project is set up yet.</p><p><a class=\"button\" href=\"/projects/new\">New project</a></p>");
        } else {
            for (self.catalog.projects) |project| {
                try buf.appendSlice(arena, "<p><strong>");
                try http.appendEscaped(&buf, arena, project.name);
                try buf.appendSlice(arena, "</strong> · <a href=\"/sites/");
                try buf.appendSlice(arena, project.slug);
                try buf.appendSlice(arena, "/\">/sites/");
                try buf.appendSlice(arena, project.slug);
                try buf.appendSlice(arena, "/</a>");
                if (self.catalog.latestDeployment(project.id)) |deployment| {
                    try buf.appendSlice(arena, " · ");
                    try http.appendEscaped(&buf, arena, deployment.status);
                    if (deployment.message.len != 0) {
                        try buf.appendSlice(arena, " · ");
                        try http.appendEscaped(&buf, arena, deployment.message);
                    }
                }
                try buf.appendSlice(arena, "</p>");
            }
            try buf.appendSlice(arena, "<p><a href=\"/projects/new\">New project</a></p>");
        }
        try buf.appendSlice(arena, "</section>");
        return buf.toOwnedSlice(arena);
    }

    fn submitProject(self: *App, arena: std.mem.Allocator, incoming: http.Incoming, user: store_mod.User) !http.Outgoing {
        if (!try self.checkSessionCsrf(arena, incoming)) {
            return http.html(arena, .forbidden, try pages.messagePage(arena, "Forbidden", "The form token was missing or invalid."), &.{});
        }
        const name = std.mem.trim(u8, (try http.formValue(arena, incoming.body, "name")) orelse "", " \t\r\n");
        const slug = std.mem.trim(u8, (try http.formValue(arena, incoming.body, "slug")) orelse "", " \t\r\n");
        const source = (try http.formValue(arena, incoming.body, "source")) orelse "local";
        const local_path = std.mem.trim(u8, (try http.formValue(arena, incoming.body, "local_path")) orelse "", " \t\r\n");
        const git_url = std.mem.trim(u8, (try http.formValue(arena, incoming.body, "git_url")) orelse "", " \t\r\n");
        const branch = std.mem.trim(u8, (try http.formValue(arena, incoming.body, "branch")) orelse "main", " \t\r\n");
        const content_dir = std.mem.trim(u8, (try http.formValue(arena, incoming.body, "content_dir")) orelse "", " \t\r\n");
        self.catalog.create(name, slug, source, local_path, git_url, branch, content_dir) catch |err| {
            const csrf = try self.sessionCsrf(arena, incoming);
            const errors = [_]pages.FieldError{.{ .field = "slug", .message = @errorName(err) }};
            const content = try pages.projectForm(arena, csrf, &errors);
            return self.shellPage(arena, incoming, user, shell.findRoute("/publishes").?, content, .ok);
        };
        self.catalog.startBuild(slug, projects.manual_update) catch {};
        return http.redirect(arena, try std.fmt.allocPrint(arena, "/publishes?project={s}", .{slug}), &.{});
    }

    fn submitRebuild(self: *App, arena: std.mem.Allocator, incoming: http.Incoming) !http.Outgoing {
        if (!try self.checkSessionCsrf(arena, incoming)) {
            return http.html(arena, .forbidden, try pages.messagePage(arena, "Forbidden", "The form token was missing or invalid."), &.{});
        }
        const slug = incoming.path["/projects/".len .. incoming.path.len - "/rebuild".len];
        if (self.catalog.findBySlug(slug) == null) return http.redirect(arena, "/publishes", &.{});
        self.catalog.startBuild(slug, projects.manual_update) catch {};
        return http.redirect(arena, try std.fmt.allocPrint(arena, "/publishes?project={s}", .{slug}), &.{});
    }

    fn setupForm(self: *App, arena: std.mem.Allocator, incoming: http.Incoming, values: pages.SetupValues, errors: []const pages.FieldError) !http.Outgoing {
        const token = try self.ensureCsrfCookie(arena, incoming);
        const body = try pages.setupPage(arena, token.value, values, errors);
        if (token.set_cookie) |cookie| {
            const headers = try arena.alloc(http.Header, 1);
            headers[0] = .{ .name = "set-cookie", .value = cookie };
            return http.html(arena, .ok, body, headers);
        }
        return http.html(arena, .ok, body, &.{});
    }

    fn submitSetup(self: *App, arena: std.mem.Allocator, incoming: http.Incoming, now: i64) !http.Outgoing {
        if (incoming.cookie.len == 0) {
            return http.html(arena, .ok, try pages.messagePage(arena, "Cookies required", "Cookies are required to set up this instance."), &.{});
        }
        if (!try self.checkPreCsrf(arena, incoming)) {
            return http.html(arena, .forbidden, try pages.messagePage(arena, "Forbidden", "The form token was missing or invalid."), &.{});
        }
        const name = std.mem.trim(u8, (try http.formValue(arena, incoming.body, "name")) orelse "", " \t\r\n");
        const email_raw = std.mem.trim(u8, (try http.formValue(arena, incoming.body, "email")) orelse "", " \t\r\n");
        const password = (try http.formValue(arena, incoming.body, "password")) orelse "";
        const organization = std.mem.trim(u8, (try http.formValue(arena, incoming.body, "organization")) orelse "", " \t\r\n");
        const email = try std.ascii.allocLowerString(arena, email_raw);

        var errors: std.ArrayList(pages.FieldError) = .empty;
        if (!auth.validName(name)) try errors.append(arena, .{ .field = "name", .message = "Enter a name of 1 to 100 characters." });
        if (!auth.validEmail(email)) try errors.append(arena, .{ .field = "email", .message = "Enter a valid email address." });
        if (!auth.validPassword(password)) try errors.append(arena, .{ .field = "password", .message = "Enter a password of 8 to 256 characters." });
        if (!auth.validName(organization)) try errors.append(arena, .{ .field = "organization", .message = "Enter an organization name of 1 to 100 characters." });
        if (errors.items.len != 0) {
            return self.setupForm(arena, incoming, .{ .name = name, .email = email, .organization = organization }, errors.items);
        }
        if (self.store.setupComplete()) {
            return http.html(arena, .conflict, try pages.messagePage(arena, "Already set up", "This instance is already set up."), &.{});
        }

        const hashed = try auth.hashPassword(self.io, self.gpa, password, self.hash_params);
        defer self.gpa.free(hashed);
        const user = self.store.createOwner(name, email, hashed, organization, self.version, now) catch |err| switch (err) {
            error.AlreadySetup => return http.html(arena, .conflict, try pages.messagePage(arena, "Already set up", "This instance is already set up."), &.{}),
            else => return err,
        };
        return self.startSession(arena, user.id, "/publishes", now);
    }

    fn signInForm(self: *App, arena: std.mem.Allocator, incoming: http.Incoming, next: []const u8, message: ?[]const u8) !http.Outgoing {
        const token = try self.ensureCsrfCookie(arena, incoming);
        const body = try pages.signInPage(arena, token.value, next, message);
        if (token.set_cookie) |cookie| {
            const headers = try arena.alloc(http.Header, 1);
            headers[0] = .{ .name = "set-cookie", .value = cookie };
            return http.html(arena, .ok, body, headers);
        }
        return http.html(arena, .ok, body, &.{});
    }

    fn submitSignIn(self: *App, arena: std.mem.Allocator, incoming: http.Incoming, now: i64) !http.Outgoing {
        const next = http.safeNext((try http.formValue(arena, incoming.body, "next")) orelse "/publishes");
        if (http.cookieValue(incoming.cookie, "omcsrf") == null) {
            return self.signInForm(arena, incoming, next, "Cookies are required to sign in.");
        }
        if (!try self.checkPreCsrf(arena, incoming)) {
            return http.html(arena, .forbidden, try pages.messagePage(arena, "Forbidden", "The form token was missing or invalid."), &.{});
        }
        const email_raw = std.mem.trim(u8, (try http.formValue(arena, incoming.body, "email")) orelse "", " \t\r\n");
        const email = try std.ascii.allocLowerString(arena, email_raw);
        const password = (try http.formValue(arena, incoming.body, "password")) orelse "";
        if (self.limiter.blocked(email, incoming.client_ip, now)) {
            const headers = try arena.alloc(http.Header, 1);
            headers[0] = .{ .name = "retry-after", .value = "900" };
            const body = try pages.signInPage(arena, (http.cookieValue(incoming.cookie, "omcsrf") orelse ""), next, "Too many sign-in attempts. Try again later.");
            return .{ .status = .too_many_requests, .content_type = "text/html; charset=utf-8", .body = body, .headers = headers };
        }
        const user = self.store.findUserByEmail(email);
        const ok = if (user) |found| auth.verifyPassword(self.io, self.gpa, found.password_hash, password) else false;
        if (!ok) {
            try self.limiter.fail(email, incoming.client_ip, now);
            return self.signInForm(arena, incoming, next, "Email or password is incorrect.");
        }
        self.limiter.succeed(email);
        return self.startSession(arena, user.?.id, next, now);
    }

    fn submitSignOut(self: *App, arena: std.mem.Allocator, incoming: http.Incoming, now: i64) !http.Outgoing {
        if (try self.currentUser(incoming, now)) |_| {
            if (!try self.checkSessionCsrf(arena, incoming)) {
                return http.html(arena, .forbidden, try pages.messagePage(arena, "Forbidden", "The form token was missing or invalid."), &.{});
            }
            if (http.cookieValue(incoming.cookie, "omsid")) |token| {
                const hashed = auth.hashToken(token);
                try self.store.revokeSession(&hashed);
            }
        }
        const headers = try arena.alloc(http.Header, 1);
        headers[0] = .{ .name = "set-cookie", .value = try http.sessionCookie(arena, "", self.secure_cookies, true) };
        return http.redirect(arena, "/sign-in", headers);
    }

    fn submitSidebar(self: *App, arena: std.mem.Allocator, incoming: http.Incoming, user: store_mod.User) !http.Outgoing {
        _ = user;
        if (!try self.checkSessionCsrf(arena, incoming)) {
            return http.html(arena, .forbidden, try pages.messagePage(arena, "Forbidden", "The form token was missing or invalid."), &.{});
        }
        const state = (try http.formValue(arena, incoming.body, "state")) orelse "expanded";
        const next = http.safeNext((try http.formValue(arena, incoming.body, "next")) orelse "/publishes");
        const value = if (std.mem.eql(u8, state, "collapsed")) "collapsed" else "expanded";
        const headers = try arena.alloc(http.Header, 1);
        headers[0] = .{ .name = "set-cookie", .value = try http.sidebarCookie(arena, value) };
        return http.redirect(arena, next, headers);
    }

    fn submitProfile(self: *App, arena: std.mem.Allocator, incoming: http.Incoming, user: store_mod.User) !http.Outgoing {
        if (!try self.checkSessionCsrf(arena, incoming)) {
            return http.html(arena, .forbidden, try pages.messagePage(arena, "Forbidden", "The form token was missing or invalid."), &.{});
        }
        const name = std.mem.trim(u8, (try http.formValue(arena, incoming.body, "name")) orelse "", " \t\r\n");
        if (!auth.validName(name)) {
            const csrf = try self.sessionCsrf(arena, incoming);
            const errors = [_]pages.FieldError{.{ .field = "name", .message = "Enter a name of 1 to 100 characters." }};
            const content = try pages.accountForms(arena, csrf, user.name, user.email, &errors);
            return self.shellPage(arena, incoming, user, shell.findRoute("/settings/account").?, content, .ok);
        }
        try self.store.updateUser(user.id, name, null);
        return http.redirect(arena, "/settings/account", &.{});
    }

    fn submitPassword(self: *App, arena: std.mem.Allocator, incoming: http.Incoming, user: store_mod.User, now: i64) !http.Outgoing {
        _ = now;
        if (!try self.checkSessionCsrf(arena, incoming)) {
            return http.html(arena, .forbidden, try pages.messagePage(arena, "Forbidden", "The form token was missing or invalid."), &.{});
        }
        const current = (try http.formValue(arena, incoming.body, "current")) orelse "";
        const password = (try http.formValue(arena, incoming.body, "password")) orelse "";
        const csrf = try self.sessionCsrf(arena, incoming);
        if (!auth.verifyPassword(self.io, self.gpa, user.password_hash, current)) {
            const errors = [_]pages.FieldError{.{ .field = "current", .message = "Current password is incorrect." }};
            const content = try pages.accountForms(arena, csrf, user.name, user.email, &errors);
            return self.shellPage(arena, incoming, user, shell.findRoute("/settings/account").?, content, .ok);
        }
        if (!auth.validPassword(password)) {
            const errors = [_]pages.FieldError{.{ .field = "password", .message = "Enter a password of 8 to 256 characters." }};
            const content = try pages.accountForms(arena, csrf, user.name, user.email, &errors);
            return self.shellPage(arena, incoming, user, shell.findRoute("/settings/account").?, content, .ok);
        }
        const hashed = try auth.hashPassword(self.io, self.gpa, password, self.hash_params);
        defer self.gpa.free(hashed);
        try self.store.updateUser(user.id, null, hashed);
        if (http.cookieValue(incoming.cookie, "omsid")) |token| {
            const keep = auth.hashToken(token);
            try self.store.revokeOtherSessions(user.id, &keep);
        }
        return http.redirect(arena, "/settings/account", &.{});
    }

    fn shellPage(self: *App, arena: std.mem.Allocator, incoming: http.Incoming, user: store_mod.User, route: shell.Route, content: []const u8, status: std.http.Status) !http.Outgoing {
        const csrf = try self.sessionCsrf(arena, incoming);
        const collapsed = if (http.cookieValue(incoming.cookie, "omsb")) |value| std.mem.eql(u8, value, "collapsed") else false;
        const body = try shell.render(arena, .{
            .route = route,
            .user = user,
            .organization = if (self.store.organization) |org| org.name else "",
            .csrf = csrf,
            .sidebar_collapsed = collapsed,
            .content = content,
        });
        return http.html(arena, status, body, &.{});
    }

    fn startSession(self: *App, arena: std.mem.Allocator, user_id: []const u8, next: []const u8, now: i64) !http.Outgoing {
        const token = try store_mod.randomToken(self.io, arena, 32);
        const hashed = auth.hashToken(token);
        try self.store.createSession(user_id, &hashed, now);
        const headers = try arena.alloc(http.Header, 1);
        headers[0] = .{ .name = "set-cookie", .value = try http.sessionCookie(arena, token, self.secure_cookies, false) };
        return http.redirect(arena, next, headers);
    }

    fn currentUser(self: *App, incoming: http.Incoming, now: i64) !?store_mod.User {
        const token = http.cookieValue(incoming.cookie, "omsid") orelse return null;
        const hashed = auth.hashToken(token);
        const session = self.store.findSession(&hashed) orelse return null;
        if (session.expires_secs <= now) return null;
        const user = self.store.findUserById(session.user_id) orelse return null;
        try self.store.touchSession(&hashed, now);
        return user.*;
    }

    const CsrfCookie = struct { value: []const u8, set_cookie: ?[]const u8 };

    fn ensureCsrfCookie(self: *App, arena: std.mem.Allocator, incoming: http.Incoming) !CsrfCookie {
        if (http.cookieValue(incoming.cookie, "omcsrf")) |value| return .{ .value = value, .set_cookie = null };
        const token = try store_mod.randomToken(self.io, arena, 24);
        return .{ .value = token, .set_cookie = try http.csrfCookie(arena, token, self.secure_cookies) };
    }

    fn checkPreCsrf(self: *App, arena: std.mem.Allocator, incoming: http.Incoming) !bool {
        _ = self;
        const cookie = http.cookieValue(incoming.cookie, "omcsrf") orelse return false;
        const form = (try http.formValue(arena, incoming.body, "csrf")) orelse return false;
        return auth.tokensEqual(cookie, form);
    }

    fn sessionCsrf(self: *App, arena: std.mem.Allocator, incoming: http.Incoming) ![]const u8 {
        const token = http.cookieValue(incoming.cookie, "omsid") orelse return "";
        const secret = if (self.store.instance) |instance| instance.secret else "";
        const csrf = auth.csrfForSession(secret, token);
        return arena.dupe(u8, &csrf);
    }

    fn checkSessionCsrf(self: *App, arena: std.mem.Allocator, incoming: http.Incoming) !bool {
        const expected = try self.sessionCsrf(arena, incoming);
        const form = (try http.formValue(arena, incoming.body, "csrf")) orelse return false;
        return auth.tokensEqual(expected, form);
    }
};

fn emptyMessage(path: []const u8) []const u8 {
    if (std.mem.eql(u8, path, "/publishes")) return "No project is set up yet. Projects arrive in a later release.";
    if (std.mem.eql(u8, path, "/publishes/previews")) return "Preview deployments are not set up yet.";
    if (std.mem.eql(u8, path, "/editor")) return "The editor is not set up yet.";
    if (std.mem.eql(u8, path, "/analytics")) return "Analytics are not set up yet.";
    return "This settings page is not set up yet.";
}

fn crumb_pageOrTitle(route: shell.Route) []const u8 {
    return if (route.crumb_page.len != 0) route.crumb_page else route.crumb_area;
}

fn tmpPath(gpa: std.mem.Allocator, io: std.Io, tmp: *std.testing.TmpDir) ![]u8 {
    const cwd = try std.process.currentPathAlloc(io, gpa);
    defer gpa.free(cwd);
    return std.fs.path.join(gpa, &.{ cwd, ".zig-cache", "tmp", &tmp.sub_path });
}

const TestApp = struct {
    store: store_mod.Store,
    catalog: projects.Catalog,
    limiter: auth.RateLimiter,
    app: App,
    dir: []u8,

    fn init(gpa: std.mem.Allocator, io: std.Io, tmp: *std.testing.TmpDir) !TestApp {
        const dir = try tmpPath(gpa, io, tmp);
        const store = try store_mod.Store.open(io, gpa, dir);
        const catalog = try projects.Catalog.open(io, gpa, dir);
        const limiter = auth.RateLimiter.init(gpa);
        return .{
            .store = store,
            .catalog = catalog,
            .limiter = limiter,
            .app = .{
                .io = io,
                .gpa = gpa,
                .store = undefined,
                .catalog = undefined,
                .limiter = undefined,
                .secure_cookies = false,
                .hash_params = auth.test_params,
                .version = "0.1.0",
            },
            .dir = dir,
        };
    }

    fn bind(self: *TestApp) void {
        self.app.store = &self.store;
        self.app.catalog = &self.catalog;
        self.app.limiter = &self.limiter;
    }

    fn deinit(self: *TestApp, gpa: std.mem.Allocator) void {
        self.limiter.deinit();
        self.catalog.deinit();
        self.store.deinit();
        gpa.free(self.dir);
    }
};

fn request(app: *App, arena: std.mem.Allocator, method: http.Method, path: []const u8, cookie: []const u8, body: []const u8) !http.Outgoing {
    const split = http.splitTarget(path);
    return app.handle(arena, .{
        .method = method,
        .path = split.path,
        .query = split.query,
        .cookie = cookie,
        .origin = "http://127.0.0.1:4100",
        .referer = null,
        .host = "127.0.0.1:4100",
        .body = body,
        .client_ip = "127.0.0.1",
    });
}

fn headerValue(out: http.Outgoing, name: []const u8) ?[]const u8 {
    for (out.headers) |header| if (std.ascii.eqlIgnoreCase(header.name, name)) return header.value;
    return null;
}

fn cookieFrom(out: http.Outgoing, name: []const u8) ?[]const u8 {
    const set = headerValue(out, "set-cookie") orelse return null;
    const prefix_end = std.mem.indexOfScalar(u8, set, ';') orelse set.len;
    const pair = set[0..prefix_end];
    const eq = std.mem.indexOfScalar(u8, pair, '=') orelse return null;
    if (!std.mem.eql(u8, pair[0..eq], name)) return null;
    return pair[eq + 1 ..];
}

test "unclaimed instance sends dashboard pages to setup" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    var harness = try TestApp.init(gpa, io, &tmp);
    harness.bind();
    defer harness.deinit(gpa);
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const out = try request(&harness.app, arena.allocator(), .get, "/publishes", "", "");
    try std.testing.expectEqual(std.http.Status.see_other, out.status);
    try std.testing.expectEqualStrings("/setup", headerValue(out, "location").?);
}

test "setup creates the owner and signs in" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    var harness = try TestApp.init(gpa, io, &tmp);
    harness.bind();
    defer harness.deinit(gpa);
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const a = arena.allocator();

    const form = try request(&harness.app, a, .get, "/setup", "", "");
    try std.testing.expectEqual(std.http.Status.ok, form.status);
    const csrf = cookieFrom(form, "omcsrf").?;
    const cookie = try std.fmt.allocPrint(a, "omcsrf={s}", .{csrf});
    const body = try std.fmt.allocPrint(a, "csrf={s}&name=Ada+Lovelace&email=ada%40example.com&password=password1&organization=Analytical", .{csrf});
    const created = try request(&harness.app, a, .post, "/setup", cookie, body);
    try std.testing.expectEqual(std.http.Status.see_other, created.status);
    try std.testing.expectEqualStrings("/publishes", headerValue(created, "location").?);
    try std.testing.expect(harness.store.setupComplete());

    const again = try request(&harness.app, a, .get, "/setup", "", "");
    try std.testing.expectEqual(std.http.Status.see_other, again.status);
    try std.testing.expectEqualStrings("/sign-in", headerValue(again, "location").?);
}

test "setup validation names the field to fix" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    var harness = try TestApp.init(gpa, io, &tmp);
    harness.bind();
    defer harness.deinit(gpa);
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const a = arena.allocator();
    const form = try request(&harness.app, a, .get, "/setup", "", "");
    const csrf = cookieFrom(form, "omcsrf").?;
    const cookie = try std.fmt.allocPrint(a, "omcsrf={s}", .{csrf});
    const body = try std.fmt.allocPrint(a, "csrf={s}&name=Ada&email=bad&password=short&organization=Org", .{csrf});
    const out = try request(&harness.app, a, .post, "/setup", cookie, body);
    try std.testing.expectEqual(std.http.Status.ok, out.status);
    try std.testing.expect(std.mem.find(u8, out.body, "email") != null);
    try std.testing.expect(!harness.store.setupComplete());
}

test "signed-out visitor is sent to sign-in and returned after" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    var harness = try TestApp.init(gpa, io, &tmp);
    harness.bind();
    defer harness.deinit(gpa);
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const a = arena.allocator();
    const hash = try seedHash(gpa, io);
    defer gpa.free(hash);
    _ = try harness.store.createOwner("Ada", "ada@example.com", hash, "Org", "0.1.0", store_mod.nowSecs(io));

    const denied = try request(&harness.app, a, .get, "/settings/account", "", "");
    try std.testing.expectEqual(std.http.Status.see_other, denied.status);
    try std.testing.expect(std.mem.startsWith(u8, headerValue(denied, "location").?, "/sign-in?next="));

    const form = try request(&harness.app, a, .get, "/sign-in?next=/settings/account", "", "");
    const csrf = cookieFrom(form, "omcsrf").?;
    const cookie = try std.fmt.allocPrint(a, "omcsrf={s}", .{csrf});
    const body = try std.fmt.allocPrint(a, "csrf={s}&email=ada%40example.com&password=password1&next=/settings/account", .{csrf});
    const signed = try request(&harness.app, a, .post, "/sign-in", cookie, body);
    try std.testing.expectEqual(std.http.Status.see_other, signed.status);
    try std.testing.expectEqualStrings("/settings/account", headerValue(signed, "location").?);
}

test "wrong password uses one generic error and the sixth attempt is limited" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    var harness = try TestApp.init(gpa, io, &tmp);
    harness.bind();
    defer harness.deinit(gpa);
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const a = arena.allocator();
    const hash = try seedHash(gpa, io);
    defer gpa.free(hash);
    _ = try harness.store.createOwner("Ada", "ada@example.com", hash, "Org", "0.1.0", store_mod.nowSecs(io));
    const form = try request(&harness.app, a, .get, "/sign-in", "", "");
    const csrf = cookieFrom(form, "omcsrf").?;
    const cookie = try std.fmt.allocPrint(a, "omcsrf={s}", .{csrf});
    const body = try std.fmt.allocPrint(a, "csrf={s}&email=ada%40example.com&password=wrongpass&next=/publishes", .{csrf});
    var i: usize = 0;
    while (i < 5) : (i += 1) {
        const fail = try request(&harness.app, a, .post, "/sign-in", cookie, body);
        try std.testing.expectEqual(std.http.Status.ok, fail.status);
        try std.testing.expect(std.mem.find(u8, fail.body, "Email or password is incorrect.") != null);
    }
    const limited = try request(&harness.app, a, .post, "/sign-in", cookie, body);
    try std.testing.expectEqual(std.http.Status.too_many_requests, limited.status);
}

test "every dashboard route renders for a signed-in user" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    var harness = try TestApp.init(gpa, io, &tmp);
    harness.bind();
    defer harness.deinit(gpa);
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const a = arena.allocator();
    const hash = try seedHash(gpa, io);
    defer gpa.free(hash);
    const user = try harness.store.createOwner("Ada", "ada@example.com", hash, "Org", "0.1.0", store_mod.nowSecs(io));
    const token = "session-token-value-for-tests-0001";
    const hashed = auth.hashToken(token);
    try harness.store.createSession(user.id, &hashed, store_mod.nowSecs(io));
    const cookie = try std.fmt.allocPrint(a, "omsid={s}", .{token});

    const home = try request(&harness.app, a, .get, "/", cookie, "");
    try std.testing.expectEqual(std.http.Status.see_other, home.status);
    try std.testing.expectEqualStrings("/publishes", headerValue(home, "location").?);

    for (shell.routes) |route| {
        const out = try request(&harness.app, a, .get, route.path, cookie, "");
        try std.testing.expectEqual(std.http.Status.ok, out.status);
        try std.testing.expect(std.mem.find(u8, out.body, "aria-label=\"Areas\"") != null);
        try std.testing.expect(std.mem.find(u8, out.body, route.path) != null);
    }

    const publishes_page = try request(&harness.app, a, .get, "/publishes", cookie, "");
    try std.testing.expect(std.mem.find(u8, publishes_page.body, "Publishes &gt; Overview") != null);
    try std.testing.expect(std.mem.find(u8, publishes_page.body, "aria-current=\"page\"") != null);
}

test "sign out ends the session" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    var harness = try TestApp.init(gpa, io, &tmp);
    harness.bind();
    defer harness.deinit(gpa);
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const a = arena.allocator();
    const hash = try seedHash(gpa, io);
    defer gpa.free(hash);
    const user = try harness.store.createOwner("Ada", "ada@example.com", hash, "Org", "0.1.0", store_mod.nowSecs(io));
    const token = "session-token-value-for-tests-0002";
    const hashed = auth.hashToken(token);
    try harness.store.createSession(user.id, &hashed, store_mod.nowSecs(io));
    const secret = harness.store.instance.?.secret;
    const csrf = auth.csrfForSession(secret, token);
    const cookie = try std.fmt.allocPrint(a, "omsid={s}", .{token});
    const body = try std.fmt.allocPrint(a, "csrf={s}", .{csrf});
    const out = try request(&harness.app, a, .post, "/sign-out", cookie, body);
    try std.testing.expectEqual(std.http.Status.see_other, out.status);
    try std.testing.expectEqualStrings("/sign-in", headerValue(out, "location").?);
    try std.testing.expect(harness.store.findSession(&hashed) == null);
}

fn seedHash(gpa: std.mem.Allocator, io: std.Io) ![]u8 {
    return auth.hashPassword(io, gpa, "password1", auth.test_params);
}

test "webhook rejects a bad secret and accepts a deployment-branch push" {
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
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    var harness = try TestApp.init(gpa, io, &tmp);
    harness.bind();
    defer harness.deinit(gpa);
    const cwd = try std.process.currentPathAlloc(io, gpa);
    defer gpa.free(cwd);
    const src_path = try std.fs.path.join(gpa, &.{ cwd, ".zig-cache", "tmp", &src.sub_path });
    defer gpa.free(src_path);
    try harness.catalog.create("Sample", "sample", "local", src_path, "", "main", "");
    try harness.catalog.buildSlug("sample");
    const secret = harness.catalog.findBySlug("sample").?.webhook_secret;
    try std.testing.expect(secret.len >= 32);

    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const a = arena.allocator();
    const body = "{\"ref\":\"refs/heads/main\"}";
    const bad = try harness.app.handle(a, .{
        .method = .post,
        .path = "/hooks/sample",
        .query = "",
        .cookie = "",
        .origin = null,
        .referer = null,
        .host = "127.0.0.1:4100",
        .body = body,
        .client_ip = "127.0.0.1",
        .openmint_token = "wrong-secret-wrong-secret-wrong",
    });
    try std.testing.expectEqual(std.http.Status.forbidden, bad.status);

    const other = try harness.app.handle(a, .{
        .method = .post,
        .path = "/hooks/sample",
        .query = "",
        .cookie = "",
        .origin = null,
        .referer = null,
        .host = "127.0.0.1:4100",
        .body = "{\"ref\":\"refs/heads/dev\"}",
        .client_ip = "127.0.0.1",
        .openmint_token = secret,
    });
    try std.testing.expectEqual(std.http.Status.ok, other.status);
    try std.testing.expectEqualStrings("Ignored\n", other.body);

    const before = harness.catalog.deployments.len;
    const ok = try harness.app.handle(a, .{
        .method = .post,
        .path = "/hooks/sample",
        .query = "",
        .cookie = "",
        .origin = null,
        .referer = null,
        .host = "127.0.0.1:4100",
        .body = body,
        .client_ip = "127.0.0.1",
        .openmint_token = secret,
    });
    try std.testing.expectEqual(std.http.Status.ok, ok.status);
    try std.testing.expectEqualStrings("Accepted\n", ok.body);
    harness.catalog.wait();
    try std.testing.expectEqual(before + 1, harness.catalog.deployments.len);
    try std.testing.expectEqualStrings(projects.git_push, harness.catalog.deployments[before].update);
}

test "each project has its own publishes and Git settings" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    var harness = try TestApp.init(gpa, io, &tmp);
    harness.bind();
    defer harness.deinit(gpa);
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const a = arena.allocator();
    const hash = try seedHash(gpa, io);
    defer gpa.free(hash);
    const user = try harness.store.createOwner("Ada", "ada@example.com", hash, "Org", "0.1.0", store_mod.nowSecs(io));
    const token = "session-token-value-for-tests-0003";
    const hashed = auth.hashToken(token);
    try harness.store.createSession(user.id, &hashed, store_mod.nowSecs(io));
    const cookie = try std.fmt.allocPrint(a, "omsid={s}", .{token});
    // Nothing answers at this address, so the builds fail at once.
    try harness.catalog.create("First", "first", "git", "", "file:///nowhere", "main", "");
    try harness.catalog.create("Second", "second", "git", "", "file:///nowhere", "main", "");

    const chosen = try request(&harness.app, a, .get, "/publishes?project=second", cookie, "");
    try std.testing.expect(std.mem.find(u8, chosen.body, "<h1>Second</h1>") != null);
    try std.testing.expectEqualStrings("second", cookieFrom(chosen, "omproject").?);
    const kept = try std.fmt.allocPrint(a, "{s}; omproject=second", .{cookie});
    const settings = try request(&harness.app, a, .get, "/settings/project/git-settings", kept, "");
    try std.testing.expect(std.mem.find(u8, settings.body, "name=\"project\" value=\"second\"") != null);
    try std.testing.expect(std.mem.find(u8, settings.body, "/hooks/second") != null);

    const csrf = auth.csrfForSession(harness.store.instance.?.secret, token);
    const body = try std.fmt.allocPrint(a, "csrf={s}&project=second&git_url=file:///elsewhere&branch=docs", .{csrf});
    const saved = try request(&harness.app, a, .post, "/settings/project/git-settings", cookie, body);
    try std.testing.expectEqual(std.http.Status.see_other, saved.status);
    harness.catalog.wait();
    try std.testing.expectEqualStrings("main", harness.catalog.findBySlug("first").?.branch);
    try std.testing.expectEqualStrings("docs", harness.catalog.findBySlug("second").?.branch);
}
