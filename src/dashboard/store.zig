const std = @import("std");

pub const format_version: i64 = 1;
pub const session_idle_secs: i64 = 14 * 24 * 60 * 60;
pub const session_touch_secs: i64 = 60 * 60;

pub const User = struct {
    id: []const u8,
    name: []const u8,
    email: []const u8,
    password_hash: []const u8,
    created_at: []const u8,
};

pub const Organization = struct {
    id: []const u8,
    name: []const u8,
    owner_user_id: []const u8,
};

pub const Instance = struct {
    id: []const u8,
    setup_complete: bool,
    secret: []const u8,
    created_at: []const u8,
    version: []const u8,
};

pub const Session = struct {
    token_hash: []const u8,
    user_id: []const u8,
    created_at: []const u8,
    last_seen_at: []const u8,
    expires_at: []const u8,
    last_seen_secs: i64,
    expires_secs: i64,
};

pub const OpenError = error{
    DataDirIsFile,
    DataDirUnwritable,
    Locked,
    Corrupt,
    NewerFormat,
} || std.mem.Allocator.Error || std.Io.Cancelable || std.Io.UnexpectedError;

pub const Store = struct {
    io: std.Io,
    gpa: std.mem.Allocator,
    arena: std.heap.ArenaAllocator,
    dir_path: []const u8,
    dir: std.Io.Dir,
    lock_file: std.Io.File,
    format: i64,
    instance: ?Instance,
    organization: ?Organization,
    users: []User,
    sessions: []Session,

    pub fn open(io: std.Io, gpa: std.mem.Allocator, dir_path: []const u8) OpenError!Store {
        try ensureDataDir(io, dir_path);
        var dir = std.Io.Dir.cwd().openDir(io, dir_path, .{}) catch return error.DataDirUnwritable;
        errdefer dir.close(io);

        const lock_file = takeLock(io, dir) catch |err| switch (err) {
            error.WouldBlock, error.PathAlreadyExists => return error.Locked,
            else => return error.DataDirUnwritable,
        };
        errdefer {
            lock_file.unlock(io);
            lock_file.close(io);
        }

        var store = Store{
            .io = io,
            .gpa = gpa,
            .arena = std.heap.ArenaAllocator.init(gpa),
            .dir_path = dir_path,
            .dir = dir,
            .lock_file = lock_file,
            .format = format_version,
            .instance = null,
            .organization = null,
            .users = &.{},
            .sessions = &.{},
        };
        errdefer store.arena.deinit();
        try store.reload();
        return store;
    }

    pub fn deinit(self: *Store) void {
        self.lock_file.unlock(self.io);
        self.lock_file.close(self.io);
        self.dir.close(self.io);
        self.arena.deinit();
    }

    pub fn setupComplete(self: *const Store) bool {
        return if (self.instance) |instance| instance.setup_complete else false;
    }

    pub fn findUserByEmail(self: *const Store, email: []const u8) ?*const User {
        for (self.users) |*user| {
            if (std.mem.eql(u8, user.email, email)) return user;
        }
        return null;
    }

    pub fn findUserById(self: *const Store, id: []const u8) ?*const User {
        for (self.users) |*user| {
            if (std.mem.eql(u8, user.id, id)) return user;
        }
        return null;
    }

    pub fn findSession(self: *const Store, token_hash: []const u8) ?*const Session {
        for (self.sessions) |*session| {
            if (std.mem.eql(u8, session.token_hash, token_hash)) return session;
        }
        return null;
    }

    pub fn createOwner(
        self: *Store,
        name: []const u8,
        email: []const u8,
        password_hash: []const u8,
        organization_name: []const u8,
        version: []const u8,
        now_secs: i64,
    ) !User {
        if (self.setupComplete()) return error.AlreadySetup;
        const arena = self.arena.allocator();
        const created = try formatTime(arena, now_secs);
        const user = User{
            .id = try randomHex(self.io, arena, 16),
            .name = try arena.dupe(u8, name),
            .email = try arena.dupe(u8, email),
            .password_hash = try arena.dupe(u8, password_hash),
            .created_at = created,
        };
        const organization = Organization{
            .id = try randomHex(self.io, arena, 16),
            .name = try arena.dupe(u8, organization_name),
            .owner_user_id = user.id,
        };
        self.instance = .{
            .id = try randomHex(self.io, arena, 16),
            .setup_complete = true,
            .secret = try randomToken(self.io, arena, 32),
            .created_at = created,
            .version = try arena.dupe(u8, version),
        };
        self.organization = organization;
        self.users = try arena.dupe(User, &.{user});
        self.format = format_version;
        try self.writeState();
        return user;
    }

    pub fn createSession(self: *Store, user_id: []const u8, token_hash: []const u8, now_secs: i64) !void {
        const arena = self.arena.allocator();
        const created = try formatTime(arena, now_secs);
        const expires_secs = now_secs + session_idle_secs;
        const session = Session{
            .token_hash = try arena.dupe(u8, token_hash),
            .user_id = try arena.dupe(u8, user_id),
            .created_at = created,
            .last_seen_at = created,
            .expires_at = try formatTime(arena, expires_secs),
            .last_seen_secs = now_secs,
            .expires_secs = expires_secs,
        };
        var next = try self.gpa.alloc(Session, self.sessions.len + 1);
        defer self.gpa.free(next);
        @memcpy(next[0..self.sessions.len], self.sessions);
        next[self.sessions.len] = session;
        self.sessions = try arena.dupe(Session, next);
        try self.writeSessions();
    }

    pub fn touchSession(self: *Store, token_hash: []const u8, now_secs: i64) !void {
        for (self.sessions) |*session| {
            if (!std.mem.eql(u8, session.token_hash, token_hash)) continue;
            if (now_secs - session.last_seen_secs < session_touch_secs) return;
            const arena = self.arena.allocator();
            session.last_seen_secs = now_secs;
            session.expires_secs = now_secs + session_idle_secs;
            session.last_seen_at = try formatTime(arena, now_secs);
            session.expires_at = try formatTime(arena, session.expires_secs);
            try self.writeSessions();
            return;
        }
    }

    pub fn revokeSession(self: *Store, token_hash: []const u8) !void {
        var kept: std.ArrayList(Session) = .empty;
        defer kept.deinit(self.gpa);
        for (self.sessions) |session| {
            if (!std.mem.eql(u8, session.token_hash, token_hash)) try kept.append(self.gpa, session);
        }
        self.sessions = try self.arena.allocator().dupe(Session, kept.items);
        try self.writeSessions();
    }

    pub fn revokeOtherSessions(self: *Store, user_id: []const u8, keep_hash: []const u8) !void {
        var kept: std.ArrayList(Session) = .empty;
        defer kept.deinit(self.gpa);
        for (self.sessions) |session| {
            if (std.mem.eql(u8, session.user_id, user_id) and !std.mem.eql(u8, session.token_hash, keep_hash)) continue;
            try kept.append(self.gpa, session);
        }
        self.sessions = try self.arena.allocator().dupe(Session, kept.items);
        try self.writeSessions();
    }

    pub fn updateUser(self: *Store, user_id: []const u8, name: ?[]const u8, password_hash: ?[]const u8) !void {
        const arena = self.arena.allocator();
        for (self.users) |*user| {
            if (!std.mem.eql(u8, user.id, user_id)) continue;
            if (name) |value| user.name = try arena.dupe(u8, value);
            if (password_hash) |value| user.password_hash = try arena.dupe(u8, value);
            try self.writeState();
            return;
        }
        return error.UnknownUser;
    }

    pub fn dropExpired(self: *Store, now_secs: i64) !void {
        var kept: std.ArrayList(Session) = .empty;
        defer kept.deinit(self.gpa);
        var changed = false;
        for (self.sessions) |session| {
            if (session.expires_secs <= now_secs) {
                changed = true;
                continue;
            }
            try kept.append(self.gpa, session);
        }
        if (!changed) return;
        self.sessions = try self.arena.allocator().dupe(Session, kept.items);
        try self.writeSessions();
    }

    fn reload(self: *Store) OpenError!void {
        _ = self.arena.reset(.retain_capacity);
        self.instance = null;
        self.organization = null;
        self.users = &.{};
        self.sessions = &.{};
        self.format = format_version;

        if (try self.readOptional("state.json")) |text| {
            defer self.gpa.free(text);
            try self.parseState(text);
        }
        if (try self.readOptional("sessions.json")) |text| {
            defer self.gpa.free(text);
            try self.parseSessions(text);
        }
    }

    fn parseState(self: *Store, text: []const u8) OpenError!void {
        const arena = self.arena.allocator();
        const root = std.json.parseFromSliceLeaky(std.json.Value, arena, text, .{}) catch return error.Corrupt;
        if (root != .object) return error.Corrupt;
        const format = jsonInt(root, "format") orelse return error.Corrupt;
        if (format > format_version) return error.NewerFormat;
        if (format < 1) return error.Corrupt;
        self.format = format;

        const instance_v = jsonGet(root, "instance") orelse return error.Corrupt;
        const organization_v = jsonGet(root, "organization") orelse return error.Corrupt;
        const users_v = jsonGet(root, "users") orelse return error.Corrupt;
        if (instance_v != .object or organization_v != .object or users_v != .array) return error.Corrupt;

        self.instance = .{
            .id = jsonString(instance_v, "id") orelse return error.Corrupt,
            .setup_complete = jsonBool(instance_v, "setup_complete") orelse return error.Corrupt,
            .secret = jsonString(instance_v, "secret") orelse return error.Corrupt,
            .created_at = jsonString(instance_v, "created_at") orelse return error.Corrupt,
            .version = jsonString(instance_v, "version") orelse return error.Corrupt,
        };
        self.organization = .{
            .id = jsonString(organization_v, "id") orelse return error.Corrupt,
            .name = jsonString(organization_v, "name") orelse return error.Corrupt,
            .owner_user_id = jsonString(organization_v, "owner_user_id") orelse return error.Corrupt,
        };

        var users = try arena.alloc(User, users_v.array.items.len);
        for (users_v.array.items, 0..) |item, i| {
            if (item != .object) return error.Corrupt;
            users[i] = .{
                .id = jsonString(item, "id") orelse return error.Corrupt,
                .name = jsonString(item, "name") orelse return error.Corrupt,
                .email = jsonString(item, "email") orelse return error.Corrupt,
                .password_hash = jsonString(item, "password_hash") orelse return error.Corrupt,
                .created_at = jsonString(item, "created_at") orelse return error.Corrupt,
            };
        }
        self.users = users;
    }

    fn parseSessions(self: *Store, text: []const u8) OpenError!void {
        const arena = self.arena.allocator();
        const root = std.json.parseFromSliceLeaky(std.json.Value, arena, text, .{}) catch return error.Corrupt;
        const sessions_v = jsonGet(root, "sessions") orelse return error.Corrupt;
        if (sessions_v != .array) return error.Corrupt;
        var sessions = try arena.alloc(Session, sessions_v.array.items.len);
        var count: usize = 0;
        for (sessions_v.array.items) |item| {
            if (item != .object) return error.Corrupt;
            const last_seen = jsonString(item, "last_seen_at") orelse return error.Corrupt;
            const expires = jsonString(item, "expires_at") orelse return error.Corrupt;
            sessions[count] = .{
                .token_hash = jsonString(item, "token_hash") orelse return error.Corrupt,
                .user_id = jsonString(item, "user_id") orelse return error.Corrupt,
                .created_at = jsonString(item, "created_at") orelse return error.Corrupt,
                .last_seen_at = last_seen,
                .expires_at = expires,
                .last_seen_secs = parseTime(last_seen) orelse return error.Corrupt,
                .expires_secs = parseTime(expires) orelse return error.Corrupt,
            };
            count += 1;
        }
        self.sessions = sessions[0..count];
    }

    fn writeState(self: *Store) !void {
        const instance = self.instance orelse return error.Corrupt;
        const organization = self.organization orelse return error.Corrupt;
        var aw: std.Io.Writer.Allocating = .init(self.gpa);
        defer aw.deinit();
        const w = &aw.writer;
        try w.writeAll("{\n  \"format\": ");
        try w.print("{d}", .{self.format});
        try w.writeAll(",\n  \"instance\": {\n    \"id\": ");
        try writeJsonString(w, instance.id);
        try w.writeAll(",\n    \"setup_complete\": ");
        try w.writeAll(if (instance.setup_complete) "true" else "false");
        try w.writeAll(",\n    \"secret\": ");
        try writeJsonString(w, instance.secret);
        try w.writeAll(",\n    \"created_at\": ");
        try writeJsonString(w, instance.created_at);
        try w.writeAll(",\n    \"version\": ");
        try writeJsonString(w, instance.version);
        try w.writeAll("\n  },\n  \"organization\": {\n    \"id\": ");
        try writeJsonString(w, organization.id);
        try w.writeAll(",\n    \"name\": ");
        try writeJsonString(w, organization.name);
        try w.writeAll(",\n    \"owner_user_id\": ");
        try writeJsonString(w, organization.owner_user_id);
        try w.writeAll("\n  },\n  \"users\": [\n");
        for (self.users, 0..) |user, i| {
            if (i != 0) try w.writeAll(",\n");
            try w.writeAll("    {\n      \"id\": ");
            try writeJsonString(w, user.id);
            try w.writeAll(",\n      \"name\": ");
            try writeJsonString(w, user.name);
            try w.writeAll(",\n      \"email\": ");
            try writeJsonString(w, user.email);
            try w.writeAll(",\n      \"password_hash\": ");
            try writeJsonString(w, user.password_hash);
            try w.writeAll(",\n      \"created_at\": ");
            try writeJsonString(w, user.created_at);
            try w.writeAll("\n    }");
        }
        try w.writeAll("\n  ]\n}\n");
        try atomicWrite(self.io, self.dir, "state.json", aw.written());
    }

    fn writeSessions(self: *Store) !void {
        var aw: std.Io.Writer.Allocating = .init(self.gpa);
        defer aw.deinit();
        const w = &aw.writer;
        try w.writeAll("{\n  \"sessions\": [\n");
        for (self.sessions, 0..) |session, i| {
            if (i != 0) try w.writeAll(",\n");
            try w.writeAll("    {\n      \"token_hash\": ");
            try writeJsonString(w, session.token_hash);
            try w.writeAll(",\n      \"user_id\": ");
            try writeJsonString(w, session.user_id);
            try w.writeAll(",\n      \"created_at\": ");
            try writeJsonString(w, session.created_at);
            try w.writeAll(",\n      \"last_seen_at\": ");
            try writeJsonString(w, session.last_seen_at);
            try w.writeAll(",\n      \"expires_at\": ");
            try writeJsonString(w, session.expires_at);
            try w.writeAll("\n    }");
        }
        try w.writeAll("\n  ]\n}\n");
        try atomicWrite(self.io, self.dir, "sessions.json", aw.written());
    }

    fn readOptional(self: *Store, name: []const u8) OpenError!?[]u8 {
        return self.dir.readFileAlloc(self.io, name, self.gpa, .limited(4 * 1024 * 1024)) catch |err| switch (err) {
            error.FileNotFound => null,
            error.OutOfMemory => error.OutOfMemory,
            else => error.Corrupt,
        };
    }
};

pub fn ensureDataDir(io: std.Io, dir_path: []const u8) OpenError!void {
    const stat = std.Io.Dir.cwd().statFile(io, dir_path, .{}) catch |err| switch (err) {
        error.FileNotFound => {
            std.Io.Dir.cwd().createDirPath(io, dir_path) catch return error.DataDirUnwritable;
            return;
        },
        else => return error.DataDirUnwritable,
    };
    if (stat.kind != .directory) return error.DataDirIsFile;
}

fn takeLock(io: std.Io, dir: std.Io.Dir) !std.Io.File {
    const file = dir.createFile(io, "LOCK", .{ .read = true, .truncate = false, .lock = .exclusive, .lock_nonblocking = true }) catch |err| switch (err) {
        error.WouldBlock => return error.WouldBlock,
        else => return err,
    };
    return file;
}

/// Only the user that runs the server may read the data files.
pub const private: std.Io.File.Permissions = if (@hasDecl(std.Io.File.Permissions, "fromMode")) .fromMode(0o600) else .default_file;

pub fn atomicWrite(io: std.Io, dir: std.Io.Dir, name: []const u8, data: []const u8) !void {
    var atomic = try dir.createFileAtomic(io, name, .{ .replace = true, .permissions = private });
    defer atomic.deinit(io);
    try atomic.file.writeStreamingAll(io, data);
    try atomic.file.sync(io);
    try atomic.replace(io);
}

pub fn nowSecs(io: std.Io) i64 {
    const ts = std.Io.Timestamp.now(io, .real);
    return @intCast(@divTrunc(ts.nanoseconds, std.time.ns_per_s));
}

pub fn formatTime(arena: std.mem.Allocator, secs: i64) ![]const u8 {
    const epoch = std.time.epoch.EpochSeconds{ .secs = @intCast(@max(secs, 0)) };
    const year_day = epoch.getEpochDay().calculateYearDay();
    const month_day = year_day.calculateMonthDay();
    const day_secs = epoch.getDaySeconds();
    return std.fmt.allocPrint(arena, "{d:0>4}-{d:0>2}-{d:0>2}T{d:0>2}:{d:0>2}:{d:0>2}Z", .{
        year_day.year,
        month_day.month.numeric(),
        month_day.day_index + 1,
        day_secs.getHoursIntoDay(),
        day_secs.getMinutesIntoHour(),
        day_secs.getSecondsIntoMinute(),
    });
}

pub fn parseTime(text: []const u8) ?i64 {
    if (text.len != 20 or text[4] != '-' or text[7] != '-' or text[10] != 'T' or text[13] != ':' or text[16] != ':' or text[19] != 'Z') return null;
    const year = std.fmt.parseInt(u16, text[0..4], 10) catch return null;
    const month = std.fmt.parseInt(u8, text[5..7], 10) catch return null;
    const day = std.fmt.parseInt(u8, text[8..10], 10) catch return null;
    const hour = std.fmt.parseInt(u8, text[11..13], 10) catch return null;
    const minute = std.fmt.parseInt(u8, text[14..16], 10) catch return null;
    const second = std.fmt.parseInt(u8, text[17..19], 10) catch return null;
    if (month < 1 or month > 12 or day < 1 or day > 31 or hour > 23 or minute > 59 or second > 59) return null;
    if (year < 1970) return null;
    const doy = dayOfYear(year, month, day) orelse return null;
    var days: i64 = doy;
    var y: u16 = 1970;
    while (y < year) : (y += 1) days += std.time.epoch.getDaysInYear(y);
    return days * std.time.epoch.secs_per_day + @as(i64, hour) * 3600 + @as(i64, minute) * 60 + second;
}

fn dayOfYear(year: u16, month: u8, day: u8) ?u9 {
    const lengths = [_]u8{ 31, if (isLeap(year)) 29 else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 };
    if (day > lengths[month - 1]) return null;
    var total: u9 = day;
    var i: u8 = 1;
    while (i < month) : (i += 1) total += lengths[i - 1];
    return total - 1;
}

fn isLeap(year: u16) bool {
    return (year % 4 == 0 and year % 100 != 0) or year % 400 == 0;
}

pub fn randomHex(io: std.Io, arena: std.mem.Allocator, len: usize) ![]const u8 {
    const bytes = try arena.alloc(u8, len);
    fillRandom(io, bytes);
    const out = try arena.alloc(u8, len * 2);
    const hex = "0123456789abcdef";
    for (bytes, 0..) |b, i| {
        out[i * 2] = hex[b >> 4];
        out[i * 2 + 1] = hex[b & 0x0f];
    }
    return out;
}

pub fn randomToken(io: std.Io, arena: std.mem.Allocator, len: usize) ![]const u8 {
    const bytes = try arena.alloc(u8, len);
    fillRandom(io, bytes);
    const encoder = std.base64.url_safe_no_pad.Encoder;
    const out = try arena.alloc(u8, encoder.calcSize(len));
    return encoder.encode(out, bytes);
}

pub fn fillRandom(io: std.Io, buffer: []u8) void {
    io.randomSecure(buffer) catch io.random(buffer);
}

fn writeJsonString(w: *std.Io.Writer, s: []const u8) !void {
    try w.writeByte('"');
    for (s) |c| switch (c) {
        '"' => try w.writeAll("\\\""),
        '\\' => try w.writeAll("\\\\"),
        '\n' => try w.writeAll("\\n"),
        '\r' => try w.writeAll("\\r"),
        '\t' => try w.writeAll("\\t"),
        else => if (c < 0x20) try w.print("\\u{x:0>4}", .{c}) else try w.writeByte(c),
    };
    try w.writeByte('"');
}

fn jsonGet(v: std.json.Value, key: []const u8) ?std.json.Value {
    return switch (v) {
        .object => |o| o.get(key),
        else => null,
    };
}

fn jsonString(v: std.json.Value, key: []const u8) ?[]const u8 {
    const value = jsonGet(v, key) orelse return null;
    return switch (value) {
        .string => |s| s,
        else => null,
    };
}

fn jsonBool(v: std.json.Value, key: []const u8) ?bool {
    const value = jsonGet(v, key) orelse return null;
    return switch (value) {
        .bool => |b| b,
        else => null,
    };
}

fn jsonInt(v: std.json.Value, key: []const u8) ?i64 {
    const value = jsonGet(v, key) orelse return null;
    return switch (value) {
        .integer => |n| n,
        else => null,
    };
}

fn tmpPath(gpa: std.mem.Allocator, io: std.Io, tmp: *std.testing.TmpDir) ![]u8 {
    const cwd = try std.process.currentPathAlloc(io, gpa);
    defer gpa.free(cwd);
    return std.fs.path.join(gpa, &.{ cwd, ".zig-cache", "tmp", &tmp.sub_path });
}

test "data directory is created and state survives reload" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmpPath(gpa, io, &tmp);
    defer gpa.free(root);
    const data = try std.fs.path.join(gpa, &.{ root, "data" });
    defer gpa.free(data);

    var store = try Store.open(io, gpa, data);
    try std.testing.expect(!store.setupComplete());
    const user = try store.createOwner("Ada Lovelace", "ada@example.com", "hash", "Analytical Engines", "0.1.0", 1_700_000_000);
    try store.createSession(user.id, "abc", 1_700_000_000);
    store.deinit();

    var again = try Store.open(io, gpa, data);
    defer again.deinit();
    try std.testing.expect(again.setupComplete());
    try std.testing.expectEqualStrings("Analytical Engines", again.organization.?.name);
    try std.testing.expect(again.findUserByEmail("ada@example.com") != null);
    try std.testing.expect(again.findSession("abc") != null);
}

test "data directory that is a file is refused" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(io, .{ .sub_path = "not-a-dir", .data = "x" });
    const root = try tmpPath(gpa, io, &tmp);
    defer gpa.free(root);
    const path = try std.fs.path.join(gpa, &.{ root, "not-a-dir" });
    defer gpa.free(path);
    try std.testing.expectError(error.DataDirIsFile, Store.open(io, gpa, path));
}

test "newer format is refused without rewriting" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(io, .{
        .sub_path = "state.json",
        .data = "{\"format\":99,\"instance\":{},\"organization\":{},\"users\":[]}",
    });
    const root = try tmpPath(gpa, io, &tmp);
    defer gpa.free(root);
    try std.testing.expectError(error.NewerFormat, Store.open(io, gpa, root));
    const text = try tmp.dir.readFileAlloc(io, "state.json", gpa, .limited(1024));
    defer gpa.free(text);
    try std.testing.expect(std.mem.find(u8, text, "\"format\":99") != null);
}

test "second lock on the same directory fails" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmpPath(gpa, io, &tmp);
    defer gpa.free(root);
    var first = try Store.open(io, gpa, root);
    defer first.deinit();
    try std.testing.expectError(error.Locked, Store.open(io, gpa, root));
}

test "expired sessions are dropped" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmpPath(gpa, io, &tmp);
    defer gpa.free(root);
    var store = try Store.open(io, gpa, root);
    defer store.deinit();
    const user = try store.createOwner("Ada", "ada@example.com", "hash", "Org", "0.1.0", 1_700_000_000);
    try store.createSession(user.id, "live", 1_700_000_000);
    try store.dropExpired(1_700_000_000 + session_idle_secs + 1);
    try std.testing.expect(store.findSession("live") == null);
}

test "rfc3339 round trip" {
    const gpa = std.testing.allocator;
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const text = try formatTime(arena.allocator(), 1_700_000_000);
    try std.testing.expectEqual(@as(?i64, 1_700_000_000), parseTime(text));
}
