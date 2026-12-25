const std = @import("std");
const dashboard = @import("dashboard.zig");

pub fn run(io: std.Io, gpa: std.mem.Allocator, args: []const []const u8, version: []const u8) !void {
    const data = flag(args, "--data") orelse ".openmint/data";
    const host = flag(args, "--host") orelse "127.0.0.1";
    const port = flagU16(args, "--port") orelse 4100;
    const secure = has(args, "--secure-cookies");

    dashboard.serve(io, gpa, .{
        .data_dir = data,
        .host = host,
        .port = port,
        .secure_cookies = secure,
        .version = version,
    }) catch |err| {
        switch (err) {
            error.DataDirIsFile => std.debug.print("openmint: data directory is a file: {s}\n", .{data}),
            error.DataDirUnwritable => std.debug.print("openmint: cannot use data directory: {s}\n", .{data}),
            error.Locked => std.debug.print("openmint: another server is using {s}\n", .{data}),
            error.Corrupt => std.debug.print("openmint: data directory is corrupted: {s}\n", .{data}),
            error.NewerFormat => std.debug.print("openmint: data directory format is newer than this server: {s}\n", .{data}),
            error.SecretsUnreadable => std.debug.print("openmint: cannot read the stored tokens: {s}/key is missing or does not match projects.json. Restore the file from the same backup\n", .{data}),
            error.AddressInUse => std.debug.print("openmint: port {d} is already in use\n", .{port}),
            else => std.debug.print("openmint: serve failed: {s}\n", .{@errorName(err)}),
        }
        std.process.exit(1);
    };
}

fn has(args: []const []const u8, name: []const u8) bool {
    for (args) |arg| if (std.mem.eql(u8, arg, name)) return true;
    return false;
}

fn flag(args: []const []const u8, name: []const u8) ?[]const u8 {
    for (args, 0..) |arg, i| {
        if (std.mem.eql(u8, arg, name) and i + 1 < args.len) return args[i + 1];
        if (std.mem.startsWith(u8, arg, name) and arg.len > name.len and arg[name.len] == '=') return arg[name.len + 1 ..];
    }
    return null;
}

fn flagU16(args: []const []const u8, name: []const u8) ?u16 {
    const text = flag(args, name) orelse return null;
    return std.fmt.parseInt(u16, text, 10) catch null;
}
