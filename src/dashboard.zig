const std = @import("std");
const http = @import("dashboard/http.zig");
const routes = @import("dashboard/routes.zig");
const store_mod = @import("dashboard/store.zig");
const auth = @import("dashboard/auth.zig");

pub const App = routes.App;
pub const Store = store_mod.Store;
pub const store = store_mod;
pub const auth_mod = auth;
pub const http_mod = http;

pub const ServeOptions = struct {
    data_dir: []const u8,
    host: []const u8,
    port: u16,
    secure_cookies: bool,
    version: []const u8,
};

pub const StartError = error{
    DataDirIsFile,
    DataDirUnwritable,
    Locked,
    Corrupt,
    NewerFormat,
    AddressInUse,
} || std.mem.Allocator.Error;

pub fn serve(io: std.Io, gpa: std.mem.Allocator, options: ServeOptions) !void {
    var store_state = store_mod.Store.open(io, gpa, options.data_dir) catch |err| switch (err) {
        error.DataDirIsFile, error.DataDirUnwritable, error.Locked, error.Corrupt, error.NewerFormat => return err,
        else => return err,
    };
    defer store_state.deinit();

    var limiter = auth.RateLimiter.init(gpa);
    defer limiter.deinit();

    var catalog = projects.Catalog.open(io, gpa, options.data_dir) catch |err| return err;
    defer catalog.deinit();

    var app = App{
        .io = io,
        .gpa = gpa,
        .store = &store_state,
        .catalog = &catalog,
        .limiter = &limiter,
        .secure_cookies = options.secure_cookies,
        .hash_params = auth.production_params,
        .version = options.version,
    };

    const address = try std.Io.net.IpAddress.parse(options.host, options.port);
    var listener = address.listen(io, .{ .reuse_address = false }) catch |err| switch (err) {
        error.AddressInUse => return error.AddressInUse,
        else => return err,
    };
    defer listener.deinit(io);

    std.debug.print("OpenMint dashboard  http://{s}:{d}\n", .{ options.host, options.port });

    while (true) {
        var stream = listener.accept(io) catch |err| {
            std.debug.print("openmint: accept failed: {s}\n", .{@errorName(err)});
            continue;
        };
        handleConnection(io, gpa, &app, stream) catch {};
        stream.close(io);
    }
}

fn handleConnection(io: std.Io, gpa: std.mem.Allocator, app: *App, stream: std.Io.net.Stream) !void {
    var recv_buf: [16 * 1024]u8 = undefined;
    var send_buf: [16 * 1024]u8 = undefined;
    var reader = stream.reader(io, &recv_buf);
    var writer = stream.writer(io, &send_buf);
    var http_server = std.http.Server.init(&reader.interface, &writer.interface);
    var request = http_server.receiveHead() catch return;

    var arena_impl = std.heap.ArenaAllocator.init(gpa);
    defer arena_impl.deinit();
    const arena = arena_impl.allocator();

    const target = request.head.target;
    const split = http.splitTarget(target);
    var cookie: []const u8 = "";
    var origin: ?[]const u8 = null;
    var referer: ?[]const u8 = null;
    var host: []const u8 = "";
    var hub_signature: []const u8 = "";
    var gitlab_token: []const u8 = "";
    var openmint_token: []const u8 = "";
    var headers = request.iterateHeaders();
    while (headers.next()) |header| {
        if (std.ascii.eqlIgnoreCase(header.name, "cookie")) cookie = try arena.dupe(u8, header.value);
        if (std.ascii.eqlIgnoreCase(header.name, "origin")) origin = try arena.dupe(u8, header.value);
        if (std.ascii.eqlIgnoreCase(header.name, "referer")) referer = try arena.dupe(u8, header.value);
        if (std.ascii.eqlIgnoreCase(header.name, "host")) host = try arena.dupe(u8, header.value);
        if (std.ascii.eqlIgnoreCase(header.name, "x-hub-signature-256")) hub_signature = try arena.dupe(u8, header.value);
        if (std.ascii.eqlIgnoreCase(header.name, "x-gitlab-token")) gitlab_token = try arena.dupe(u8, header.value);
        if (std.ascii.eqlIgnoreCase(header.name, "x-openmint-token")) openmint_token = try arena.dupe(u8, header.value);
    }
    const path = try arena.dupe(u8, split.path);
    const query = try arena.dupe(u8, split.query);

    var body: []const u8 = "";
    if (request.head.method.requestHasBody()) {
        if (request.head.content_length) |len| {
            if (len > 64 * 1024) {
                try request.respond("Request body too large\n", .{ .status = .payload_too_large, .keep_alive = false });
                return;
            }
        }
        var body_buf: [64 * 1024]u8 = undefined;
        const body_reader = request.readerExpectContinue(&body_buf) catch {
            try request.respond("Expectation failed\n", .{ .status = .expectation_failed, .keep_alive = false });
            return;
        };
        body = body_reader.allocRemaining(arena, .limited(64 * 1024)) catch {
            try request.respond("Request body too large\n", .{ .status = .payload_too_large, .keep_alive = false });
            return;
        };
    }

    const method: http.Method = switch (request.head.method) {
        .GET, .HEAD => .get,
        .POST => .post,
        else => .other,
    };

    const outgoing = app.handle(arena, .{
        .method = method,
        .path = path,
        .query = query,
        .cookie = cookie,
        .origin = origin,
        .referer = referer,
        .host = host,
        .body = body,
        .client_ip = "unknown",
        .hub_signature = hub_signature,
        .gitlab_token = gitlab_token,
        .openmint_token = openmint_token,
    }) catch {
        try request.respond("Internal error\n", .{ .status = .internal_server_error, .keep_alive = false });
        return;
    };

    var extra: std.ArrayList(std.http.Header) = .empty;
    try extra.append(arena, .{ .name = "content-type", .value = outgoing.content_type });
    var has_cache = false;
    for (outgoing.headers) |header| {
        if (std.ascii.eqlIgnoreCase(header.name, "cache-control")) has_cache = true;
        try extra.append(arena, .{ .name = header.name, .value = header.value });
    }
    if (!has_cache) try extra.append(arena, .{ .name = "cache-control", .value = "no-store" });

    try request.respond(outgoing.body, .{
        .status = outgoing.status,
        .keep_alive = false,
        .extra_headers = extra.items,
    });
}

pub const routes_mod = routes;
pub const shell = @import("dashboard/shell.zig");
pub const assets = @import("dashboard/assets.zig");
pub const pages = @import("dashboard/pages.zig");
pub const projects = @import("dashboard/projects.zig");
pub const sites = @import("dashboard/sites.zig");
