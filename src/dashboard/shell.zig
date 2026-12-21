const std = @import("std");
const http = @import("http.zig");
const assets = @import("assets.zig");
const store_mod = @import("store.zig");

pub const Route = struct {
    path: []const u8,
    area: []const u8,
    title: []const u8,
    crumb_area: []const u8,
    crumb_page: []const u8,
    rail: []const u8,
};

pub const routes = [_]Route{
    .{ .path = "/publishes", .area = "publishes", .title = "Publishes", .crumb_area = "Publishes", .crumb_page = "Overview", .rail = "home" },
    .{ .path = "/publishes/previews", .area = "publishes", .title = "Publishes", .crumb_area = "Publishes", .crumb_page = "Previews", .rail = "home" },
    .{ .path = "/editor", .area = "editor", .title = "Editor", .crumb_area = "Editor", .crumb_page = "", .rail = "editor" },
    .{ .path = "/analytics", .area = "analytics", .title = "Analytics", .crumb_area = "Analytics", .crumb_page = "", .rail = "analytics" },
    .{ .path = "/settings/account", .area = "settings", .title = "Settings", .crumb_area = "Settings", .crumb_page = "Profile", .rail = "settings" },
    .{ .path = "/settings/personal/notifications", .area = "settings", .title = "Settings", .crumb_area = "Settings", .crumb_page = "Notifications", .rail = "settings" },
    .{ .path = "/settings/organization/general", .area = "settings", .title = "Settings", .crumb_area = "Settings", .crumb_page = "General", .rail = "settings" },
    .{ .path = "/settings/organization/members", .area = "settings", .title = "Settings", .crumb_area = "Settings", .crumb_page = "Members", .rail = "settings" },
    .{ .path = "/settings/organization/api-keys", .area = "settings", .title = "Settings", .crumb_area = "Settings", .crumb_page = "API keys", .rail = "settings" },
    .{ .path = "/settings/project/details", .area = "settings", .title = "Settings", .crumb_area = "Settings", .crumb_page = "Details", .rail = "settings" },
    .{ .path = "/settings/project/publishing", .area = "settings", .title = "Settings", .crumb_area = "Settings", .crumb_page = "Publishing", .rail = "settings" },
    .{ .path = "/settings/project/git-settings", .area = "settings", .title = "Settings", .crumb_area = "Settings", .crumb_page = "Git settings", .rail = "settings" },
};

pub fn findRoute(path: []const u8) ?Route {
    for (routes) |route| if (std.mem.eql(u8, route.path, path)) return route;
    return null;
}

pub const ShellOptions = struct {
    route: Route,
    user: store_mod.User,
    organization: []const u8,
    csrf: []const u8,
    sidebar_collapsed: bool,
    content: []const u8,
    not_found: bool = false,
};

pub fn render(arena: std.mem.Allocator, options: ShellOptions) ![]const u8 {
    var buf: std.ArrayList(u8) = .empty;
    try buf.appendSlice(arena, "<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width, initial-scale=1\"><title>");
    try http.appendEscaped(&buf, arena, options.route.crumb_area);
    try buf.appendSlice(arena, " · OpenMint</title><link rel=\"stylesheet\" href=\"/_/app.css?v=");
    try buf.appendSlice(arena, assets.css_hash);
    try buf.appendSlice(arena, "\"><script src=\"/_/app.js?v=");
    try buf.appendSlice(arena, assets.js_hash);
    try buf.appendSlice(arena, "\" defer></script></head><body class=\"dash");
    if (options.sidebar_collapsed) try buf.appendSlice(arena, " sidebar-collapsed");
    try buf.appendSlice(arena, "\"><div class=\"app\">");
    try writeRail(&buf, arena, options);
    try writeSidebar(&buf, arena, options);
    try buf.appendSlice(arena, "<div class=\"main\"><header class=\"header\"><form method=\"post\" action=\"/sidebar\"><input type=\"hidden\" name=\"csrf\" value=\"");
    try http.appendEscaped(&buf, arena, options.csrf);
    try buf.appendSlice(arena, "\"><input type=\"hidden\" name=\"next\" value=\"");
    try http.appendEscaped(&buf, arena, options.route.path);
    try buf.appendSlice(arena, "\"><input type=\"hidden\" name=\"state\" value=\"");
    try buf.appendSlice(arena, if (options.sidebar_collapsed) "expanded" else "collapsed");
    try buf.appendSlice(arena, "\"><button type=\"submit\" aria-label=\"Toggle sidebar\">☰</button></form><nav class=\"crumb\" aria-label=\"Breadcrumb\">");
    try http.appendEscaped(&buf, arena, options.route.crumb_area);
    if (options.route.crumb_page.len != 0) {
        try buf.appendSlice(arena, " &gt; ");
        try http.appendEscaped(&buf, arena, options.route.crumb_page);
    }
    try buf.appendSlice(arena, "</nav></header><div class=\"content\">");
    try buf.appendSlice(arena, options.content);
    try buf.appendSlice(arena, "</div></div></div></body></html>");
    return buf.toOwnedSlice(arena);
}

pub fn emptyState(arena: std.mem.Allocator, title: []const u8, message: []const u8) ![]const u8 {
    var buf: std.ArrayList(u8) = .empty;
    try buf.appendSlice(arena, "<section class=\"card\"><h1>");
    try http.appendEscaped(&buf, arena, title);
    try buf.appendSlice(arena, "</h1><p class=\"muted\">");
    try http.appendEscaped(&buf, arena, message);
    try buf.appendSlice(arena, "</p></section>");
    return buf.toOwnedSlice(arena);
}

fn writeRail(buf: *std.ArrayList(u8), arena: std.mem.Allocator, options: ShellOptions) !void {
    try buf.appendSlice(arena, "<nav class=\"rail\" aria-label=\"Areas\"><details class=\"menu\"><summary class=\"switcher\" aria-label=\"Organization\">");
    if (options.organization.len != 0) try buf.append(arena, std.ascii.toUpper(options.organization[0])) else try buf.append(arena, 'O');
    try buf.appendSlice(arena, "</summary><div class=\"panel\"><strong>");
    try http.appendEscaped(buf, arena, options.organization);
    try buf.appendSlice(arena, "</strong><p><a href=\"/projects/new\">New project</a></p><p class=\"muted\">Invite members is coming in a later release.</p><button type=\"button\" disabled>Invite members</button></div></details>");
    try railLink(buf, arena, "/publishes", "Home", "H", std.mem.eql(u8, options.route.rail, "home"));
    try railLink(buf, arena, "/editor", "Editor", "E", std.mem.eql(u8, options.route.rail, "editor"));
    try railLink(buf, arena, "/analytics", "Analytics", "A", std.mem.eql(u8, options.route.rail, "analytics"));
    try buf.appendSlice(arena, "<div class=\"divider\"></div>");
    try railLink(buf, arena, "/settings/account", "Settings", "S", std.mem.eql(u8, options.route.rail, "settings"));
    try buf.appendSlice(arena, "<div class=\"spacer\"></div>");
    try placeholder(buf, arena, "Search", "Search will open a command palette in a later release.");
    try placeholder(buf, arena, "Inbox", "Inbox will list comments, invites and reviews in a later release.");
    try placeholder(buf, arena, "Get help", "Help will link to docs, support and keyboard shortcuts in a later release.");
    try buf.appendSlice(arena, "<details class=\"menu\"><summary aria-label=\"Profile\">");
    if (options.user.name.len != 0) try buf.append(arena, std.ascii.toUpper(options.user.name[0])) else try buf.append(arena, 'U');
    try buf.appendSlice(arena, "</summary><div class=\"panel\"><strong>");
    try http.appendEscaped(buf, arena, options.user.name);
    try buf.appendSlice(arena, "</strong><p class=\"muted\">");
    try http.appendEscaped(buf, arena, options.user.email);
    try buf.appendSlice(arena, "</p><p><a href=\"/settings/account\">Account settings</a></p><form method=\"post\" action=\"/sign-out\"><input type=\"hidden\" name=\"csrf\" value=\"");
    try http.appendEscaped(buf, arena, options.csrf);
    try buf.appendSlice(arena, "\"><button type=\"submit\">Sign out</button></form></div></details></nav>");
}

fn writeSidebar(buf: *std.ArrayList(u8), arena: std.mem.Allocator, options: ShellOptions) !void {
    try buf.appendSlice(arena, "<nav class=\"sidebar\" aria-label=\"");
    try http.appendEscaped(buf, arena, options.route.title);
    try buf.appendSlice(arena, "\"><h2>");
    try http.appendEscaped(buf, arena, options.route.title);
    try buf.appendSlice(arena, "</h2>");
    if (std.mem.eql(u8, options.route.area, "publishes")) {
        try sideLink(buf, arena, "/publishes", "Overview", options.route.path);
        try sideLink(buf, arena, "/publishes/previews", "Previews", options.route.path);
    } else if (std.mem.eql(u8, options.route.area, "editor")) {
        try sideLink(buf, arena, "/editor", "Files", options.route.path);
    } else if (std.mem.eql(u8, options.route.area, "analytics")) {
        try sideLink(buf, arena, "/analytics", "Overview", options.route.path);
    } else {
        try buf.appendSlice(arena, "<div class=\"group\">Account</div>");
        try sideLink(buf, arena, "/settings/account", "Profile", options.route.path);
        try sideLink(buf, arena, "/settings/personal/notifications", "Notifications", options.route.path);
        try buf.appendSlice(arena, "<div class=\"group\">Organization</div>");
        try sideLink(buf, arena, "/settings/organization/general", "General", options.route.path);
        try sideLink(buf, arena, "/settings/organization/members", "Members", options.route.path);
        try sideLink(buf, arena, "/settings/organization/api-keys", "API keys", options.route.path);
        try buf.appendSlice(arena, "<div class=\"group\">Project</div>");
        try sideLink(buf, arena, "/settings/project/details", "Details", options.route.path);
        try sideLink(buf, arena, "/settings/project/publishing", "Publishing", options.route.path);
        try sideLink(buf, arena, "/settings/project/git-settings", "Git settings", options.route.path);
    }
    try buf.appendSlice(arena, "</nav>");
}

fn railLink(buf: *std.ArrayList(u8), arena: std.mem.Allocator, href: []const u8, label: []const u8, glyph: []const u8, current: bool) !void {
    try buf.appendSlice(arena, "<a href=\"");
    try buf.appendSlice(arena, href);
    try buf.appendSlice(arena, "\" aria-label=\"");
    try buf.appendSlice(arena, label);
    try buf.appendSlice(arena, "\"");
    if (current) try buf.appendSlice(arena, " aria-current=\"page\"");
    try buf.appendSlice(arena, ">");
    try buf.appendSlice(arena, glyph);
    try buf.appendSlice(arena, "</a>");
}

fn sideLink(buf: *std.ArrayList(u8), arena: std.mem.Allocator, href: []const u8, label: []const u8, current_path: []const u8) !void {
    try buf.appendSlice(arena, "<a href=\"");
    try buf.appendSlice(arena, href);
    try buf.appendSlice(arena, "\"");
    if (std.mem.eql(u8, href, current_path)) try buf.appendSlice(arena, " aria-current=\"page\"");
    try buf.appendSlice(arena, ">");
    try http.appendEscaped(buf, arena, label);
    try buf.appendSlice(arena, "</a>");
}

fn placeholder(buf: *std.ArrayList(u8), arena: std.mem.Allocator, label: []const u8, message: []const u8) !void {
    try buf.appendSlice(arena, "<details class=\"menu\"><summary aria-label=\"");
    try buf.appendSlice(arena, label);
    try buf.appendSlice(arena, "\">");
    try buf.append(arena, label[0]);
    try buf.appendSlice(arena, "</summary><div class=\"panel\"><strong>");
    try buf.appendSlice(arena, label);
    try buf.appendSlice(arena, "</strong><p class=\"muted\">");
    try http.appendEscaped(buf, arena, message);
    try buf.appendSlice(arena, "</p></div></details>");
}

test "rail order hides Autopilot Assistant and MCP" {
    const gpa = std.testing.allocator;
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const html = try render(arena.allocator(), .{
        .route = findRoute("/publishes").?,
        .user = .{ .id = "1", .name = "Ada", .email = "ada@example.com", .password_hash = "x", .created_at = "t" },
        .organization = "Org",
        .csrf = "csrf",
        .sidebar_collapsed = false,
        .content = "<p>empty</p>",
    });
    const home = std.mem.indexOf(u8, html, "aria-label=\"Home\"").?;
    const editor = std.mem.indexOf(u8, html, "aria-label=\"Editor\"").?;
    const analytics = std.mem.indexOf(u8, html, "aria-label=\"Analytics\"").?;
    const settings = std.mem.indexOf(u8, html, "aria-label=\"Settings\"").?;
    const search = std.mem.indexOf(u8, html, "aria-label=\"Search\"").?;
    const inbox = std.mem.indexOf(u8, html, "aria-label=\"Inbox\"").?;
    const help = std.mem.indexOf(u8, html, "aria-label=\"Get help\"").?;
    const profile = std.mem.indexOf(u8, html, "aria-label=\"Profile\"").?;
    try std.testing.expect(home < editor and editor < analytics and analytics < settings);
    try std.testing.expect(settings < search and search < inbox and inbox < help and help < profile);
    try std.testing.expect(std.mem.indexOf(u8, html, "Autopilot") == null);
    try std.testing.expect(std.mem.indexOf(u8, html, "Assistant") == null);
    try std.testing.expect(std.mem.indexOf(u8, html, ">MCP<") == null);
    try std.testing.expect(std.mem.indexOf(u8, html, "Publishes &gt; Overview") != null);
    try std.testing.expect(std.mem.indexOf(u8, html, "aria-label=\"Areas\"") != null);
}
