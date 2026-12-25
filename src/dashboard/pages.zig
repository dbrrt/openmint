const std = @import("std");
const http = @import("http.zig");
const assets = @import("assets.zig");

pub const FieldError = struct {
    field: []const u8,
    message: []const u8,
};

pub fn setupPage(arena: std.mem.Allocator, csrf: []const u8, values: SetupValues, errors: []const FieldError) ![]const u8 {
    var buf: std.ArrayList(u8) = .empty;
    try buf.appendSlice(arena, "<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width, initial-scale=1\"><title>Set up OpenMint</title><link rel=\"stylesheet\" href=\"/_/app.css?v=");
    try buf.appendSlice(arena, assets.css_hash);
    try buf.appendSlice(arena, "\"></head><body class=\"auth\"><main><h1>Set up this instance</h1><p>Create the owner account and organization.</p>");
    try writeErrors(&buf, arena, errors);
    try buf.appendSlice(arena, "<form method=\"post\" action=\"/setup\"><input type=\"hidden\" name=\"csrf\" value=\"");
    try http.appendEscaped(&buf, arena, csrf);
    try buf.appendSlice(arena, "\">");
    try field(&buf, arena, "name", "Your name", "text", values.name, errors);
    try field(&buf, arena, "email", "Email", "email", values.email, errors);
    try field(&buf, arena, "password", "Password", "password", "", errors);
    try field(&buf, arena, "organization", "Organization name", "text", values.organization, errors);
    try buf.appendSlice(arena, "<p><button type=\"submit\">Create owner account</button></p></form></main></body></html>");
    return buf.toOwnedSlice(arena);
}

pub const SetupValues = struct {
    name: []const u8 = "",
    email: []const u8 = "",
    organization: []const u8 = "",
};

pub fn signInPage(arena: std.mem.Allocator, csrf: []const u8, next: []const u8, message: ?[]const u8) ![]const u8 {
    var buf: std.ArrayList(u8) = .empty;
    try buf.appendSlice(arena, "<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width, initial-scale=1\"><title>Sign in · OpenMint</title><link rel=\"stylesheet\" href=\"/_/app.css?v=");
    try buf.appendSlice(arena, assets.css_hash);
    try buf.appendSlice(arena, "\"></head><body class=\"auth\"><main><h1>Sign in</h1>");
    if (message) |text| {
        try buf.appendSlice(arena, "<p class=\"error\">");
        try http.appendEscaped(&buf, arena, text);
        try buf.appendSlice(arena, "</p>");
    }
    try buf.appendSlice(arena, "<form method=\"post\" action=\"/sign-in\"><input type=\"hidden\" name=\"csrf\" value=\"");
    try http.appendEscaped(&buf, arena, csrf);
    try buf.appendSlice(arena, "\"><input type=\"hidden\" name=\"next\" value=\"");
    try http.appendEscaped(&buf, arena, next);
    try buf.appendSlice(arena, "\"><label for=\"email\">Email</label><input id=\"email\" name=\"email\" type=\"email\" autocomplete=\"username\" required><label for=\"password\">Password</label><input id=\"password\" name=\"password\" type=\"password\" autocomplete=\"current-password\" required><p><button type=\"submit\">Sign in</button></p></form></main></body></html>");
    return buf.toOwnedSlice(arena);
}

pub fn messagePage(arena: std.mem.Allocator, title: []const u8, message: []const u8) ![]const u8 {
    var buf: std.ArrayList(u8) = .empty;
    try buf.appendSlice(arena, "<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width, initial-scale=1\"><title>");
    try http.appendEscaped(&buf, arena, title);
    try buf.appendSlice(arena, "</title><link rel=\"stylesheet\" href=\"/_/app.css?v=");
    try buf.appendSlice(arena, assets.css_hash);
    try buf.appendSlice(arena, "\"></head><body class=\"auth\"><main><h1>");
    try http.appendEscaped(&buf, arena, title);
    try buf.appendSlice(arena, "</h1><p>");
    try http.appendEscaped(&buf, arena, message);
    try buf.appendSlice(arena, "</p></main></body></html>");
    return buf.toOwnedSlice(arena);
}

pub fn projectForm(arena: std.mem.Allocator, csrf: []const u8, errors: []const FieldError) ![]const u8 {
    var buf: std.ArrayList(u8) = .empty;
    try buf.appendSlice(arena, "<section class=\"card\"><h1>New project</h1>");
    try writeErrors(&buf, arena, errors);
    try buf.appendSlice(arena, "<form method=\"post\" action=\"/projects/new\"><input type=\"hidden\" name=\"csrf\" value=\"");
    try http.appendEscaped(&buf, arena, csrf);
    try buf.appendSlice(arena, "\"><label for=\"name\">Name</label><input id=\"name\" name=\"name\" type=\"text\"><label for=\"slug\">Site address</label><input id=\"slug\" name=\"slug\" type=\"text\"><label for=\"source\">Source</label><input id=\"source\" name=\"source\" type=\"text\" value=\"local\"><label for=\"local_path\">Local path</label><input id=\"local_path\" name=\"local_path\" type=\"text\"><label for=\"git_url\">Git URL</label><input id=\"git_url\" name=\"git_url\" type=\"text\"><label for=\"branch\">Deployment branch</label><input id=\"branch\" name=\"branch\" type=\"text\" value=\"main\"><label for=\"content_dir\">Content directory</label><input id=\"content_dir\" name=\"content_dir\" type=\"text\"><p><button type=\"submit\">Create project</button></p></form></section>");
    return buf.toOwnedSlice(arena);
}

pub const GitSettings = struct {
    project: []const u8 = "",
    git_url: []const u8 = "",
    branch: []const u8 = "main",
    content_dir: []const u8 = "",
    webhook_url: []const u8 = "",
    secret: []const u8 = "",
};

pub fn gitSettingsForm(arena: std.mem.Allocator, csrf: []const u8, values: GitSettings) ![]const u8 {
    var buf: std.ArrayList(u8) = .empty;
    try buf.appendSlice(arena, "<section class=\"card\"><h1>Git settings</h1><form method=\"post\" action=\"/settings/project/git-settings\"><input type=\"hidden\" name=\"csrf\" value=\"");
    try http.appendEscaped(&buf, arena, csrf);
    try buf.appendSlice(arena, "\"><input type=\"hidden\" name=\"project\" value=\"");
    try http.appendEscaped(&buf, arena, values.project);
    try buf.appendSlice(arena, "\"><label for=\"git_url\">Repository</label><input id=\"git_url\" name=\"git_url\" type=\"text\" value=\"");
    try http.appendEscaped(&buf, arena, values.git_url);
    try buf.appendSlice(arena, "\"><label for=\"branch\">Deployment branch</label><input id=\"branch\" name=\"branch\" type=\"text\" value=\"");
    try http.appendEscaped(&buf, arena, values.branch);
    try buf.appendSlice(arena, "\"><label for=\"content_dir\">docs.json is in a subdirectory</label><input id=\"content_dir\" name=\"content_dir\" type=\"text\" value=\"");
    try http.appendEscaped(&buf, arena, values.content_dir);
    try buf.appendSlice(arena, "\"><label for=\"token\">Access token</label><input id=\"token\" name=\"token\" type=\"password\" value=\"\"><p><button type=\"submit\">Save Git settings</button></p></form><p>Webhook URL</p><p><code>");
    try http.appendEscaped(&buf, arena, values.webhook_url);
    try buf.appendSlice(arena, "</code></p><p>Webhook secret</p><p><code>");
    try http.appendEscaped(&buf, arena, values.secret);
    try buf.appendSlice(arena, "</code></p></section>");
    return buf.toOwnedSlice(arena);
}

pub fn accountForms(arena: std.mem.Allocator, csrf: []const u8, name: []const u8, email: []const u8, errors: []const FieldError) ![]const u8 {
    var buf: std.ArrayList(u8) = .empty;
    try buf.appendSlice(arena, "<div class=\"stack\"><section class=\"card\"><h1>Profile</h1><p class=\"muted\">");
    try http.appendEscaped(&buf, arena, email);
    try buf.appendSlice(arena, "</p>");
    try writeErrors(&buf, arena, errors);
    try buf.appendSlice(arena, "<form method=\"post\" action=\"/settings/account/profile\"><input type=\"hidden\" name=\"csrf\" value=\"");
    try http.appendEscaped(&buf, arena, csrf);
    try buf.appendSlice(arena, "\">");
    try field(&buf, arena, "name", "Name", "text", name, errors);
    try buf.appendSlice(arena, "<p><button type=\"submit\">Save name</button></p></form></section><section class=\"card\"><h2>Password</h2><form method=\"post\" action=\"/settings/account/password\"><input type=\"hidden\" name=\"csrf\" value=\"");
    try http.appendEscaped(&buf, arena, csrf);
    try buf.appendSlice(arena, "\">");
    try field(&buf, arena, "current", "Current password", "password", "", errors);
    try field(&buf, arena, "password", "New password", "password", "", errors);
    try buf.appendSlice(arena, "<p><button type=\"submit\">Change password</button></p></form></section></div>");
    return buf.toOwnedSlice(arena);
}

fn field(buf: *std.ArrayList(u8), arena: std.mem.Allocator, name: []const u8, label: []const u8, kind: []const u8, value: []const u8, errors: []const FieldError) !void {
    try buf.appendSlice(arena, "<label for=\"");
    try buf.appendSlice(arena, name);
    try buf.appendSlice(arena, "\">");
    try http.appendEscaped(buf, arena, label);
    try buf.appendSlice(arena, "</label><input id=\"");
    try buf.appendSlice(arena, name);
    try buf.appendSlice(arena, "\" name=\"");
    try buf.appendSlice(arena, name);
    try buf.appendSlice(arena, "\" type=\"");
    try buf.appendSlice(arena, kind);
    try buf.appendSlice(arena, "\" value=\"");
    try http.appendEscaped(buf, arena, value);
    try buf.appendSlice(arena, "\"");
    if (errorFor(errors, name) != null) {
        try buf.appendSlice(arena, " aria-invalid=\"true\" aria-describedby=\"");
        try buf.appendSlice(arena, name);
        try buf.appendSlice(arena, "-error\"");
    }
    try buf.appendSlice(arena, ">");
    if (errorFor(errors, name)) |message| {
        try buf.appendSlice(arena, "<p class=\"error\" id=\"");
        try buf.appendSlice(arena, name);
        try buf.appendSlice(arena, "-error\">");
        try http.appendEscaped(buf, arena, message);
        try buf.appendSlice(arena, "</p>");
    }
}

fn writeErrors(buf: *std.ArrayList(u8), arena: std.mem.Allocator, errors: []const FieldError) !void {
    if (errors.len == 0) return;
    try buf.appendSlice(arena, "<div class=\"error\" role=\"alert\">");
    for (errors) |item| {
        try buf.appendSlice(arena, "<p>");
        try http.appendEscaped(buf, arena, item.message);
        try buf.appendSlice(arena, "</p>");
    }
    try buf.appendSlice(arena, "</div>");
}

fn errorFor(errors: []const FieldError, field_name: []const u8) ?[]const u8 {
    for (errors) |item| if (std.mem.eql(u8, item.field, field_name)) return item.message;
    return null;
}
