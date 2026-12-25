//! `omint`: the command line and terminal UI of OpenMint.
const std = @import("std");
const cli = @import("cli.zig");

pub fn main(init: std.process.Init) !u8 {
    const arena = init.arena.allocator();
    const args = try init.minimal.args.toSlice(arena);
    const stdout = std.Io.File.stdout();
    var buf: [4096]u8 = undefined;
    var writer = stdout.writerStreaming(init.io, &buf);
    const color = init.environ_map.get("NO_COLOR") == null and try stdout.isTty(init.io);
    const code = try cli.main(.{
        .io = init.io,
        .gpa = init.gpa,
        .arena = arena,
        .env = init.environ_map,
        .out = &writer.interface,
        .color = color,
    }, args[1..]);
    // A closed pipe, as in `omint help | head -1`, is not worth a trace.
    writer.interface.flush() catch {};
    return code;
}

test {
    _ = cli;
    _ = @import("cli_args.zig");
    _ = @import("tui.zig");
}
