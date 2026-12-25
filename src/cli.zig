//! The commands of `omint`. Names, flags and exit codes follow the `mint` CLI
//! as described in `.claude/skills/mintlify-parity/references/cli.md`.
const std = @import("std");
const openmint = @import("openmint");
const openapi = openmint.openapi;
const cli_args = @import("cli_args.zig");
const tui = @import("tui.zig");

const a11y = openmint.a11y;
const base_path = openmint.base_path;
const links = openmint.links;
const lint = openmint.lint;
const pipeline = openmint.pipeline;
const server = openmint.server;
const util = openmint.util;
const Command = cli_args.Command;
const Flag = cli_args.Flag;
const Parsed = cli_args.Parsed;
const Project = openmint.project.Project;

pub const default_port = 3000;
const port_tries = 20;

/// Exit codes: the checks passed, the checks failed, omint could not run.
const passed: u8 = 0;
const failed: u8 = 1;
const cannot_run: u8 = 2;

pub const Context = struct {
    io: std.Io,
    gpa: std.mem.Allocator,
    arena: std.mem.Allocator,
    env: *const std.process.Environ.Map,
    out: *std.Io.Writer,
    color: bool,

    fn paint(self: Context, code: []const u8) []const u8 {
        return if (self.color) code else "";
    }
};

const Entry = struct {
    command: Command,
    run: *const fn (Context, Parsed) anyerror!u8,
};

const files_flag: Flag = .{ .name = "files", .kind = .list, .arg = "<paths>", .help = "Only look at these files, folders or patterns" };

const commands = [_]Entry{
    .{ .run = runUi, .command = .{ .name = "ui", .summary = "Open the terminal UI. The default on a terminal", .flags = &.{
        .{ .name = "port", .kind = .value, .arg = "<port>", .help = "Port of the preview server (default 3000)" },
        .{ .name = "screenshot", .kind = .value, .arg = "<view>", .help = "Print one view as text and exit" },
    } } },
    .{ .run = runNew, .command = .{ .name = "new", .summary = "Create a site", .flags = &.{
        .{ .name = "name", .kind = .value, .arg = "<name>", .help = "Project name" },
        .{ .name = "theme", .kind = .value, .arg = "<theme>", .help = "One of the nine themes" },
        .{ .name = "force", .help = "Write into a folder that is not empty" },
    } } },
    .{ .run = runDev, .command = .{ .name = "dev", .summary = "Preview the site and reload on save", .flags = &.{
        .{ .name = "port", .kind = .value, .arg = "<port>", .help = "Port (default 3000). The next free one is used when it is taken" },
        .{ .name = "host", .help = "Listen on the network, not only on this machine" },
        .{ .name = "no-open", .help = "Do not open the browser" },
        .{ .name = "disable-prefetch", .help = "Accepted for compatibility; nothing is prefetched" },
    } } },
    .{ .run = runBuild, .command = .{ .name = "build", .summary = "Write the static site", .flags = &.{
        .{ .name = "out", .kind = .value, .arg = "<folder>", .help = "Output folder (default dist). A relative one is inside the docs folder" },
        .{ .name = "base-path", .kind = .value, .arg = "<path>", .help = "The folder the site is served from, such as /docs (default the root)" },
    } } },
    .{ .run = runExport, .command = .{ .name = "export", .summary = "Write the static site as a zip archive", .flags = &.{
        .{ .name = "output", .kind = .value, .arg = "<path>", .help = "Archive path (default export.zip)" },
        .{ .name = "base-path", .kind = .value, .arg = "<path>", .help = "The folder the site is served from, such as /docs (default the root)" },
    } } },
    .{ .run = runValidate, .command = .{ .name = "validate", .summary = "Check pages, navigation and OpenAPI files", .flags = &.{
        files_flag,
        .{ .name = "disable", .kind = .commas, .arg = "<rules>", .help = "Turn off rules or groups, or all" },
        .{ .name = "enable", .kind = .commas, .arg = "<rules>", .help = "Turn on rules or groups" },
        .{ .name = "fix", .help = "Fix what can be fixed, then check again" },
        .{ .name = "format", .kind = .value, .arg = "text|json", .help = "Report format (default text)" },
        .{ .name = "no-build", .help = "Skip the rules that need a build" },
    } } },
    .{ .run = runOpenapiCheck, .command = .{ .name = "openapi-check", .args = "<file>", .summary = "Check one OpenAPI file" } },
    .{ .run = runBrokenLinks, .command = .{ .name = "broken-links", .summary = "Find links that lead nowhere", .flags = &.{
        files_flag,
        .{ .name = "check-anchors", .help = "Also check /page#section links" },
        .{ .name = "check-redirects", .help = "Also check the redirects of docs.json" },
        .{ .name = "check-snippets", .help = "Also check snippet imports" },
        .{ .name = "links-to", .kind = .value, .arg = "<page>", .help = "List the links to this page instead" },
    } } },
    .{ .run = runA11y, .command = .{ .name = "a11y", .summary = "Check alternative text and colour contrast", .flags = &.{
        .{ .name = "skip-contrast", .help = "Skip the contrast check" },
        .{ .name = "skip-alt-text", .help = "Skip the alternative text check" },
    } } },
    .{ .run = runServe, .command = .{ .name = "serve", .args = "", .max_positionals = 0, .summary = "Start the self-hosted dashboard", .flags = &.{
        .{ .name = "data", .kind = .value, .arg = "<folder>", .help = "Data folder (default .openmint/data)" },
        .{ .name = "port", .kind = .value, .arg = "<port>", .help = "Port (default 4100)" },
        .{ .name = "host", .kind = .value, .arg = "<address>", .help = "Address (default 127.0.0.1)" },
        .{ .name = "secure-cookies", .help = "Set it when the dashboard is behind HTTPS" },
    } } },
    .{ .run = runVersion, .command = .{ .name = "version", .args = "", .max_positionals = 0, .summary = "Print the version" } },
};

/// `mint` commands omint does not have, so the message can say why.
const planned = "format og migrate upgrade";
const hosted = "login logout status signup deploy claim add-domain analytics agent instructions score feedback config update ai mcp";

pub fn main(ctx: Context, args: []const []const u8) !u8 {
    if (args.len == 0) {
        const io = ctx.io;
        if (try std.Io.File.stdin().isTty(io) and try std.Io.File.stdout().isTty(io)) return runUi(ctx, .{});
        try usage(ctx.out);
        return cannot_run;
    }
    const word = args[0];
    if (oneOf(word, "help --help -h")) {
        if (args.len > 1) if (find(args[1])) |entry| {
            try help(ctx.out, entry.command);
            return passed;
        };
        try usage(ctx.out);
        return passed;
    }
    if (oneOf(word, "--version -v")) return runVersion(ctx, .{});
    const entry = find(word) orelse {
        if (oneOf(word, planned)) {
            complain("{s} is not available yet", .{word});
        } else if (oneOf(word, hosted)) {
            complain("{s} talks to Mintlify's hosted service, which omint does not use. See `omint serve` for a dashboard of your own", .{word});
        } else {
            complain("unknown command {s}. Run `omint help`", .{word});
        }
        return cannot_run;
    };
    for (args[1..]) |arg| if (oneOf(arg, "--help -h")) {
        try help(ctx.out, entry.command);
        return passed;
    };
    switch (try cli_args.parse(ctx.arena, entry.command, args[1..])) {
        .ok => |parsed| return entry.run(ctx, parsed),
        .bad => |message| {
            complain("{s}. Run `omint help {s}`", .{ message, entry.command.name });
            return cannot_run;
        },
    }
}

fn find(name: []const u8) ?Entry {
    for (commands) |entry| if (util.eql(entry.command.name, name)) return entry;
    return null;
}

fn oneOf(word: []const u8, list: []const u8) bool {
    var it = std.mem.tokenizeScalar(u8, list, ' ');
    while (it.next()) |item| if (util.eql(item, word)) return true;
    return false;
}

fn complain(comptime fmt: []const u8, args: anytype) void {
    std.debug.print("Error: " ++ fmt ++ "\n", args);
}

fn usage(out: *std.Io.Writer) !void {
    try out.print("omint {s}\nDocumentation sites from docs.json and MDX.\n\nUsage: omint [command]\n\n", .{openmint.version});
    for (commands) |entry| try out.print("  {s: <14}{s}\n", .{ entry.command.name, entry.command.summary });
    try out.writeAll(
        \\
        \\Without a command, omint opens the terminal UI. The site is the folder
        \\with docs.json: the current one, its docs folder, or the one you name.
        \\`omint help <command>` lists the flags of a command.
        \\
    );
}

fn help(out: *std.Io.Writer, command: Command) !void {
    try out.print("{s}\n\nUsage: omint {s}{s}{s}{s}\n", .{
        command.summary,
        command.name,
        if (command.args.len > 0) " " else "",
        command.args,
        if (command.flags.len > 0) " [flags]" else "",
    });
    if (command.flags.len == 0) return;
    try out.writeAll("\n");
    for (command.flags) |flag| {
        const gap = if (flag.arg.len > 0) " " else "";
        const width = 2 + flag.name.len + gap.len + flag.arg.len;
        try out.print("  --{s}{s}{s}", .{ flag.name, gap, flag.arg });
        try out.splatByteAll(' ', if (width < 26) 26 - width else 2);
        try out.print("{s}\n", .{flag.help});
    }
}

/// The docs folder named on the command line, or null after explaining.
fn docsRoot(ctx: Context, args: Parsed) !?[]const u8 {
    const start = args.positional(0) orelse ".";
    return pipeline.discover(ctx.io, ctx.arena, start) catch |err| switch (err) {
        error.DocsNotFound => {
            complain("no docs.json in {s} or {s}/docs. `omint new` creates a site", .{ start, start });
            return null;
        },
        error.MintJsonOnly => {
            complain("{s}", .{pipeline.mint_json_message});
            return null;
        },
        else => return err,
    };
}

fn portOf(args: Parsed, default: u16) ?u16 {
    const text = args.value("port") orelse return default;
    return std.fmt.parseInt(u16, text, 10) catch {
        complain("--port must be a number from 0 to 65535, not {s}", .{text});
        return null;
    };
}

fn runOpenapiCheck(ctx: Context, parsed: cli_args.Parsed) !u8 {
    if (parsed.positionals.len == 0) {
        complain("name the file to check: omint openapi-check openapi.yaml", .{});
        return cannot_run;
    }
    const path = parsed.positionals[0];
    const text = util.readAll(ctx.io, ctx.arena, path) catch |err| {
        complain("cannot read {s}: {s}", .{ path, @errorName(err) });
        return cannot_run;
    };
    var failure: openapi.Failure = .{};
    const spec = openapi.parse(ctx.arena, path, text, &failure) catch |err| {
        if (err == error.OutOfMemory) return err;
        try ctx.out.print("{s}: {s}\n", .{ path, failure.message });
        return failed;
    };
    const ops = try openapi.collect(ctx.arena, spec);
    try ctx.out.print("{s} is valid: {d} operations and webhooks\n", .{ path, ops.len });
    return passed;
}

fn runVersion(ctx: Context, _: Parsed) !u8 {
    try ctx.out.print("omint {s}\n", .{openmint.version});
    return passed;
}

fn runUi(ctx: Context, args: Parsed) !u8 {
    const root = try docsRoot(ctx, args) orelse return cannot_run;
    const port = portOf(args, default_port) orelse return cannot_run;
    if (args.value("screenshot")) |view| {
        tui.screenshot(ctx.io, ctx.gpa, root, view, ctx.out) catch |err| switch (err) {
            error.UnknownView => {
                complain("no view called {s}", .{view});
                return cannot_run;
            },
            else => return err,
        };
        return passed;
    }
    const io = ctx.io;
    if (!try std.Io.File.stdin().isTty(io) or !try std.Io.File.stdout().isTty(io)) {
        complain("the terminal UI needs a terminal", .{});
        return cannot_run;
    }
    try tui.run(io, ctx.gpa, ctx.env, root, port);
    return passed;
}

fn runNew(ctx: Context, args: Parsed) !u8 {
    const dir = args.positional(0) orelse ".";
    const themes = openmint.themes.names();
    const interactive = try std.Io.File.stdin().isTty(ctx.io);

    if (!args.has("force") and !try isEmpty(ctx, dir)) {
        complain("{s} is not empty. Name another folder, or pass --force", .{dir});
        return cannot_run;
    }
    var name = args.value("name");
    var theme = args.value("theme");
    if ((name == null or theme == null) and !interactive) {
        complain("pass --name and --theme when there is no terminal to ask on", .{});
        return cannot_run;
    }
    if (name == null) name = try ask(ctx, "Project name", "My docs");
    if (theme == null) {
        try ctx.out.writeAll("Themes:");
        for (themes) |item| try ctx.out.print(" {s}", .{item});
        try ctx.out.writeAll("\n");
        theme = try ask(ctx, "Theme", "mint");
    }
    for (themes) |item| {
        if (util.eql(item, theme.?)) break;
    } else {
        complain("no theme called {s}", .{theme.?});
        return cannot_run;
    }
    try openmint.starter.create(ctx.io, ctx.gpa, dir, .{
        .name = name.?,
        .theme = theme.?,
        .program = "omint",
        .overwrite = args.has("force"),
    });
    return passed;
}

fn isEmpty(ctx: Context, path: []const u8) !bool {
    var dir = std.Io.Dir.cwd().openDir(ctx.io, path, .{ .iterate = true }) catch |err| switch (err) {
        error.FileNotFound => return true,
        else => return err,
    };
    defer dir.close(ctx.io);
    var it = dir.iterate();
    while (try it.next(ctx.io)) |entry| if (!util.eql(entry.name, ".git")) return false;
    return true;
}

fn ask(ctx: Context, question: []const u8, default: []const u8) ![]const u8 {
    try ctx.out.print("{s} [{s}]: ", .{ question, default });
    try ctx.out.flush();
    var buf: [1024]u8 = undefined;
    // Unbuffered beyond one line: the terminal hands lines over one by one.
    var reader = std.Io.File.stdin().readerStreaming(ctx.io, &buf);
    const line = reader.interface.takeDelimiterExclusive('\n') catch return default;
    const answer = util.trim(line);
    return if (answer.len == 0) default else ctx.arena.dupe(u8, answer);
}

fn runDev(ctx: Context, args: Parsed) !u8 {
    const root = try docsRoot(ctx, args) orelse return cannot_run;
    const port = portOf(args, default_port) orelse return cannot_run;
    const host = if (args.has("host")) "0.0.0.0" else "127.0.0.1";
    var listener = server.listen(ctx.io, host, port, port_tries) catch |err| {
        complain("cannot listen on port {d}: {s}", .{ port, @errorName(err) });
        return cannot_run;
    };
    defer listener.server.deinit(ctx.io);
    if (listener.port != port) std.debug.print("Port {d} is in use, using {d}\n", .{ port, listener.port });
    const url = try std.fmt.allocPrint(ctx.arena, "http://localhost:{d}", .{listener.port});
    std.debug.print("omint  {s}\n", .{url});
    if (args.has("host")) std.debug.print("Listening on every network address of this machine\n", .{});
    if (!args.has("no-open") and ctx.env.get("CI") == null) openBrowser(ctx.io, ctx.env, url) catch {};
    try server.run(ctx.io, ctx.gpa, &listener.server, .{ .root = root });
    return passed;
}

/// Hands `url` to the desktop. Does nothing on a machine without one.
pub fn openBrowser(io: std.Io, env: *const std.process.Environ.Map, url: []const u8) !void {
    const mac = @import("builtin").os.tag == .macos;
    if (!mac and env.get("DISPLAY") == null and env.get("WAYLAND_DISPLAY") == null) return error.NoDesktop;
    const script = if (mac) "open \"$1\" >/dev/null 2>&1 &" else "command -v xdg-open >/dev/null || exit 1; xdg-open \"$1\" >/dev/null 2>&1 &";
    var child = try std.process.spawn(io, .{
        .argv = &.{ "/bin/sh", "-c", script, "sh", url },
        .stdin = .ignore,
        .stdout = .ignore,
        .stderr = .ignore,
    });
    const term = try child.wait(io);
    if (term != .exited or term.exited != 0) return error.NoBrowser;
}

fn printDiagnostics(site: *const pipeline.Site) void {
    for (site.diagnostics) |item|
        std.debug.print("{s}: {s}\n", .{ if (item.severity == .@"error") "error" else "warning", item.message });
}

fn runBuild(ctx: Context, args: Parsed) !u8 {
    const root = try docsRoot(ctx, args) orelse return cannot_run;
    const base = try basePath(ctx, args) orelse return cannot_run;
    var site = try pipeline.build(ctx.io, ctx.gpa, root, false);
    defer site.deinit();
    printDiagnostics(site);
    if (site.hasErrors()) return failed;
    try base_path.move(site, base);
    const out = args.value("out") orelse "dist";
    const dest = if (std.fs.path.isAbsolute(out)) out else try util.join(ctx.arena, &.{ root, out });
    try pipeline.emit(site, ctx.io, dest);
    try ctx.out.print("Built {d} pages into {s}\n", .{ site.page_count, dest });
    return passed;
}

fn runExport(ctx: Context, args: Parsed) !u8 {
    const root = try docsRoot(ctx, args) orelse return cannot_run;
    const base = try basePath(ctx, args) orelse return cannot_run;
    var site = try pipeline.build(ctx.io, ctx.gpa, root, false);
    defer site.deinit();
    printDiagnostics(site);
    if (site.hasErrors()) return failed;
    try base_path.move(site, base);
    const path = args.value("output") orelse "export.zip";
    // An earlier archive inside the docs folder counts as an asset; leave it out.
    const target = try std.fs.path.resolve(ctx.arena, &.{path});
    var entries: std.ArrayList(openmint.archive.Entry) = .empty;
    var it = site.files.iterator();
    while (it.next()) |file| {
        const from = try std.fs.path.resolve(ctx.arena, &.{ root, file.key_ptr.* });
        if (!util.eql(from, target)) try entries.append(ctx.arena, .{ .name = file.key_ptr.*, .data = file.value_ptr.* });
    }
    std.mem.sort(openmint.archive.Entry, entries.items, {}, struct {
        fn before(_: void, a: openmint.archive.Entry, b: openmint.archive.Entry) bool {
            return std.mem.lessThan(u8, a.name, b.name);
        }
    }.before);
    const bytes = try openmint.archive.write(ctx.gpa, entries.items);
    defer ctx.gpa.free(bytes);
    try util.writeAll(ctx.io, path, bytes);
    try ctx.out.print("Exported {d} pages into {s}\n", .{ site.page_count, path });
    return passed;
}

/// The folder in `--base-path`, or null after explaining.
fn basePath(ctx: Context, args: Parsed) !?[]const u8 {
    const text = args.value("base-path") orelse return "";
    return try base_path.parse(ctx.arena, text) orelse {
        complain("{s}, not {s}", .{ base_path.rule, text });
        return null;
    };
}

/// Whether `--files` matches at least one page.
fn filesExist(project: *const Project, files: []const []const u8) bool {
    if (files.len == 0) return true;
    for (project.sources) |source| if (lint.selected(files, source.path)) return true;
    complain("--files matches no page", .{});
    return false;
}

fn runValidate(ctx: Context, args: Parsed) !u8 {
    const selection: lint.Selection = .{
        .enable = args.list("enable"),
        .disable = args.list("disable"),
        .build = !args.has("no-build"),
    };
    if (selection.unknown()) |name| {
        complain("no rule or group called {s}", .{name});
        return cannot_run;
    }
    const format = args.value("format") orelse "text";
    if (!oneOf(format, "text json")) {
        complain("--format is text or json, not {s}", .{format});
        return cannot_run;
    }
    const files = args.list("files");
    const root = try docsRoot(ctx, args) orelse return cannot_run;
    var project = try Project.load(ctx.io, ctx.gpa, root);
    defer project.deinit();
    if (!filesExist(&project, files)) return cannot_run;

    var fixed: ?[]const lint.Fixed = null;
    if (args.has("fix")) {
        fixed = try lint.fix(ctx.arena, &project, selection, files);
        const fresh = try Project.load(ctx.io, ctx.gpa, root);
        project.deinit();
        project = fresh;
    }
    const findings = try lint.check(&project, selection, files);
    if (util.eql(format, "json")) {
        try report(ctx, &project, selection, findings, fixed);
    } else {
        for (fixed orelse &.{}) |item|
            try ctx.out.print("fixed {s}:{d} {s}: \"{s}\" -> \"{s}\"\n", .{ item.file, item.line, item.rule, item.before, item.after });
        try printFindings(ctx, findings);
    }
    for (findings) |item| if (item.severity == .@"error") return failed;
    return passed;
}

fn printFindings(ctx: Context, findings: []const lint.Finding) !void {
    const out = ctx.out;
    var file: []const u8 = "";
    var errors: usize = 0;
    var fixable: usize = 0;
    for (findings) |item| {
        if (!util.eql(item.file, file)) {
            if (file.len > 0) try out.writeAll("\n");
            try out.print("{s}{s}{s}\n", .{ ctx.paint("\x1b[1m"), item.file, ctx.paint("\x1b[0m") });
            file = item.file;
        }
        const bad = item.severity == .@"error";
        errors += @intFromBool(bad);
        fixable += @intFromBool(item.edits.len > 0);
        try out.writeAll("  ");
        if (item.line > 0) try out.print("{d}:{d}  ", .{ item.line, item.column });
        try out.print("{s}{s}{s}  {s}  {s}{s}{s}\n", .{
            ctx.paint(if (bad) "\x1b[31m" else "\x1b[33m"),
            if (bad) "error" else "warning",
            ctx.paint("\x1b[0m"),
            item.message,
            ctx.paint("\x1b[2m"),
            item.rule,
            ctx.paint("\x1b[0m"),
        });
    }
    if (findings.len == 0) return out.writeAll("No problems found\n");
    const warnings = findings.len - errors;
    try out.print("\n{d} {s}, {d} {s}\n", .{ errors, plural(errors, "error"), warnings, plural(warnings, "warning") });
    if (fixable > 0) try out.print("{d} can be fixed with --fix\n", .{fixable});
}

fn plural(n: usize, comptime word: []const u8) []const u8 {
    return if (n == 1) word else word ++ "s";
}

/// The JSON report of `validate --format json`.
fn report(ctx: Context, project: *const Project, selection: lint.Selection, findings: []const lint.Finding, fixed: ?[]const lint.Fixed) !void {
    var errors: usize = 0;
    var build_errors: usize = 0;
    var build_rules = false;
    for (lint.rules) |rule| {
        if (rule.build and selection.has(rule.id)) build_rules = true;
    }
    for (findings) |item| if (item.severity == .@"error") {
        errors += 1;
        if (lint.ruleOf(item.rule)) |rule| build_errors += @intFromBool(rule.build);
    };
    var json: std.json.Stringify = .{ .writer = ctx.out, .options = .{ .whitespace = .indent_2 } };
    try json.beginObject();
    try field(&json, "passed", errors == 0);
    try json.objectField("summary");
    try json.beginObject();
    try field(&json, "errors", errors);
    try field(&json, "warnings", findings.len - errors);
    try json.objectField("byRule");
    try json.beginObject();
    for (lint.rules) |rule| {
        var count: usize = 0;
        for (findings) |item| count += @intFromBool(util.eql(item.rule, rule.id));
        if (count > 0) try field(&json, rule.id, count);
    }
    try json.endObject();
    try json.endObject();
    try json.objectField("diagnostics");
    try json.beginArray();
    for (findings) |item| {
        try json.beginObject();
        try field(&json, "rule", item.rule);
        try field(&json, "group", if (lint.ruleOf(item.rule)) |rule| rule.group else "config");
        try field(&json, "severity", @tagName(item.severity));
        try field(&json, "file", item.file);
        if (item.line > 0) {
            try field(&json, "line", item.line);
            try field(&json, "column", item.column);
        }
        try field(&json, "message", item.message);
        if (item.edits.len > 0) {
            const source = project.source(item.file).?;
            try json.objectField("fix");
            try json.beginObject();
            try field(&json, "before", source.text[item.edits[0].start..item.edits[0].end]);
            try field(&json, "after", item.edits[0].text);
            try json.endObject();
        }
        try json.endObject();
    }
    try json.endArray();
    try json.objectField("build");
    try json.beginObject();
    try field(&json, "ran", build_rules);
    if (build_rules) {
        try field(&json, "passed", build_errors == 0);
    } else try field(&json, "reason", if (selection.build) "no build rules" else "disabled");
    try json.endObject();
    if (fixed) |items| {
        try json.objectField("fixed");
        try json.write(items);
    }
    try json.endObject();
    try ctx.out.writeAll("\n");
}

fn field(json: *std.json.Stringify, name: []const u8, value: anytype) !void {
    try json.objectField(name);
    try json.write(value);
}

fn runBrokenLinks(ctx: Context, args: Parsed) !u8 {
    const files = args.list("files");
    const root = try docsRoot(ctx, args) orelse return cannot_run;
    var project = try Project.load(ctx.io, ctx.gpa, root);
    defer project.deinit();
    if (!filesExist(&project, files)) return cannot_run;
    var checker = try links.Checker.init(&project);
    checker.anchors = args.has("check-anchors");
    const arena = project.arena();

    if (args.value("links-to")) |target| {
        if (links.hasScheme(target) or util.starts(target, "#")) {
            complain("--links-to takes the path of a page, such as /guides/setup", .{});
            return cannot_run;
        }
        const path = pipeline.cutSuffix(target);
        const fragment = if (std.mem.findScalar(u8, target, '#')) |i| target[i + 1 ..] else "";
        var count: usize = 0;
        for (project.sources) |*source| {
            if (!lint.selected(files, source.path)) continue;
            for (try links.collect(arena, source)) |link| {
                if (!try checker.leadsTo(link, path, fragment)) continue;
                count += 1;
                try ctx.out.print("{s}:{d}  {s}\n", .{ source.path, source.at(link.offset).line, link.target });
            }
        }
        try ctx.out.print("{d} {s} to {s}\n", .{ count, plural(count, "link"), target });
        return passed;
    }

    var broken: usize = 0;
    for (project.sources) |*source| {
        if (!lint.selected(files, source.path)) continue;
        for (try links.collect(arena, source)) |link| switch (try checker.check(link)) {
            .ok, .external => {},
            .broken => |why| {
                broken += 1;
                const at = source.at(link.offset);
                try ctx.out.print("{s}:{d}:{d}  {s}  {s}\n", .{ source.path, at.line, at.column, link.target, why });
            },
        };
    }
    if (args.has("check-redirects")) for (try checker.deadRedirects()) |rule| {
        broken += 1;
        try ctx.out.print("docs.json  {s} redirects to {s}  no such page\n", .{ rule.source, rule.destination });
    };
    if (args.has("check-snippets")) {
        const only: lint.Selection = .{ .disable = &.{"all"}, .enable = &.{ "missing-file", "missing-snippet" } };
        for (try lint.check(&project, only, files)) |item| {
            if (util.eql(item.rule, "parse-error")) continue;
            broken += 1;
            try ctx.out.print("{s}:{d}:{d}  {s}\n", .{ item.file, item.line, item.column, item.message });
        }
    }
    if (broken == 0) {
        try ctx.out.writeAll("No broken links\n");
        return passed;
    }
    try ctx.out.print("\n{d} broken {s}\n", .{ broken, plural(broken, "link") });
    return failed;
}

fn runA11y(ctx: Context, args: Parsed) !u8 {
    const root = try docsRoot(ctx, args) orelse return cannot_run;
    var project = try Project.load(ctx.io, ctx.gpa, root);
    defer project.deinit();
    var problems: usize = 0;
    if (!args.has("skip-contrast")) for (try a11y.contrasts(&project)) |item| {
        if (!item.passes()) problems += 1;
        try ctx.out.print("{s}  {s} {s} on {s}: {d:.2}:1", .{
            if (item.passes()) "pass" else "fail", item.name, item.color, item.background, item.ratio,
        });
        try ctx.out.writeAll(if (item.passes()) "\n" else ", needs 4.5:1\n");
    };
    if (!args.has("skip-alt-text")) for (try a11y.altText(&project)) |item| {
        problems += 1;
        try ctx.out.print("fail  {s}:{d}:{d}  {s}\n", .{ item.file, item.line, item.column, item.message });
    };
    if (problems == 0) {
        try ctx.out.writeAll("No accessibility problems found\n");
        return passed;
    }
    try ctx.out.print("\n{d} {s}\n", .{ problems, plural(problems, "problem") });
    return failed;
}

fn runServe(ctx: Context, args: Parsed) !u8 {
    const port = portOf(args, 4100) orelse return cannot_run;
    // cli_serve explains a failure itself and exits.
    var argv: std.ArrayList([]const u8) = .empty;
    try argv.appendSlice(ctx.arena, &.{ "omint", "serve", "--port", try std.fmt.allocPrint(ctx.arena, "{d}", .{port}) });
    for ([_][]const u8{ "data", "host" }) |name| if (args.value(name)) |value|
        try argv.appendSlice(ctx.arena, &.{ try std.fmt.allocPrint(ctx.arena, "--{s}", .{name}), value });
    if (args.has("secure-cookies")) try argv.append(ctx.arena, "--secure-cookies");
    try openmint.cli_serve.run(ctx.io, ctx.gpa, argv.items, openmint.version);
    return passed;
}

const Outcome = struct { code: u8, text: []const u8 };

fn invoke(arena: std.mem.Allocator, args: []const []const u8) !Outcome {
    var env = std.process.Environ.Map.init(arena);
    var out: std.Io.Writer.Allocating = .init(arena);
    const code = try main(.{ .io = std.testing.io, .gpa = std.testing.allocator, .arena = arena, .env = &env, .out = &out.writer, .color = false }, args);
    return .{ .code = code, .text = out.written() };
}

test "exit codes and reports" {
    const t = std.testing;
    var arena_state = std.heap.ArenaAllocator.init(t.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var fixture = try lint.Fixture.init(&.{.{ "index.mdx", "---\ntitle: A\n---\n[x](/gone) a<br>b\n" }});
    defer fixture.deinit();
    const root = fixture.root;

    const text = try invoke(arena, &.{ "validate", root });
    try t.expectEqual(1, text.code);
    try t.expect(std.mem.find(u8, text.text, "4:13  error  <br> must close itself") != null);
    try t.expect(std.mem.find(u8, text.text, "1 can be fixed with --fix") != null);

    const json = try invoke(arena, &.{ "validate", root, "--format", "json" });
    const value = try std.json.parseFromSliceLeaky(std.json.Value, arena, json.text, .{});
    try t.expect(!value.object.get("passed").?.bool);
    try t.expectEqual(1, value.object.get("summary").?.object.get("byRule").?.object.get("void-tags").?.integer);
    try t.expect(value.object.get("build").?.object.get("ran").?.bool);

    try t.expectEqual(0, (try invoke(arena, &.{ "validate", root, "--disable", "void-tags" })).code);

    const broken = try invoke(arena, &.{ "broken-links", root });
    try t.expectEqual(1, broken.code);
    try t.expect(std.mem.find(u8, broken.text, "index.mdx:4:5  /gone  no such page") != null);
    const to = try invoke(arena, &.{ "broken-links", root, "--links-to", "/gone" });
    try t.expectEqual(0, to.code);
    try t.expect(std.mem.startsWith(u8, to.text, "index.mdx:4  /gone\n1 link"));

    const fixed = try invoke(arena, &.{ "validate", root, "--fix" });
    try t.expectEqual(0, fixed.code);
    try t.expect(std.mem.startsWith(u8, fixed.text, "fixed index.mdx:4 void-tags"));

    try t.expectEqual(0, (try invoke(arena, &.{ "a11y", root, "--skip-contrast" })).code);
    const zip_path = try util.join(arena, &.{ root, "out.zip" });
    try t.expectEqual(0, (try invoke(arena, &.{ "export", root, "--output", zip_path })).code);
    try t.expect(util.exists(t.io, zip_path));
    try t.expectEqual(0, (try invoke(arena, &.{ "build", root, "--out", "moved", "--base-path", "docs" })).code);
    const page = try util.readAll(t.io, arena, try util.join(arena, &.{ root, "moved", "index.html" }));
    try t.expect(std.mem.find(u8, page, "data-base=\"/docs\"") != null);
    try t.expectEqual(2, (try invoke(arena, &.{ "build", root, "--base-path", "../docs" })).code);
    try t.expectEqual(0, (try invoke(arena, &.{"version"})).code);
    try t.expectEqual(0, (try invoke(arena, &.{ "help", "validate" })).code);
}
