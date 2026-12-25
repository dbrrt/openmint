//! The terminal UI of `omint`, laid out like k9s: facts, keys and logo on top,
//! one table at a time in the middle, `:` to jump between views, `/` to filter,
//! breadcrumbs at the bottom.
const std = @import("std");
const openmint = @import("openmint");
const zigtui = @import("zigtui");
const cli = @import("cli.zig");

const lint = openmint.lint;
const links = openmint.links;
const pipeline = openmint.pipeline;
const server = openmint.server;
const util = openmint.util;
const Project = openmint.project.Project;
const Source = openmint.project.Source;

const Allocator = std.mem.Allocator;
const Constraint = zigtui.Constraint;
const Environ = std.process.Environ.Map;
const Hint = zigtui.Hint;
const Key = zigtui.Key;
const Rect = zigtui.Rect;
const Style = zigtui.Style;

const header_height = 6;
const tick_ms = 100;
/// Ticks between two looks at the source files.
const watch_ticks = 10;
const flash_ticks = 50;

const mint = zigtui.Color.rgbOf(62, 224, 160);
const sky = zigtui.Color.rgbOf(135, 206, 250);
const orange = zigtui.Color.rgbOf(255, 165, 0);
const ink = zigtui.Color.rgbOf(10, 20, 16);
const plain: Style = .{};
const label_style = plain.withFg(orange).withBold();
const border_style = plain.withFg(mint);
const row_style = plain.withFg(sky);
const error_style = plain.withFg(.bright_red);
const warning_style = plain.withFg(.yellow);
const dim_style = plain.withDim();
const selected_style = plain.withFg(ink).withBg(mint).withBold();

const logo = [_][]const u8{
    "                  _       __ ",
    "  ____  ____ ___ (_)___  / /_",
    " / __ \\/ __ `__ \\/ / __ \\/ __/",
    "/ /_/ / / / / / / / / / / /_ ",
    "\\____/_/ /_/ /_/_/_/ /_/\\__/ ",
};
const logo_width = 31;

const Kind = enum {
    pages,
    problems,
    links,
    files,
    redirects,
    logs,
    source,
    describe,
    help,

    /// Views the `:` prompt and the number keys lead to, in key order.
    const top = [_]Kind{ .pages, .problems, .links, .files, .redirects, .logs };

    fn isTable(self: Kind) bool {
        return switch (self) {
            .pages, .problems, .links, .files, .redirects => true,
            .logs, .source, .describe, .help => false,
        };
    }

    fn header(self: Kind) []const []const u8 {
        return switch (self) {
            .pages => &.{ "TITLE", "PATH", "GROUP", "NAV", "WORDS", "ISSUES" },
            .problems => &.{ "SEVERITY", "FILE", "LINE", "RULE", "MESSAGE" },
            .links => &.{ "FROM", "LINE", "TARGET", "STATUS" },
            .files => &.{ "PATH", "TYPE", "SIZE" },
            .redirects => &.{ "SOURCE", "DESTINATION", "KIND", "STATUS" },
            .logs, .source, .describe, .help => &.{},
        };
    }

    fn widths(self: Kind) []const Constraint {
        return switch (self) {
            .pages => &.{ .fill, .fill, .{ .percentage = 18 }, .{ .length = 7 }, .{ .length = 6 }, .{ .length = 6 } },
            .problems => &.{ .{ .length = 8 }, .{ .percentage = 25 }, .{ .length = 5 }, .{ .length = 19 }, .fill },
            .links => &.{ .{ .percentage = 30 }, .{ .length = 5 }, .fill, .{ .percentage = 25 } },
            .files => &.{ .fill, .{ .length = 10 }, .{ .length = 10 } },
            .redirects => &.{ .fill, .fill, .{ .length = 10 }, .{ .length = 13 } },
            .source => &.{ .{ .length = 5 }, .fill },
            .describe, .help => &.{ .{ .length = 16 }, .fill },
            .logs => &.{.fill},
        };
    }
};

const Word = struct { name: []const u8, kind: Kind };

/// What `:` accepts. The first name of a view is the one it suggests.
const words = [_]Word{
    .{ .name = "pages", .kind = .pages },         .{ .name = "problems", .kind = .problems },
    .{ .name = "links", .kind = .links },         .{ .name = "files", .kind = .files },
    .{ .name = "redirects", .kind = .redirects }, .{ .name = "logs", .kind = .logs },
    .{ .name = "help", .kind = .help },           .{ .name = "pg", .kind = .pages },
    .{ .name = "issues", .kind = .problems },     .{ .name = "validate", .kind = .problems },
    .{ .name = "broken-links", .kind = .links },  .{ .name = "output", .kind = .files },
    .{ .name = "log", .kind = .logs },
};

/// Commands `:` runs instead of opening a view.
const verbs = [_][]const u8{ "build", "dev", "quit", "q" };

const candidates = blk: {
    var out: [words.len + verbs.len][]const u8 = undefined;
    for (words, 0..) |word, i| out[i] = word.name;
    for (verbs, 0..) |verb, i| out[words.len + i] = verb;
    break :blk out;
};

/// One screen of the navigation stack. Owns `file` and `filter`.
const View = struct {
    kind: Kind,
    /// The page a `source`, `describe` or scoped `links` view is about.
    file: []const u8 = "",
    selected: usize = 0,
    offset: usize = 0,
    filter: []const u8 = "",
};

const Row = struct {
    cells: []const []const u8,
    style: Style = row_style,
    /// Source file and line behind the row, for enter and edit.
    file: []const u8 = "",
    line: usize = 0,
    /// Address to open in the browser.
    href: []const u8 = "",
};

const CheckedLink = struct { link: links.Link, status: links.Status };

/// The last lines of the preview server, written from its own tasks.
const LogBook = struct {
    const capacity = 400;
    const line_max = 240;

    io: std.Io,
    lock: std.Io.Mutex = .init,
    text: [capacity][line_max]u8 = undefined,
    lens: [capacity]u8 = @splat(0),
    /// Lines ever written.
    count: usize = 0,

    fn sink(self: *LogBook) server.Log {
        return .{ .ctx = self, .write = write };
    }

    fn write(ctx: *anyopaque, line: []const u8) void {
        const self: *LogBook = @ptrCast(@alignCast(ctx));
        self.lock.lockUncancelable(self.io);
        defer self.lock.unlock(self.io);
        const slot = self.count % capacity;
        const n = @min(line.len, line_max);
        @memcpy(self.text[slot][0..n], line[0..n]);
        self.lens[slot] = @intCast(n);
        self.count += 1;
    }

    fn total(self: *LogBook) usize {
        self.lock.lockUncancelable(self.io);
        defer self.lock.unlock(self.io);
        return self.count;
    }

    /// Copies of the kept lines, oldest first.
    fn copy(self: *LogBook, arena: Allocator) ![]const []const u8 {
        self.lock.lockUncancelable(self.io);
        defer self.lock.unlock(self.io);
        const kept = @min(self.count, capacity);
        const out = try arena.alloc([]const u8, kept);
        for (out, self.count - kept..) |*line, i| {
            const slot = i % capacity;
            line.* = try arena.dupe(u8, self.text[slot][0..self.lens[slot]]);
        }
        return out;
    }
};

const Preview = struct {
    listener: server.Listener,
    task: std.Io.Future(void),

    fn serve(io: std.Io, gpa: Allocator, listener: *std.Io.net.Server, options: server.Options) void {
        server.run(io, gpa, listener, options) catch |err| options.log.print("server stopped: {s}", .{@errorName(err)});
    }
};

pub const Model = struct {
    io: std.Io,
    gpa: Allocator,
    env: *const Environ,
    root: []const u8,
    port: u16,

    project: Project,
    stamp: u64,
    findings: []lint.Finding = &.{},
    checked: []CheckedLink = &.{},

    stack: std.ArrayList(View) = .empty,
    /// Holds `rows`; reset whenever they are computed again.
    rows_arena: std.heap.ArenaAllocator,
    rows: []Row = &.{},
    /// Rows before filtering.
    unfiltered: usize = 0,
    frame_arena: std.heap.ArenaAllocator,

    prompt: enum { none, command, filter } = .none,
    input: zigtui.TextInput,
    dialog: ?zigtui.Dialog = null,
    /// Body rows of the last frame, for page up and down.
    page_size: usize = 10,

    flash_buf: [256]u8 = undefined,
    flash: []const u8 = "",
    flash_bad: bool = false,
    flash_left: usize = 0,
    ticks: usize = 0,

    book: *LogBook,
    seen_logs: usize = 0,
    preview: ?*Preview = null,
    /// Set together with `.quit` when the terminal goes to the editor.
    editing: ?struct { file: []const u8, line: usize } = null,

    pub fn init(io: std.Io, gpa: Allocator, env: *const Environ, root: []const u8, port: u16) !Model {
        const book = try gpa.create(LogBook);
        errdefer gpa.destroy(book);
        book.* = .{ .io = io };
        const stamp = pipeline.sourceStamp(io, gpa, root) catch 0;
        var project = try Project.load(io, gpa, root);
        errdefer project.deinit();
        var self: Model = .{
            .io = io,
            .gpa = gpa,
            .env = env,
            .root = root,
            .port = port,
            .project = project,
            .stamp = stamp,
            .rows_arena = .init(gpa),
            .frame_arena = .init(gpa),
            .input = .init(gpa),
            .book = book,
        };
        errdefer self.stack.deinit(gpa);
        try self.inspect();
        try self.stack.append(gpa, .{ .kind = .pages });
        try self.refreshRows();
        return self;
    }

    pub fn deinit(self: *Model) void {
        self.stopPreview();
        while (self.stack.pop()) |old| self.freeView(old);
        self.stack.deinit(self.gpa);
        self.input.deinit();
        self.rows_arena.deinit();
        self.frame_arena.deinit();
        self.project.deinit();
        self.gpa.destroy(self.book);
        self.* = undefined;
    }

    fn freeView(self: *Model, old: View) void {
        self.gpa.free(old.file);
        self.gpa.free(old.filter);
    }

    fn top(self: *Model) *View {
        return &self.stack.items[self.stack.items.len - 1];
    }

    // Data

    /// Runs the checks on the loaded project.
    fn inspect(self: *Model) !void {
        const arena = self.project.arena();
        self.findings = try lint.check(&self.project, .{}, &.{});
        var checker = try links.Checker.init(&self.project);
        checker.anchors = true;
        var out: std.ArrayList(CheckedLink) = .empty;
        for (self.project.sources) |*source| for (try links.collect(arena, source)) |link|
            try out.append(arena, .{ .link = link, .status = try checker.check(link) });
        self.checked = out.items;
    }

    fn reload(self: *Model) !void {
        const stamp = pipeline.sourceStamp(self.io, self.gpa, self.root) catch self.stamp;
        self.stamp = stamp;
        const project = try Project.load(self.io, self.gpa, self.root);
        self.project.deinit();
        self.project = project;
        // Until `inspect` is done these point into the project that is gone.
        self.findings = &.{};
        self.checked = &.{};
        self.rows = &.{};
        try self.inspect();
        try self.refreshRows();
    }

    fn errorCount(self: *const Model) usize {
        var n: usize = 0;
        for (self.findings) |item| n += @intFromBool(item.severity == .@"error");
        return n;
    }

    fn brokenCount(self: *const Model) usize {
        var n: usize = 0;
        for (self.checked) |item| n += @intFromBool(item.status == .broken);
        return n;
    }

    /// Computes the rows of the current view and keeps the selection in range.
    fn refreshRows(self: *Model) !void {
        const screen = self.top();
        const at_end = self.rows.len == 0 or screen.selected + 1 >= self.rows.len;
        self.rows = &.{};
        _ = self.rows_arena.reset(.retain_capacity);
        const arena = self.rows_arena.allocator();
        var all: std.ArrayList(Row) = .empty;
        switch (screen.kind) {
            .pages => try self.pageRows(arena, &all),
            .problems => for (self.findings) |item| {
                try all.append(arena, .{
                    .cells = try cells(arena, &.{
                        if (item.severity == .@"error") "error" else "warning",
                        item.file,
                        if (item.line > 0) try number(arena, item.line) else "",
                        item.rule,
                        item.message,
                    }),
                    .style = if (item.severity == .@"error") error_style else warning_style,
                    .file = item.file,
                    .line = item.line,
                    .href = if (self.project.source(item.file)) |source| source.href else "",
                });
            },
            .links => try self.linkRows(arena, &all, screen.file),
            .files => try self.fileRows(arena, &all),
            .redirects => try self.redirectRows(arena, &all),
            .logs => {
                self.seen_logs = self.book.total();
                for (try self.book.copy(arena)) |line| {
                    const bad = std.mem.find(u8, line, "error") != null and std.mem.find(u8, line, " 0 errors") == null;
                    try all.append(arena, .{ .cells = try cells(arena, &.{line}), .style = if (bad) error_style else plain });
                }
            },
            .source => try self.sourceRows(arena, &all, screen.file),
            .describe => try self.describeRows(arena, &all, screen.file),
            .help => for (help_lines) |line| {
                try all.append(arena, .{ .cells = try cells(arena, &line), .style = if (line[1].len == 0) label_style else plain });
            },
        }
        self.unfiltered = all.items.len;
        if (screen.filter.len > 0) {
            // As in k9s, a leading `!` keeps the rows that do not match.
            const inverse = screen.filter[0] == '!';
            const needle = screen.filter[@intFromBool(inverse)..];
            var kept: usize = 0;
            for (all.items) |row| {
                var hit = needle.len == 0;
                for (row.cells) |cell| hit = hit or std.ascii.findIgnoreCase(cell, needle) != null;
                if (hit == inverse and needle.len > 0) continue;
                all.items[kept] = row;
                kept += 1;
            }
            all.shrinkRetainingCapacity(kept);
        }
        self.rows = all.items;
        screen.selected = @min(screen.selected, self.rows.len -| 1);
        if (screen.kind == .logs and at_end) screen.selected = self.rows.len -| 1;
    }

    fn pageRows(self: *Model, arena: Allocator, out: *std.ArrayList(Row)) !void {
        for (self.project.site.pages) |page| {
            try out.append(arena, try self.pageRow(arena, page.title, page.source, page.href, page.group, if (page.in_nav) "yes" else if (page.orphan) "orphan" else "hidden", page.plain));
        }
        // Every page file is built, so this finds some only when docs.json cannot be read.
        for (self.project.sources) |source| {
            if (source.page != null or source.snippet) continue;
            try out.append(arena, try self.pageRow(arena, source.title(), source.path, "", "", "orphan", source.masked));
        }
    }

    fn pageRow(self: *Model, arena: Allocator, title: []const u8, file: []const u8, href: []const u8, group: []const u8, nav: []const u8, text: []const u8) !Row {
        var errors: usize = 0;
        var warnings: usize = 0;
        if (file.len > 0) for (self.findings) |item| if (util.eql(item.file, file)) {
            if (item.severity == .@"error") errors += 1 else warnings += 1;
        };
        var count: usize = 0;
        var it = std.mem.tokenizeAny(u8, text, " \n\t\r");
        while (it.next()) |_| count += 1;
        const issues = errors + warnings;
        return .{
            .cells = try cells(arena, &.{
                title,
                if (file.len > 0) file else href,
                group,
                nav,
                try number(arena, count),
                if (issues > 0) try number(arena, issues) else "",
            }),
            .style = if (errors > 0) error_style else if (warnings > 0) warning_style else if (util.eql(nav, "yes")) row_style else dim_style,
            .file = file,
            .href = href,
        };
    }

    fn linkRows(self: *Model, arena: Allocator, out: *std.ArrayList(Row), scope: []const u8) !void {
        const checker: links.Checker = .{ .project = &self.project, .addresses = .init(arena) };
        for (self.checked) |item| {
            if (scope.len > 0 and !try checker.leadsTo(item.link, scope, "")) continue;
            const source = item.link.source;
            const line = source.at(item.link.offset).line;
            try out.append(arena, .{
                .cells = try cells(arena, &.{
                    source.path,
                    try number(arena, line),
                    item.link.target,
                    switch (item.status) {
                        .ok => "ok",
                        .external => "external",
                        .broken => |why| why,
                    },
                }),
                .style = switch (item.status) {
                    .ok => row_style,
                    .external => dim_style,
                    .broken => error_style,
                },
                .file = source.path,
                .line = line,
                .href = source.href,
            });
        }
    }

    fn fileRows(self: *Model, arena: Allocator, out: *std.ArrayList(Row)) !void {
        var it = self.project.site.files.iterator();
        while (it.next()) |file| {
            const path = file.key_ptr.*;
            const kind = std.mem.trimStart(u8, std.fs.path.extension(path), ".");
            try out.append(arena, .{
                .cells = try cells(arena, &.{ path, kind, try size(arena, file.value_ptr.len) }),
                .href = try std.fmt.allocPrint(arena, "/{s}", .{if (util.eql(std.fs.path.basename(path), "index.html")) path[0 .. path.len - "index.html".len] else path}),
            });
        }
        std.mem.sort(Row, out.items, {}, struct {
            fn before(_: void, a: Row, b: Row) bool {
                return std.mem.lessThan(u8, a.cells[0], b.cells[0]);
            }
        }.before);
    }

    fn redirectRows(self: *Model, arena: Allocator, out: *std.ArrayList(Row)) !void {
        const cfg = self.project.site.config orelse return;
        const checker = try links.Checker.init(&self.project);
        const dead = try checker.deadRedirects();
        for (cfg.redirects) |rule| {
            const bad = for (dead) |item| {
                if (util.eql(item.source, rule.source)) break true;
            } else false;
            try out.append(arena, .{
                .cells = try cells(arena, &.{ rule.source, rule.destination, if (rule.permanent) "permanent" else "temporary", if (bad) "no such page" else "ok" }),
                .style = if (bad) error_style else row_style,
                .file = "docs.json",
                .href = rule.destination,
            });
        }
    }

    fn sourceRows(self: *Model, arena: Allocator, out: *std.ArrayList(Row), file: []const u8) !void {
        const text = if (self.project.source(file)) |source|
            source.text
        else
            util.readAll(self.io, arena, try util.join(arena, &.{ self.root, file })) catch return;
        const href = if (self.project.source(file)) |source| source.href else "";
        var lines = std.mem.splitScalar(u8, std.mem.trimEnd(u8, text, "\n"), '\n');
        var n: usize = 1;
        while (lines.next()) |line| : (n += 1) {
            var style = plain;
            for (self.findings) |item| if (item.line == n and util.eql(item.file, file)) {
                style = if (item.severity == .@"error") error_style else warning_style;
            };
            try out.append(arena, .{
                .cells = try cells(arena, &.{ try std.fmt.allocPrint(arena, "{d: >4}", .{n}), line }),
                .style = style,
                .file = file,
                .line = n,
                .href = href,
            });
        }
    }

    fn describeRows(self: *Model, arena: Allocator, out: *std.ArrayList(Row), file: []const u8) !void {
        const source = self.project.source(file) orelse return;
        const Sheet = struct {
            arena: Allocator,
            out: *std.ArrayList(Row),
            source: *const Source,

            fn put(sheet: @This(), name: []const u8, value: []const u8, style: Style, line: usize) !void {
                try sheet.out.append(sheet.arena, .{
                    .cells = try cells(sheet.arena, &.{ name, value }),
                    .style = style,
                    .file = sheet.source.path,
                    .line = line,
                    .href = sheet.source.href,
                });
            }
        };
        const sheet: Sheet = .{ .arena = arena, .out = out, .source = source };
        const meta = source.meta();
        try sheet.put("Title", source.title(), plain, 0);
        try sheet.put("Description", meta.description orelse "none", if (meta.description == null) dim_style else plain, 0);
        try sheet.put("File", source.path, plain, 0);
        const page = source.page orelse {
            try sheet.put("Address", "not built: no navigation entry or link leads here", warning_style, 0);
            return;
        };
        try sheet.put("Address", page.href, plain, 0);
        if (page.place.tab.len > 0) try sheet.put("Tab", page.place.tab, plain, 0);
        try sheet.put("Group", if (page.group.len > 0) page.group else "none", plain, 0);
        if (page.updated) |updated| try sheet.put("Updated", updated, plain, 0);

        const checker: links.Checker = .{ .project = &self.project, .addresses = .init(arena) };
        var from: usize = 0;
        var to: usize = 0;
        for (self.checked) |item| {
            from += @intFromBool(item.link.source == source);
            to += @intFromBool(try checker.leadsTo(item.link, source.path, ""));
        }
        try sheet.put("Links", try std.fmt.allocPrint(arena, "{d} out, {d} in", .{ from, to }), plain, 0);
        try sheet.put("", "", plain, 0);
        try sheet.put("Headings", "", label_style, 0);
        for (page.headings) |heading| {
            const indent = (heading.level -| 2) * 2;
            const text = try arena.alloc(u8, indent + heading.text.len);
            @memset(text[0..indent], ' ');
            @memcpy(text[indent..], heading.text);
            try sheet.put(try std.fmt.allocPrint(arena, "  h{d}", .{heading.level}), text, plain, 0);
        }
        try sheet.put("", "", plain, 0);
        try sheet.put("Problems", "", label_style, 0);
        for (self.findings) |item| if (util.eql(item.file, source.path)) {
            const where = if (item.line > 0) try std.fmt.allocPrint(arena, "  line {d}", .{item.line}) else "";
            try sheet.put(where, item.message, if (item.severity == .@"error") error_style else warning_style, item.line);
        };
    }

    // Input

    pub fn update(self: *Model, event: zigtui.Event) zigtui.Cmd {
        return self.handle(event) catch |err| {
            self.say(true, "{s}", .{@errorName(err)});
            return .none;
        };
    }

    fn handle(self: *Model, event: zigtui.Event) !zigtui.Cmd {
        switch (event) {
            .resize => {},
            .tick => {
                self.ticks +%= 1;
                self.flash_left -|= 1;
                if (self.flash_left == 0) self.flash = "";
                if (self.top().kind == .logs and self.book.total() != self.seen_logs) try self.refreshRows();
                if (self.ticks % watch_ticks == 0) {
                    const stamp = pipeline.sourceStamp(self.io, self.gpa, self.root) catch self.stamp;
                    if (stamp != self.stamp) {
                        try self.reload();
                        self.say(false, "Rebuilt {d} pages", .{self.project.site.page_count});
                    }
                }
            },
            .key => |key| {
                if (key.matches('c', .{ .ctrl = true })) return .quit;
                if (self.dialog != null) return self.dialogKey(key);
                if (self.prompt != .none) return self.promptKey(key);
                return self.key_(key);
            },
        }
        return .none;
    }

    fn promptKey(self: *Model, key: Key) !zigtui.Cmd {
        const is_command = self.prompt == .command;
        switch (key.code) {
            .escape => {
                if (!is_command) try self.setFilter("");
                self.closePrompt();
            },
            .enter => {
                const typed = util.trim(self.input.text());
                if (!is_command) {
                    self.closePrompt();
                    return .none;
                }
                const word = for (candidates) |item| {
                    if (util.eql(item, typed)) break typed;
                } else zigtui.Prompt.complete(typed, &candidates) orelse typed;
                var buf: [64]u8 = undefined;
                const name = std.fmt.bufPrint(&buf, "{s}", .{word}) catch "";
                self.closePrompt();
                return self.command(name);
            },
            .tab, .right => {
                if (is_command) if (zigtui.Prompt.complete(self.input.text(), &candidates)) |whole| {
                    try self.input.setText(whole);
                    return .none;
                };
                _ = try self.input.handleKey(key);
            },
            .backspace => {
                if (self.input.text().len == 0) {
                    self.closePrompt();
                    return .none;
                }
                _ = try self.input.handleKey(key);
                if (!is_command) try self.setFilter(self.input.text());
            },
            else => {
                _ = try self.input.handleKey(key);
                if (!is_command) try self.setFilter(self.input.text());
            },
        }
        return .none;
    }

    fn closePrompt(self: *Model) void {
        self.prompt = .none;
        self.input.clear();
    }

    fn command(self: *Model, name: []const u8) !zigtui.Cmd {
        if (name.len == 0) return .none;
        if (util.eql(name, "q") or util.eql(name, "quit")) return .quit;
        if (util.eql(name, "build")) {
            try self.build();
            return .none;
        }
        if (util.eql(name, "dev")) {
            try self.togglePreview();
            return .none;
        }
        for (words) |word| if (util.eql(word.name, name)) {
            try self.goTo(word.kind);
            return .none;
        };
        self.say(true, "No view called {s}", .{name});
        return .none;
    }

    fn dialogKey(self: *Model, key: Key) !zigtui.Cmd {
        const dialog = &self.dialog.?;
        switch (key.code) {
            .left, .up => dialog.selectPrevious(),
            .right, .down, .tab => dialog.selectNext(),
            .escape => self.dialog = null,
            .enter => {
                const confirmed = dialog.selected == 1;
                self.dialog = null;
                if (confirmed) try self.fixAll();
            },
            else => {},
        }
        return .none;
    }

    fn key_(self: *Model, key: Key) !zigtui.Cmd {
        const screen = self.top();
        const last = self.rows.len -| 1;
        const page = @max(self.page_size, 1);
        const row: ?Row = if (screen.selected < self.rows.len) self.rows[screen.selected] else null;
        switch (key.code) {
            .up => screen.selected -|= 1,
            .down => screen.selected = @min(screen.selected + 1, last),
            .page_up => screen.selected -|= page,
            .page_down => screen.selected = @min(screen.selected + page, last),
            .home => screen.selected = 0,
            .end => screen.selected = last,
            .enter => try self.enter(row),
            .escape => try self.back(),
            .char => |c| {
                if (key.mods.ctrl) {
                    switch (c) {
                        'b' => screen.selected -|= page,
                        'f' => screen.selected = @min(screen.selected + page, last),
                        'r' => {
                            try self.reload();
                            self.say(false, "Rebuilt {d} pages", .{self.project.site.page_count});
                        },
                        else => {},
                    }
                    return .none;
                }
                switch (c) {
                    'k' => screen.selected -|= 1,
                    'j' => screen.selected = @min(screen.selected + 1, last),
                    'g' => screen.selected = 0,
                    'G' => screen.selected = last,
                    ':' => self.prompt = .command,
                    '/' => {
                        self.prompt = .filter;
                        try self.input.setText(screen.filter);
                    },
                    '?' => if (screen.kind != .help) try self.push(.help, "", 0),
                    '1'...'0' + Kind.top.len => try self.goTo(Kind.top[c - '1']),
                    'q' => {
                        if (self.stack.items.len == 1) return .quit;
                        try self.pop();
                    },
                    'b' => try self.build(),
                    's' => try self.togglePreview(),
                    'o' => try self.open(row),
                    'y' => if (fileOf(row)) |file| try self.push(.source, file, row.?.line),
                    'd' => if (self.pageOf(row)) |file| try self.push(.describe, file, 0),
                    'l' => if (self.pageOf(row)) |file| try self.push(.links, file, 0),
                    'e' => if (fileOf(row)) |file| {
                        self.editing = .{ .file = file, .line = row.?.line };
                        return .quit;
                    },
                    'f' => self.offerFix(),
                    else => {},
                }
            },
            else => {},
        }
        return .none;
    }

    fn fileOf(row: ?Row) ?[]const u8 {
        const found = row orelse return null;
        return if (found.file.len > 0) found.file else null;
    }

    fn pageOf(self: *Model, row: ?Row) ?[]const u8 {
        const file = fileOf(row) orelse return null;
        const source = self.project.source(file) orelse return null;
        return if (source.snippet) null else file;
    }

    fn enter(self: *Model, row: ?Row) !void {
        switch (self.top().kind) {
            .pages => {
                const file = fileOf(row) orelse {
                    if (row != null) self.say(false, "Generated from the OpenAPI file, so there is no page source", .{});
                    return;
                };
                try self.push(.source, file, 0);
            },
            .problems, .links, .redirects, .describe => if (fileOf(row)) |file| try self.push(.source, file, row.?.line),
            .files, .logs, .source, .help => {},
        }
    }

    // Navigation

    /// `line` selects that line of a source view.
    fn push(self: *Model, kind: Kind, file: []const u8, line: usize) !void {
        const own_file = try self.gpa.dupe(u8, file);
        errdefer self.gpa.free(own_file);
        const selected = if (kind == .source) line -| 1 else 0;
        try self.stack.append(self.gpa, .{ .kind = kind, .file = own_file, .selected = selected });
        try self.refreshRows();
    }

    fn pop(self: *Model) !void {
        if (self.stack.items.len == 1) return;
        self.freeView(self.stack.pop().?);
        try self.refreshRows();
    }

    /// Esc clears the filter first, then leaves the view.
    fn back(self: *Model) !void {
        if (self.top().filter.len > 0) return self.setFilter("");
        try self.pop();
    }

    /// Opens a top-level view with nothing behind it.
    fn goTo(self: *Model, kind: Kind) !void {
        if (kind == .help) return self.push(.help, "", 0);
        while (self.stack.pop()) |old| self.freeView(old);
        self.stack.appendAssumeCapacity(.{ .kind = kind });
        try self.refreshRows();
    }

    fn setFilter(self: *Model, text: []const u8) !void {
        const own = try self.gpa.dupe(u8, text);
        const screen = self.top();
        self.gpa.free(screen.filter);
        screen.filter = own;
        screen.selected = 0;
        screen.offset = 0;
        try self.refreshRows();
    }

    fn say(self: *Model, bad: bool, comptime fmt: []const u8, args: anytype) void {
        self.flash = std.fmt.bufPrint(&self.flash_buf, fmt, args) catch self.flash_buf[0..];
        self.flash_bad = bad;
        self.flash_left = flash_ticks;
    }

    // Actions

    fn build(self: *Model) !void {
        try self.reload();
        const errors = self.project.site.hasErrors();
        if (errors) {
            try self.goTo(.problems);
            return self.say(true, "Not built: the site has errors", .{});
        }
        const arena = self.project.arena();
        const dest = try util.join(arena, &.{ self.root, "dist" });
        try pipeline.emit(self.project.site, self.io, dest);
        self.say(false, "Built {d} pages into {s}", .{ self.project.site.page_count, dest });
    }

    fn togglePreview(self: *Model) !void {
        if (self.preview != null) {
            self.stopPreview();
            return self.say(false, "Preview server stopped", .{});
        }
        try self.startPreview();
        self.say(false, "Preview server on http://localhost:{d}", .{self.preview.?.listener.port});
    }

    fn startPreview(self: *Model) !void {
        const preview = try self.gpa.create(Preview);
        errdefer self.gpa.destroy(preview);
        preview.listener = try server.listen(self.io, "127.0.0.1", self.port, 20);
        errdefer preview.listener.server.deinit(self.io);
        const log = self.book.sink();
        preview.task = try self.io.concurrent(Preview.serve, .{ self.io, self.gpa, &preview.listener.server, server.Options{ .root = self.root, .log = log } });
        self.preview = preview;
        log.print("listening on http://localhost:{d}", .{preview.listener.port});
    }

    fn stopPreview(self: *Model) void {
        const preview = self.preview orelse return;
        preview.task.cancel(self.io);
        preview.listener.server.deinit(self.io);
        self.gpa.destroy(preview);
        self.preview = null;
        self.book.sink().print("stopped", .{});
    }

    fn open(self: *Model, row: ?Row) !void {
        const href = if (row) |found| found.href else "";
        if (self.preview == null) try self.startPreview();
        var buf: [1024]u8 = undefined;
        const url = try std.fmt.bufPrint(&buf, "http://localhost:{d}{s}", .{ self.preview.?.listener.port, if (href.len > 0) href else "/" });
        cli.openBrowser(self.io, self.env, url) catch return self.say(true, "No browser found. Open {s}", .{url});
        self.say(false, "Opened {s}", .{url});
    }

    fn offerFix(self: *Model) void {
        var fixable: usize = 0;
        for (self.findings) |item| fixable += @intFromBool(item.edits.len > 0);
        if (fixable == 0) return self.say(false, "Nothing here can be fixed automatically", .{});
        self.dialog = .{
            .title = " Fix ",
            .message = "Rewrite the source files to fix what omint can fix?",
            .buttons = &.{ "Cancel", "Fix" },
            .borders = .rounded,
            .style = border_style,
            .message_style = plain,
            .button_style = plain,
            .selected_button_style = selected_style,
        };
    }

    fn fixAll(self: *Model) !void {
        var arena_state = std.heap.ArenaAllocator.init(self.gpa);
        defer arena_state.deinit();
        const fixed = try lint.fix(arena_state.allocator(), &self.project, .{}, &.{});
        try self.reload();
        self.say(false, "Fixed {d} problems", .{fixed.len});
    }

    // Drawing

    pub fn view(self: *Model, frame: *zigtui.Frame) void {
        self.draw(frame) catch {
            _ = frame.buffer.setString(0, 0, "out of memory", frame.area.width, error_style);
        };
    }

    fn draw(self: *Model, frame: *zigtui.Frame) !void {
        _ = self.frame_arena.reset(.retain_capacity);
        const arena = self.frame_arena.allocator();
        const area = frame.area;
        const buf = frame.buffer;
        if (area.width < 20 or area.height < 6) {
            _ = buf.setString(0, 0, "Window too small", area.width, plain);
            return;
        }

        // Short windows give the rows of the header to the table.
        const head: u16 = if (area.height >= 18) header_height else 0;
        if (head > 0) try self.drawHeader(arena, .init(0, 0, area.width, head), buf);
        var y = head;
        if (self.prompt != .none) {
            const box: Rect = .init(0, y, area.width, 3);
            const is_command = self.prompt == .command;
            const prompt: zigtui.Prompt = .{
                .input = &self.input,
                .icon = if (is_command) ":" else "/",
                .suggestion = if (is_command) zigtui.Prompt.complete(self.input.text(), &candidates) else null,
                .borders = .rounded,
                .style = plain.withFg(if (is_command) mint else sky),
                .icon_style = label_style,
            };
            self.input.scrollToCursor(prompt.inputArea(box).width);
            prompt.render(box, buf);
            frame.setCursor(prompt.cursorPosition(box));
            y += 3;
        }
        try self.drawBody(arena, .init(0, y, area.width, area.height -| y -| 2), buf);

        var crumbs: std.ArrayList([]const u8) = .empty;
        for (self.stack.items) |item| try crumbs.append(arena, if (item.file.len > 0)
            try std.fmt.allocPrint(arena, "{s}:{s}", .{ @tagName(item.kind), item.file })
        else
            @tagName(item.kind));
        (zigtui.Breadcrumbs{
            .items = crumbs.items,
            .style = plain.withFg(ink).withBg(sky),
            .active_style = plain.withFg(ink).withBg(orange).withBold(),
        }).render(.init(0, area.height - 2, area.width, 1), buf);
        _ = buf.setString(1, area.height - 1, self.flash, area.width - 1, if (self.flash_bad) error_style else plain.withFg(mint));

        if (self.dialog) |dialog| dialog.render(zigtui.centered(area, 56, 7), buf);
    }

    fn drawHeader(self: *Model, arena: Allocator, area: Rect, buf: *zigtui.Buffer) !void {
        const site = self.project.site;
        const errors = self.errorCount();
        const facts: zigtui.KeyValues = .{
            .entries = &.{
                .{ .label = "Site", .value = site.name },
                .{ .label = "Theme", .value = if (site.config) |cfg| cfg.theme else "none" },
                .{ .label = "Pages", .value = try number(arena, site.page_count) },
                .{ .label = "Problems", .value = try std.fmt.allocPrint(arena, "{d} errors, {d} warnings", .{ errors, self.findings.len - errors }) },
                .{ .label = "Links", .value = try std.fmt.allocPrint(arena, "{d} broken of {d}", .{ self.brokenCount(), self.checked.len }) },
                .{ .label = "Preview", .value = if (self.preview) |preview| try std.fmt.allocPrint(arena, "localhost:{d}", .{preview.listener.port}) else "off" },
            },
            .label_style = label_style,
            .value_style = plain,
        };
        const facts_width = @min(@max(facts.width(), 34), 44);
        facts.render(.init(1, area.y, @min(facts_width, area.width - 1), area.height), buf);

        const logo_shown = area.width >= 118;
        const menu_x = facts_width + 4;
        const menu_end = area.width -| if (logo_shown) @as(u16, logo_width + 1) else 0;
        if (menu_x < menu_end) {
            const numbers: zigtui.KeyMenu = .{ .hints = &.{
                .{ .key = "1", .description = "Pages" },     .{ .key = "2", .description = "Problems" },
                .{ .key = "3", .description = "Links" },     .{ .key = "4", .description = "Files" },
                .{ .key = "5", .description = "Redirects" }, .{ .key = "6", .description = "Logs" },
            }, .key_style = plain.withFg(.magenta).withBold(), .description_style = dim_style };
            const actions: zigtui.KeyMenu = .{
                .hints = hintsFor(self.top().kind),
                .key_style = plain.withFg(sky).withBold(),
                .description_style = dim_style,
            };
            const numbers_width = numbers.width(area.height);
            numbers.render(.init(menu_x, area.y, menu_end - menu_x, area.height), buf);
            const actions_x = menu_x + numbers_width + 3;
            if (actions_x < menu_end) actions.render(.init(actions_x, area.y, menu_end - actions_x, area.height), buf);
        }
        if (logo_shown) for (logo, 0..) |line, i| {
            _ = buf.setString(area.width - logo_width, area.y + @as(u16, @intCast(i)), line, logo_width, plain.withFg(mint).withBold());
        };
    }

    fn drawBody(self: *Model, arena: Allocator, area: Rect, buf: *zigtui.Buffer) !void {
        const current = self.top();
        const count = if (current.filter.len > 0)
            try std.fmt.allocPrint(arena, "{d}/{d}", .{ self.rows.len, self.unfiltered })
        else
            try number(arena, self.rows.len);
        const scope = if (current.file.len > 0) current.file else "all";
        const block: zigtui.Block = .{
            .style = border_style,
            .title_alignment = .center,
            .title_spans = &.{
                .{ .text = try std.fmt.allocPrint(arena, " {s}", .{@tagName(current.kind)}), .style = plain.withFg(mint).withBold() },
                .{ .text = "(", .style = plain },
                .{ .text = scope, .style = plain.withFg(orange).withBold() },
                .{ .text = ")[", .style = plain },
                .{ .text = count, .style = plain.withBold() },
                .{ .text = "] ", .style = plain },
                .{ .text = if (current.filter.len > 0) try std.fmt.allocPrint(arena, "</{s}> ", .{current.filter}) else "", .style = plain.withFg(sky) },
            },
        };
        block.render(area, buf);
        var inner = block.innerArea(area);
        if (inner.width < 3) return;
        inner.x += 1;
        inner.width -= 2;

        // Narrow windows keep the columns that tell rows apart.
        const columns: usize = if (current.kind == .pages and inner.width < 70) 2 else zigtui.Table.max_columns;
        const full_header = current.kind.header();
        const header = full_header[0..@min(columns, full_header.len)];
        self.page_size = inner.height -| @intFromBool(header.len > 0);
        if (self.rows.len == 0) {
            const message = emptyMessage(current.*);
            _ = buf.setString(inner.x, inner.y + inner.height / 2, message, inner.width, dim_style);
            return;
        }
        const bodies = try arena.alloc([]const []const u8, self.rows.len);
        const styles = try arena.alloc(Style, self.rows.len);
        for (self.rows, bodies, styles) |row, *body, *style| {
            body.* = row.cells[0..@min(columns, row.cells.len)];
            style.* = row.style;
        }
        var table: zigtui.Table = .{
            .header = header,
            .rows = bodies,
            .widths = current.kind.widths(),
            .selected = current.selected,
            .offset = @min(current.offset, self.rows.len - 1),
            .row_styles = styles,
            .header_style = plain.withBold(),
            .selected_style = selected_style,
        };
        table.scrollToSelected(inner.height);
        // Growing the window must not leave blank rows under the last one.
        table.offset = @min(table.offset, self.rows.len -| self.page_size);
        current.offset = table.offset;
        table.render(inner, buf);
    }
};

fn emptyMessage(view: View) []const u8 {
    if (view.filter.len > 0) return "Nothing matches the filter. Esc clears it";
    return switch (view.kind) {
        .problems => "No problems found",
        .links => if (view.file.len > 0) "No page links here" else "No links",
        .redirects => "docs.json has no redirects",
        .logs => "The preview server is off. Press s to start it",
        else => "Nothing to show",
    };
}

fn hintsFor(kind: Kind) []const Hint {
    const shared = [_]Hint{
        .{ .key = ":", .description = "Command" },
        .{ .key = "/", .description = "Filter" },
        .{ .key = "?", .description = "Help" },
        .{ .key = "s", .description = "Preview" },
        .{ .key = "b", .description = "Build" },
        .{ .key = "esc", .description = "Back" },
    };
    const page = [_]Hint{
        .{ .key = "enter", .description = "Source" },
        .{ .key = "d", .description = "Describe" },
        .{ .key = "e", .description = "Edit" },
        .{ .key = "o", .description = "Open" },
        .{ .key = "l", .description = "Links to" },
    };
    return switch (kind) {
        .pages, .links => &(page ++ [_]Hint{.{ .key = "^r", .description = "Rebuild" }} ++ shared),
        .problems => &(page ++ [_]Hint{.{ .key = "f", .description = "Fix" }} ++ shared),
        .source, .describe => &([_]Hint{
            .{ .key = "e", .description = "Edit" },
            .{ .key = "o", .description = "Open" },
            .{ .key = "d", .description = "Describe" },
            .{ .key = "y", .description = "Source" },
            .{ .key = "l", .description = "Links to" },
            .{ .key = "^r", .description = "Rebuild" },
        } ++ shared),
        .files, .redirects => &([_]Hint{.{ .key = "o", .description = "Open" }} ++ shared),
        .logs, .help => &shared,
    };
}

const help_lines = [_][2][]const u8{
    .{ "Move", "" },
    .{ "j k, arrows", "Next and previous row" },
    .{ "g G", "First and last row" },
    .{ "pgup pgdn", "One screen up or down. Also ctrl-b and ctrl-f" },
    .{ "enter", "Show the source behind the row" },
    .{ "esc", "Clear the filter, then go back" },
    .{ "q", "Go back, and quit from the first view" },
    .{ "ctrl-c", "Quit" },
    .{ "", "" },
    .{ "Views", "" },
    .{ "1 to 6", "Pages, problems, links, files, redirects, logs" },
    .{ ":", "Name a view: pages, problems, links, files, redirects, logs, help" },
    .{ ":build :dev :q", "Build the site, start or stop the preview server, quit" },
    .{ "/", "Filter the rows. /!text hides the rows that match" },
    .{ "", "" },
    .{ "Page", "" },
    .{ "y", "Source" },
    .{ "d", "Describe: address, headings, links and problems" },
    .{ "l", "Links that lead to the page" },
    .{ "e", "Edit in $VISUAL or $EDITOR" },
    .{ "o", "Open in the browser. Starts the preview server when it is off" },
    .{ "", "" },
    .{ "Site", "" },
    .{ "s", "Start or stop the preview server" },
    .{ "b", "Write the static site into dist" },
    .{ "f", "Fix the problems omint can fix, after asking" },
    .{ "ctrl-r", "Rebuild now. Saving a file also rebuilds" },
};

/// Copies `values`, with control characters as spaces, which the terminal
/// would act on.
fn cells(arena: Allocator, values: []const []const u8) ![]const []const u8 {
    const out = try arena.alloc([]const u8, values.len);
    for (out, values) |*cell, value| {
        var text: std.ArrayList(u8) = try .initCapacity(arena, value.len);
        for (value) |c| {
            if (c == '\t') try text.appendSlice(arena, "    ") else if (c != '\r') try text.append(arena, if (c < 0x20 or c == 0x7f) ' ' else c);
        }
        cell.* = text.items;
    }
    return out;
}

fn number(arena: Allocator, n: usize) ![]const u8 {
    return std.fmt.allocPrint(arena, "{d}", .{n});
}

fn size(arena: Allocator, bytes: usize) ![]const u8 {
    if (bytes < 1024) return std.fmt.allocPrint(arena, "{d} B", .{bytes});
    const kib = @as(f64, @floatFromInt(bytes)) / 1024;
    if (kib < 1024) return std.fmt.allocPrint(arena, "{d:.1} KiB", .{kib});
    return std.fmt.allocPrint(arena, "{d:.1} MiB", .{kib / 1024});
}

pub fn run(io: std.Io, gpa: Allocator, env: *const Environ, root: []const u8, port: u16) !void {
    var model = try Model.init(io, gpa, env, root, port);
    defer model.deinit();
    while (true) {
        try zigtui.run(Model, &model, .{ .allocator = gpa, .io = io, .tick_ms = tick_ms });
        // The editor gets the terminal between two runs.
        const target = model.editing orelse return;
        model.editing = null;
        edit(io, gpa, env, root, target.file, target.line) catch |err|
            model.say(true, "Could not run the editor: {s}", .{@errorName(err)});
        try model.reload();
    }
}

fn edit(io: std.Io, gpa: Allocator, env: *const Environ, root: []const u8, file: []const u8, line: usize) !void {
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const editor = for ([_][]const u8{ "VISUAL", "EDITOR" }) |name| {
        if (env.get(name)) |value| if (value.len > 0) break value;
    } else "vi";
    // The variable may hold arguments, so the shell splits it.
    const script = try std.fmt.allocPrint(arena, "{s} \"$@\"", .{editor});
    var argv: std.ArrayList([]const u8) = .empty;
    try argv.appendSlice(arena, &.{ "/bin/sh", "-c", script, "sh" });
    if (line > 0 and takesLine(editor)) try argv.append(arena, try std.fmt.allocPrint(arena, "+{d}", .{line}));
    try argv.append(arena, try util.join(arena, &.{ root, file }));
    var child = try std.process.spawn(io, .{ .argv = argv.items });
    _ = try child.wait(io);
}

fn takesLine(editor: []const u8) bool {
    const program = std.fs.path.basename(std.mem.sliceTo(editor, ' '));
    for ([_][]const u8{ "vi", "vim", "nvim", "nano", "emacs", "emacsclient", "kak" }) |name|
        if (util.eql(program, name)) return true;
    return false;
}

/// Prints one view as text, for documentation and for looking at the layout
/// without a terminal.
pub fn screenshot(io: std.Io, gpa: Allocator, root: []const u8, name: []const u8, out: *std.Io.Writer) !void {
    const kind = for (words) |word| {
        if (util.eql(word.name, name)) break word.kind;
    } else return error.UnknownView;
    var env = Environ.init(gpa);
    defer env.deinit();
    var model = try Model.init(io, gpa, &env, root, cli.default_port);
    defer model.deinit();
    try model.goTo(kind);
    var harness = try zigtui.testing.Harness(Model).init(gpa, &model, 120, 32);
    defer harness.deinit();
    const text = try harness.snapshot();
    defer gpa.free(text);
    try out.print("{s}\n", .{text});
}

const Harness = zigtui.testing.Harness(Model);

const TestSite = struct {
    fixture: lint.Fixture,
    env: Environ,
    model: Model,

    fn init(self: *TestSite) !void {
        self.fixture = try lint.Fixture.init(&.{
            .{ "docs.json", "{\"theme\":\"mint\",\"name\":\"Reef\",\"colors\":{\"primary\":\"#0D9373\"},\"navigation\":{\"groups\":[{\"group\":\"Start\",\"pages\":[\"index\",\"guide\"]}]}}" },
            .{ "index.mdx", "---\ntitle: Welcome\n---\n## First steps\n\n[Guide](/guide) [Gone](/gone)\n" },
            .{ "guide.mdx", "---\ntitle: The guide\n---\nOne<br>two\n" },
            .{ "lost.mdx", "---\ntitle: Lost page\n---\nHi\n" },
        });
        errdefer self.fixture.deinit();
        self.env = .init(std.testing.allocator);
        self.model = try Model.init(std.testing.io, std.testing.allocator, &self.env, self.fixture.root, 41870);
    }

    fn deinit(self: *TestSite) void {
        self.model.deinit();
        self.env.deinit();
        self.fixture.deinit();
    }
};

fn expectShown(h: *Harness, shown: []const []const u8, hidden: []const []const u8) !void {
    const text = try h.snapshot();
    defer std.testing.allocator.free(text);
    errdefer std.debug.print("{s}\n", .{text});
    for (shown) |item| try std.testing.expect(std.mem.find(u8, text, item) != null);
    for (hidden) |item| try std.testing.expect(std.mem.find(u8, text, item) == null);
}

test "views, prompt, filter and going back" {
    var site: TestSite = undefined;
    try site.init();
    defer site.deinit();
    var h = try Harness.init(std.testing.allocator, &site.model, 130, 30);
    defer h.deinit();

    try expectShown(&h, &.{ "pages(all)[3]", "Welcome", "The guide", "orphan", "Reef", "<1> Pages", "<pages>" }, &.{});
    try h.send("/guide");
    try expectShown(&h, &.{ "pages(all)[1/3]", "The guide" }, &.{"Welcome"});
    try h.send("\r");
    _ = h.press(.escape);
    try expectShown(&h, &.{"pages(all)[3]"}, &.{});

    // `:pro` completes to problems.
    try h.send(":pro\r");
    try expectShown(&h, &.{ "problems(all)[2]", "void-tags", "broken-link" }, &.{});
    try h.send("3");
    try expectShown(&h, &.{ "links(all)[2]", "/gone", "no such page" }, &.{});
    try h.send("j\r");
    try expectShown(&h, &.{ "source(index.mdx)[6]", "## First steps", "<links>" }, &.{});
    try std.testing.expectEqual(5, site.model.top().selected);
    _ = h.press(.escape);
    try expectShown(&h, &.{"links(all)[2]"}, &.{});

    try h.send("1jd");
    try expectShown(&h, &.{ "describe(guide.mdx)", "/guide/", "0 out, 1 in", "must close itself" }, &.{});
    try h.send("l");
    try expectShown(&h, &.{ "links(guide.mdx)[1]", "index.mdx" }, &.{"/gone"});
    try h.send("?");
    try expectShown(&h, &.{"First and last row"}, &.{});
    try h.send("qqqq");
    try std.testing.expect(h.quit);
}

test "fixing asks first, and a saved file shows up" {
    var site: TestSite = undefined;
    try site.init();
    defer site.deinit();
    var h = try Harness.init(std.testing.allocator, &site.model, 100, 24);
    defer h.deinit();
    try h.send("2f\r");
    try std.testing.expectEqual(1, site.model.errorCount());
    try h.send("f\t\r");
    try std.testing.expectEqual(0, site.model.errorCount());
    try expectShown(&h, &.{"Fixed 1 problems"}, &.{});

    try site.fixture.tmp.dir.writeFile(std.testing.io, .{ .sub_path = "index.mdx", .data = "---\ntitle: Changed\n---\nHi\n" });
    for (0..watch_ticks) |_| _ = h.tick();
    try h.send("1");
    try expectShown(&h, &.{"Changed"}, &.{"Welcome"});
}

test "the preview server starts, answers and stops" {
    const io = std.testing.io;
    var site: TestSite = undefined;
    try site.init();
    defer site.deinit();
    const model = &site.model;
    try model.togglePreview();
    const port = model.preview.?.listener.port;

    // An idle connection must not hold up the next one.
    const address = try std.Io.net.IpAddress.parse("127.0.0.1", port);
    const idle = try address.connect(io, .{ .mode = .stream });
    defer idle.close(io);
    var client: std.http.Client = .{ .allocator = std.testing.allocator, .io = io };
    defer client.deinit();
    var body: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer body.deinit();
    const url = try std.fmt.allocPrint(std.testing.allocator, "http://127.0.0.1:{d}/guide", .{port});
    defer std.testing.allocator.free(url);
    const result = try client.fetch(.{ .location = .{ .url = url }, .response_writer = &body.writer });
    try std.testing.expectEqual(.ok, result.status);
    try std.testing.expect(std.mem.find(u8, body.written(), "The guide") != null);

    try model.togglePreview();
    try std.testing.expect(model.preview == null);
    try model.goTo(.logs);
    try std.testing.expect(model.rows.len >= 3);
}

test "small windows" {
    var site: TestSite = undefined;
    try site.init();
    defer site.deinit();
    var h = try Harness.init(std.testing.allocator, &site.model, 40, 10);
    defer h.deinit();
    try expectShown(&h, &.{"Welcome"}, &.{});
    _ = try h.resize(10, 3);
    try expectShown(&h, &.{"Window too"}, &.{});
}
