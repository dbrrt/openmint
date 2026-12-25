//! The preview server behind `dev`: builds in memory, rebuilds when a source
//! file changes, and serves the result. Runs until its task is cancelled.
const std = @import("std");
const util = @import("util.zig");
const pipeline = @import("pipeline.zig");
const remote = @import("remote.zig");

/// Receives one line per event. Lines are only valid during the call.
pub const Log = struct {
    ctx: *anyopaque,
    write: *const fn (ctx: *anyopaque, line: []const u8) void,

    pub fn print(self: Log, comptime fmt: []const u8, args: anytype) void {
        var buf: [1024]u8 = undefined;
        const line = std.fmt.bufPrint(&buf, fmt, args) catch buf[0..];
        self.write(self.ctx, line);
    }

    pub const stderr: Log = .{ .ctx = undefined, .write = toStderr };

    fn toStderr(_: *anyopaque, line: []const u8) void {
        std.debug.print("{s}\n", .{line});
    }
};

pub const Options = struct {
    root: []const u8,
    log: Log = .stderr,
};

pub const Listener = struct {
    server: std.Io.net.Server,
    port: u16,
};

/// Listens on `port`, or on the next free one of the `tries` ports from there.
pub fn listen(io: std.Io, host: []const u8, port: u16, tries: u16) !Listener {
    var n: u16 = 0;
    while (true) : (n += 1) {
        const candidate = std.math.add(u16, port, n) catch return error.AddressInUse;
        // `reuse_address` sets SO_REUSEPORT too, which lets two servers of one
        // user share a port, so ask whether anything answers there first.
        if (answers(io, candidate)) {
            if (n + 1 < tries) continue;
            return error.AddressInUse;
        }
        const address = try std.Io.net.IpAddress.parse(host, candidate);
        const server = address.listen(io, .{ .reuse_address = true }) catch |err| {
            if (err == error.AddressInUse and n + 1 < tries) continue;
            return err;
        };
        return .{ .server = server, .port = candidate };
    }
}

fn answers(io: std.Io, port: u16) bool {
    const address = std.Io.net.IpAddress.parse("127.0.0.1", port) catch return false;
    const stream = address.connect(io, .{ .mode = .stream }) catch return false;
    stream.close(io);
    return true;
}

/// `openmint dev`: listens on the loopback address and serves forever.
pub fn serve(io: std.Io, gpa: std.mem.Allocator, root: []const u8, port: u16) !void {
    var listener = try listen(io, "127.0.0.1", port, 1);
    defer listener.server.deinit(io);
    std.debug.print("OpenMint  http://127.0.0.1:{d}\n", .{listener.port});
    try run(io, gpa, &listener.server, .{ .root = root });
}

const State = struct {
    io: std.Io,
    gpa: std.mem.Allocator,
    options: Options,
    /// Held while a request reads or replaces `site`.
    lock: std.Io.Mutex = .init,
    site: ?*pipeline.Site = null,
    stamp: u64 = 0,
    downloads: remote.Cache,

    /// Rebuilds when a source file changed since the last request.
    fn refresh(self: *State) !*pipeline.Site {
        const next = pipeline.sourceStamp(self.io, self.gpa, self.options.root) catch self.stamp;
        if (self.site) |site| {
            if (next == self.stamp) return site;
            site.deinit();
            self.site = null;
        }
        const site = pipeline.buildCached(self.io, self.gpa, self.options.root, true, &self.downloads) catch |err| {
            self.options.log.print("build failed: {s}", .{@errorName(err)});
            return err;
        };
        self.site = site;
        self.stamp = next;
        var errors: usize = 0;
        for (site.diagnostics) |item| {
            if (item.severity != .@"error") continue;
            errors += 1;
            self.options.log.print("error: {s}", .{item.message});
        }
        self.options.log.print("built {d} pages, {d} errors", .{ site.page_count, errors });
        return site;
    }
};

/// Accepts connections until the calling task is cancelled.
pub fn run(io: std.Io, gpa: std.mem.Allocator, listener: *std.Io.net.Server, options: Options) !void {
    var state: State = .{ .io = io, .gpa = gpa, .options = options, .downloads = .init(gpa) };
    defer state.downloads.deinit();
    defer if (state.site) |site| site.deinit();
    // Browsers open spare connections and leave them idle, so one connection
    // must not hold up the next.
    var connections: std.Io.Group = .init;
    defer connections.cancel(io);

    while (true) {
        const stream = listener.accept(io) catch |err| switch (err) {
            error.Canceled => return,
            error.SocketNotListening => return err,
            else => {
                options.log.print("accept failed: {s}", .{@errorName(err)});
                try io.sleep(.fromMilliseconds(50), .awake);
                continue;
            },
        };
        connections.concurrent(io, handle, .{ &state, stream }) catch handle(&state, stream);
    }
}

fn handle(state: *State, stream: std.Io.net.Stream) void {
    const io = state.io;
    defer stream.close(io);
    var recv_buf: [16 * 1024]u8 = undefined;
    var send_buf: [16 * 1024]u8 = undefined;
    var reader = stream.reader(io, &recv_buf);
    var writer = stream.writer(io, &send_buf);
    var http_server = std.http.Server.init(&reader.interface, &writer.interface);
    var request = http_server.receiveHead() catch return;

    state.lock.lock(io) catch return;
    defer state.lock.unlock(io);
    // The reader going away mid-response is not an error of ours.
    answer(state, &request) catch {};
}

fn answer(state: *State, request: *std.http.Server.Request) !void {
    const gpa = state.gpa;
    const site = state.refresh() catch |err| {
        const message = try std.fmt.allocPrint(gpa, "Build failed: {s}\n", .{@errorName(err)});
        defer gpa.free(message);
        return respond(request, message, "text/plain; charset=utf-8", .internal_server_error);
    };

    const path = std.mem.sliceTo(request.head.target, '?');
    if (util.eql(path, "/__openmint/version")) {
        var buf: [32]u8 = undefined;
        const body = std.fmt.bufPrint(&buf, "{d}", .{state.stamp}) catch "0";
        return respond(request, body, "text/plain; charset=utf-8", .ok);
    }
    if (lookup(gpa, site, path)) |found| {
        try respond(request, found.body, found.content_type, .ok);
    } else if (site.files.get("404.html")) |body| {
        state.options.log.print("404 {s}", .{path});
        try respond(request, body, "text/html; charset=utf-8", .not_found);
    } else try respond(request, "Not found\n", "text/plain; charset=utf-8", .not_found);
}

const Found = struct { body: []const u8, content_type: []const u8 };

fn lookup(gpa: std.mem.Allocator, site: *pipeline.Site, target: []const u8) ?Found {
    const decoded = util.percentDecode(gpa, target) catch return null;
    defer gpa.free(decoded);
    const clean = util.normalizeUrl(gpa, decoded) catch return null;
    defer gpa.free(clean);
    if (util.eql(clean, "/")) {
        const body = site.files.get("index.html") orelse return null;
        return .{ .body = body, .content_type = "text/html; charset=utf-8" };
    }
    var rel = clean[1..];
    if (rel.len > 0 and rel[rel.len - 1] == '/') rel = rel[0 .. rel.len - 1];
    if (site.files.get(rel)) |body| return .{ .body = body, .content_type = util.contentType(rel) };
    const as_index = std.fmt.allocPrint(gpa, "{s}/index.html", .{rel}) catch return null;
    defer gpa.free(as_index);
    if (site.files.get(as_index)) |body| return .{ .body = body, .content_type = "text/html; charset=utf-8" };
    const as_html = std.fmt.allocPrint(gpa, "{s}.html", .{rel}) catch return null;
    defer gpa.free(as_html);
    if (site.files.get(as_html)) |body| return .{ .body = body, .content_type = "text/html; charset=utf-8" };
    return null;
}

fn respond(request: *std.http.Server.Request, body: []const u8, content_type: []const u8, status: std.http.Status) !void {
    try request.respond(body, .{
        .status = status,
        .keep_alive = false,
        .extra_headers = &.{
            .{ .name = "content-type", .value = content_type },
            .{ .name = "cache-control", .value = "no-store" },
        },
    });
}
