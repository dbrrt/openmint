const std = @import("std");
const util = @import("util.zig");
const pipeline = @import("pipeline.zig");

pub fn serve(io: std.Io, gpa: std.mem.Allocator, root: []const u8, port: u16) !void {
    const address = try std.Io.net.IpAddress.parse("127.0.0.1", port);
    var listener = try address.listen(io, .{ .reuse_address = true });
    defer listener.deinit(io);
    std.debug.print("OpenMint  http://127.0.0.1:{d}\n", .{port});

    var stamp: u64 = 0;
    var site: ?*pipeline.Site = null;
    defer if (site) |current| current.deinit();

    while (true) {
        var stream = listener.accept(io) catch |err| {
            std.debug.print("openmint: accept failed: {s}\n", .{@errorName(err)});
            continue;
        };
        defer stream.close(io);

        var recv_buf: [16 * 1024]u8 = undefined;
        var send_buf: [16 * 1024]u8 = undefined;
        var reader = stream.reader(io, &recv_buf);
        var writer = stream.writer(io, &send_buf);
        var http_server = std.http.Server.init(&reader.interface, &writer.interface);
        var request = http_server.receiveHead() catch continue;

        const next = pipeline.sourceStamp(io, gpa, root) catch stamp;
        if (site == null or next != stamp) {
            if (site) |current| current.deinit();
            site = pipeline.build(io, gpa, root, true) catch |err| {
                const message = try std.fmt.allocPrint(gpa, "Build failed: {s}\n", .{@errorName(err)});
                defer gpa.free(message);
                try respond(&request, message, "text/plain; charset=utf-8", .internal_server_error);
                site = null;
                continue;
            };
            stamp = next;
            const current = site.?;
            if (current.hasErrors()) {
                std.debug.print("openmint: rebuilt with errors\n", .{});
                for (current.diagnostics) |item| if (item.severity == .@"error") std.debug.print("  error: {s}\n", .{item.message});
            }
        }

        const target = request.head.target;
        const path = std.mem.sliceTo(target, '?');
        if (util.eql(path, "/__openmint/version")) {
            var buf: [32]u8 = undefined;
            const body = std.fmt.bufPrint(&buf, "{d}", .{stamp}) catch "0";
            try respond(&request, body, "text/plain; charset=utf-8", .ok);
            continue;
        }

        const current = site.?;
        if (lookup(gpa, current, path)) |found| {
            try respond(&request, found.body, found.content_type, .ok);
        } else if (current.files.get("404.html")) |body| {
            try respond(&request, body, "text/html; charset=utf-8", .not_found);
        } else try respond(&request, "Not found\n", "text/plain; charset=utf-8", .not_found);
    }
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
