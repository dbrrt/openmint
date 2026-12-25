const std = @import("std");
const openmint = @import("openmint");
const pipeline = openmint.pipeline;
const starter = openmint.starter;
const server = openmint.server;
const cli_serve = openmint.cli_serve;

const version = openmint.version;

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const args = try init.minimal.args.toSlice(arena);
    if (args.len < 2 or has(args, "--help") or has(args, "-h")) {
        usage();
        if (args.len < 2) std.process.exit(1);
        return;
    }
    const command = args[1];
    if (std.mem.eql(u8, command, "init")) {
        const dir = positional(args, 2) orelse ".";
        try starter.init(init.io, init.gpa, dir);
        return;
    }
    if (std.mem.eql(u8, command, "serve")) {
        try cli_serve.run(init.io, init.gpa, args, version);
        return;
    }
    if (std.mem.eql(u8, command, "dev") or std.mem.eql(u8, command, "build") or std.mem.eql(u8, command, "validate")) {
        const start = positional(args, 2) orelse ".";
        const root = pipeline.discover(init.io, arena, start) catch |err| switch (err) {
            error.DocsNotFound => {
                std.debug.print("openmint: no docs.json in {s} or {s}/docs\n", .{ start, start });
                std.process.exit(1);
            },
            error.MintJsonOnly => {
                std.debug.print("openmint: {s}\n", .{pipeline.mint_json_message});
                std.process.exit(1);
            },
            else => return err,
        };
        if (std.mem.eql(u8, command, "dev")) {
            const port = flagU16(args, "--port") orelse 3000;
            try server.serve(init.io, init.gpa, root, port);
            return;
        }
        const base_text = flag(args, "--base-path") orelse "";
        const base = try openmint.base_path.parse(arena, base_text) orelse {
            std.debug.print("openmint: {s}, not {s}\n", .{ openmint.base_path.rule, base_text });
            std.process.exit(1);
        };
        var site = try pipeline.build(init.io, init.gpa, root, false);
        defer site.deinit();
        printDiagnostics(site);
        if (std.mem.eql(u8, command, "build") and !site.hasErrors()) {
            const out = flag(args, "--out") orelse "dist";
            const out_dir = if (std.fs.path.isAbsolute(out)) try arena.dupe(u8, out) else try std.fs.path.join(arena, &.{ root, out });
            try openmint.base_path.move(site, base);
            try pipeline.emit(site, init.io, out_dir);
            std.debug.print("Built {d} pages into {s}\n", .{ site.page_count, out_dir });
        }
        if (site.hasErrors()) std.process.exit(1);
        return;
    }
    std.debug.print("openmint: unknown command '{s}'\n", .{command});
    usage();
    std.process.exit(1);
}

fn usage() void {
    std.debug.print(
        \\OpenMint {s}
        \\Generate a documentation site from docs.json and MDX.
        \\
        \\Usage:
        \\  openmint init [directory]
        \\  openmint dev [directory] [--port 3000]
        \\  openmint build [directory] [--out dist] [--base-path /docs]
        \\  openmint validate [directory]
        \\  openmint serve [--data .openmint/data] [--port 4100] [--host 127.0.0.1]
        \\
        \\docs.json is read from the directory, or from directory/docs when the
        \\root has no docs.json.
        \\
    , .{version});
}

fn has(args: []const []const u8, name: []const u8) bool {
    for (args) |arg| if (std.mem.eql(u8, arg, name)) return true;
    return false;
}

fn positional(args: []const []const u8, start: usize) ?[]const u8 {
    var i = start;
    while (i < args.len) : (i += 1) {
        if (std.mem.startsWith(u8, args[i], "-")) {
            if (i + 1 < args.len and !std.mem.startsWith(u8, args[i + 1], "-") and needsValue(args[i])) i += 1;
            continue;
        }
        return args[i];
    }
    return null;
}

fn needsValue(arg: []const u8) bool {
    return std.mem.eql(u8, arg, "--port") or std.mem.eql(u8, arg, "--out") or std.mem.eql(u8, arg, "--base-path");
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

fn printDiagnostics(site: *pipeline.Site) void {
    for (site.diagnostics) |item| {
        const label: []const u8 = if (item.severity == .@"error") "error" else "warning";
        std.debug.print("{s}: {s}\n", .{ label, item.message });
    }
}
