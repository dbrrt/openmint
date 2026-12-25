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
    {
        try catalog.mutex.lock(io);
        defer catalog.mutex.unlock(io);
        try catalog.resumeQueued();
    }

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

    try run(io, gpa, &app, &listener);
}

/// Answers requests until the calling task is cancelled. Each connection has a
/// task of its own, because browsers and scanners leave connections idle.
fn run(io: std.Io, gpa: std.mem.Allocator, app: *App, listener: *std.Io.net.Server) !void {
    var clock: Clock = .{ .io = io, .gpa = gpa };
    defer clock.open.deinit(gpa);
    var tasks: std.Io.Group = .init;
    defer tasks.cancel(io);
    try tasks.concurrent(io, Clock.watch, .{&clock});
    while (true) {
        const stream = listener.accept(io) catch |err| switch (err) {
            error.Canceled => return,
            error.SocketNotListening => return err,
            else => {
                std.debug.print("openmint: accept failed: {s}\n", .{@errorName(err)});
                io.sleep(.fromMilliseconds(50), .awake) catch return;
                continue;
            },
        };
        tasks.concurrent(io, connection, .{ io, gpa, app, &clock, stream }) catch connection(io, gpa, app, &clock, stream);
    }
}

/// Ends connections that take too long to ask or to read the answer.
const Clock = struct {
    io: std.Io,
    gpa: std.mem.Allocator,
    mutex: std.Io.Mutex = .init,
    open: std.ArrayList(*Entry) = .empty,
    ask_ms: i64 = 30 * std.time.ms_per_s,
    answer_ms: i64 = 5 * std.time.ms_per_min,

    const Entry = struct { stream: std.Io.net.Stream, deadline: i64 };

    fn now(self: *Clock) i64 {
        return @intCast(@divFloor(std.Io.Timestamp.now(self.io, .awake).nanoseconds, std.time.ns_per_ms));
    }

    fn add(self: *Clock, entry: *Entry) !void {
        self.mutex.lockUncancelable(self.io);
        defer self.mutex.unlock(self.io);
        entry.deadline = self.now() + self.ask_ms;
        try self.open.append(self.gpa, entry);
    }

    fn answering(self: *Clock, entry: *Entry) void {
        self.mutex.lockUncancelable(self.io);
        defer self.mutex.unlock(self.io);
        entry.deadline = self.now() + self.answer_ms;
    }

    /// Before the stream is closed, so that `watch` never touches a closed one.
    fn remove(self: *Clock, entry: *Entry) void {
        self.mutex.lockUncancelable(self.io);
        defer self.mutex.unlock(self.io);
        for (self.open.items, 0..) |item, i| if (item == entry) {
            _ = self.open.swapRemove(i);
            return;
        };
    }

    fn watch(self: *Clock) void {
        while (true) {
            self.io.sleep(.fromMilliseconds(@min(1000, self.ask_ms)), .awake) catch return;
            self.mutex.lock(self.io) catch return;
            defer self.mutex.unlock(self.io);
            const at = self.now();
            for (self.open.items) |entry| if (entry.deadline <= at) entry.stream.shutdown(self.io, .both) catch {};
        }
    }
};

fn connection(io: std.Io, gpa: std.mem.Allocator, app: *App, clock: *Clock, stream: std.Io.net.Stream) void {
    defer stream.close(io);
    var entry: Clock.Entry = .{ .stream = stream, .deadline = 0 };
    clock.add(&entry) catch return;
    defer clock.remove(&entry);
    // The other side going away is not an error of ours.
    handleConnection(io, gpa, app, clock, &entry) catch {};
}

/// GitHub sends at most 25 MB for a push. Forms are small.
fn bodyLimit(path: []const u8) usize {
    return if (std.mem.startsWith(u8, path, "/hooks/")) 25 * 1024 * 1024 else 64 * 1024;
}

/// The address without its port.
fn peer(arena: std.mem.Allocator, address: std.Io.net.IpAddress) ![]const u8 {
    const text = try std.fmt.allocPrint(arena, "{f}", .{address});
    return text[0 .. std.mem.findScalarLast(u8, text, ':') orelse text.len];
}

fn handleConnection(io: std.Io, gpa: std.mem.Allocator, app: *App, clock: *Clock, entry: *Clock.Entry) !void {
    const stream = entry.stream;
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
        const limit = bodyLimit(path);
        if (request.head.content_length) |len| {
            if (len > limit) {
                try request.respond("Request body too large\n", .{ .status = .payload_too_large, .keep_alive = false });
                return;
            }
        }
        var body_buf: [64 * 1024]u8 = undefined;
        const body_reader = request.readerExpectContinue(&body_buf) catch {
            try request.respond("Expectation failed\n", .{ .status = .expectation_failed, .keep_alive = false });
            return;
        };
        body = body_reader.allocRemaining(arena, .limited(limit)) catch {
            try request.respond("Request body too large\n", .{ .status = .payload_too_large, .keep_alive = false });
            return;
        };
    }

    const method: http.Method = switch (request.head.method) {
        .GET, .HEAD => .get,
        .POST => .post,
        else => .other,
    };

    clock.answering(entry);
    const outgoing = app.handle(arena, .{
        .method = method,
        .path = path,
        .query = query,
        .cookie = cookie,
        .origin = origin,
        .referer = referer,
        .host = host,
        .body = body,
        .client_ip = try peer(arena, stream.socket.address),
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

test "an idle connection holds up nobody and is ended" {
    const io = std.testing.io;
    const gpa = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const dir = try std.fmt.allocPrint(arena, ".zig-cache/tmp/{s}", .{tmp.sub_path});
    var store_state = try store_mod.Store.open(io, gpa, dir);
    defer store_state.deinit();
    var catalog = try projects.Catalog.open(io, gpa, dir);
    defer catalog.deinit();
    var limiter = auth.RateLimiter.init(gpa);
    defer limiter.deinit();
    var app: App = .{ .io = io, .gpa = gpa, .store = &store_state, .catalog = &catalog, .limiter = &limiter, .secure_cookies = false, .hash_params = auth.test_params, .version = "0.1.0" };

    const loopback = try std.Io.net.IpAddress.parse("127.0.0.1", 0);
    var listener = try loopback.listen(io, .{});
    defer listener.deinit(io);
    var server = try io.concurrent(run, .{ io, gpa, &app, &listener });
    defer server.cancel(io) catch {};

    const address = listener.socket.address;
    const idle = try address.connect(io, .{ .mode = .stream });
    defer idle.close(io);
    const busy = try address.connect(io, .{ .mode = .stream });
    defer busy.close(io);
    var buf: [1024]u8 = undefined;
    var writer = busy.writer(io, &buf);
    try writer.interface.writeAll("GET /publishes HTTP/1.1\r\nHost: e.test\r\n\r\n");
    try writer.interface.flush();
    var read_buf: [1024]u8 = undefined;
    var reader = busy.reader(io, &read_buf);
    const answer = try reader.interface.allocRemaining(arena, .limited(64 * 1024));
    try std.testing.expect(std.mem.startsWith(u8, answer, "HTTP/1.1 303"));
}

test "a connection past its time is shut down" {
    const io = std.testing.io;
    const loopback = try std.Io.net.IpAddress.parse("127.0.0.1", 0);
    var listener = try loopback.listen(io, .{});
    defer listener.deinit(io);
    const client = try listener.socket.address.connect(io, .{ .mode = .stream });
    defer client.close(io);
    const stream = try listener.accept(io);
    defer stream.close(io);

    var clock: Clock = .{ .io = io, .gpa = std.testing.allocator, .ask_ms = 20 };
    defer clock.open.deinit(std.testing.allocator);
    var entry: Clock.Entry = .{ .stream = stream, .deadline = 0 };
    try clock.add(&entry);
    defer clock.remove(&entry);
    var task = try io.concurrent(Clock.watch, .{&clock});
    defer task.cancel(io);
    var buf: [16]u8 = undefined;
    var reader = stream.reader(io, &buf);
    try std.testing.expectError(error.EndOfStream, reader.interface.takeByte());
}

test "webhooks may be large, and peers have no port" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    try std.testing.expect(bodyLimit("/hooks/sample") > bodyLimit("/sign-in"));
    try std.testing.expectEqualStrings("10.0.0.7", try peer(arena.allocator(), try .parse("10.0.0.7", 5123)));
    try std.testing.expectEqualStrings("[::1]", try peer(arena.allocator(), try .parse("::1", 5123)));
}
