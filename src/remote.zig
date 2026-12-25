//! Downloads the files that docs.json names by web address. Nothing else in a
//! build uses the network.
const std = @import("std");
const util = @import("util.zig");

const size_limit = 32 * 1024 * 1024;
const patience_ms = 30_000;
const poll_ms = 20;

pub const Failure = error{ OutOfMemory, Canceled, Unreachable };

pub fn isAddress(path: []const u8) bool {
    return util.starts(path, "https://") or util.starts(path, "http://");
}

/// The body at `url`. `message` says what went wrong.
pub fn fetch(arena: std.mem.Allocator, io: std.Io, url: []const u8, message: *[]const u8) Failure![]const u8 {
    // The standard client has no time limit, so the download runs beside a clock.
    var done = std.atomic.Value(bool).init(false);
    var task = io.concurrent(download, .{ arena, io, url, &done }) catch {
        return settle(arena, download(arena, io, url, &done), message);
    };
    var waited: u32 = 0;
    while (!done.load(.acquire) and waited < patience_ms) : (waited += poll_ms) {
        io.sleep(.fromMilliseconds(poll_ms), .awake) catch {
            _ = task.cancel(io) catch {};
            return error.Canceled;
        };
    }
    if (done.load(.acquire)) return settle(arena, task.await(io), message);
    _ = task.cancel(io) catch {};
    message.* = "the server did not answer in 30 seconds";
    return error.Unreachable;
}

const Reply = struct { status: std.http.Status, body: []const u8 };

fn settle(arena: std.mem.Allocator, result: anyerror!Reply, message: *[]const u8) Failure![]const u8 {
    const reply = result catch |err| {
        if (err == error.OutOfMemory) return error.OutOfMemory;
        if (err == error.Canceled) return error.Canceled;
        message.* = if (err == error.WriteFailed) "the file is larger than 32 MB" else try std.fmt.allocPrint(arena, "the download failed ({s})", .{@errorName(err)});
        return error.Unreachable;
    };
    if (reply.status == .ok) return reply.body;
    message.* = try std.fmt.allocPrint(arena, "the server answered with status {d}", .{@intFromEnum(reply.status)});
    return error.Unreachable;
}

fn download(arena: std.mem.Allocator, io: std.Io, url: []const u8, done: *std.atomic.Value(bool)) anyerror!Reply {
    defer done.store(true, .release);
    // The pages are only used as far as the file reaches.
    const space = try std.heap.page_allocator.alloc(u8, size_limit);
    defer std.heap.page_allocator.free(space);
    var body: std.Io.Writer = .fixed(space);
    var client: std.http.Client = .{ .allocator = std.heap.smp_allocator, .io = io };
    defer client.deinit();
    const result = try client.fetch(.{ .location = .{ .url = url }, .response_writer = &body, .keep_alive = false });
    return .{ .status = result.status, .body = try arena.dupe(u8, body.buffered()) };
}

/// Downloads that the preview server keeps, so that saving a page does not
/// fetch every file again.
pub const Cache = struct {
    arena: std.heap.ArenaAllocator,
    entries: std.StringHashMapUnmanaged(Entry) = .empty,

    const Entry = struct { text: []const u8, at: std.Io.Timestamp };
    const lifetime_s = 300;

    pub fn init(gpa: std.mem.Allocator) Cache {
        return .{ .arena = .init(gpa) };
    }

    pub fn deinit(self: *Cache) void {
        self.arena.deinit();
    }

    pub fn fetch(self: *Cache, arena: std.mem.Allocator, io: std.Io, url: []const u8, message: *[]const u8) Failure![]const u8 {
        const now = std.Io.Timestamp.now(io, .awake);
        if (self.entries.get(url)) |entry| if (entry.at.durationTo(now).toSeconds() < lifetime_s) return entry.text;
        const text = try @import("remote.zig").fetch(arena, io, url, message);
        const own = self.arena.allocator();
        try self.entries.put(own, try own.dupe(u8, url), .{ .text = try own.dupe(u8, text), .at = now });
        return text;
    }
};

const TestServer = struct {
    listener: std.Io.net.Server,
    hits: usize = 0,

    fn run(self: *TestServer, io: std.Io) void {
        while (true) {
            const stream = self.listener.accept(io) catch return;
            defer stream.close(io);
            var in: [4096]u8 = undefined;
            var out: [4096]u8 = undefined;
            var reader = stream.reader(io, &in);
            var writer = stream.writer(io, &out);
            var server = std.http.Server.init(&reader.interface, &writer.interface);
            var request = server.receiveHead() catch continue;
            self.hits += 1;
            const found = util.eql(request.head.target, "/spec");
            request.respond(if (found) "openapi: 3.1.0" else "no", .{ .status = if (found) .ok else .not_found, .keep_alive = false }) catch {};
        }
    }
};

test "downloads, status codes and the preview cache" {
    const t = std.testing;
    const io = t.io;
    var arena_state = std.heap.ArenaAllocator.init(t.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const address = try std.Io.net.IpAddress.parse("127.0.0.1", 0);
    var server = TestServer{ .listener = try address.listen(io, .{}) };
    defer server.listener.deinit(io);
    var task = try io.concurrent(TestServer.run, .{ &server, io });
    defer task.cancel(io);
    const base = try std.fmt.allocPrint(arena, "http://127.0.0.1:{d}", .{server.listener.socket.address.getPort()});

    var message: []const u8 = "";
    try t.expectError(error.Unreachable, fetch(arena, io, try std.mem.concat(arena, u8, &.{ base, "/gone" }), &message));
    try t.expectEqualStrings("the server answered with status 404", message);

    var cache = Cache.init(t.allocator);
    defer cache.deinit();
    const url = try std.mem.concat(arena, u8, &.{ base, "/spec" });
    for (0..2) |_| try t.expectEqualStrings("openapi: 3.1.0", try cache.fetch(arena, io, url, &message));
    try t.expectEqual(@as(usize, 2), server.hits);
}
