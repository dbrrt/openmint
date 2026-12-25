//! `export`: writes a zip archive. Entry times are fixed, so the same input
//! gives the same bytes.
const std = @import("std");
const zip = std.zip;
const flate = std.compress.flate;

pub const Entry = struct {
    name: []const u8,
    data: []const u8,
};

/// 1980-01-01, the first date the format can hold.
const date = 0x21;
const version = 20;

/// Entries are written in the order given. Caller owns the bytes.
pub fn write(gpa: std.mem.Allocator, entries: []const Entry) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(gpa);
    var directory: std.ArrayList(u8) = .empty;
    defer directory.deinit(gpa);

    for (entries) |entry| {
        const packed_data = try deflate(gpa, entry.data);
        defer gpa.free(packed_data);
        const smaller = packed_data.len < entry.data.len;
        const body = if (smaller) packed_data else entry.data;
        const method: zip.CompressionMethod = if (smaller) .deflate else .store;
        const crc = std.hash.Crc32.hash(entry.data);
        const offset = std.math.cast(u32, out.items.len) orelse return error.ArchiveTooLarge;
        const packed_len = std.math.cast(u32, body.len) orelse return error.ArchiveTooLarge;
        const len = std.math.cast(u32, entry.data.len) orelse return error.ArchiveTooLarge;
        const name_len = std.math.cast(u16, entry.name.len) orelse return error.NameTooLong;

        try append(&out, gpa, zip.LocalFileHeader{
            .signature = zip.local_file_header_sig,
            .version_needed_to_extract = version,
            .flags = @bitCast(@as(u16, 0)),
            .compression_method = method,
            .last_modification_time = 0,
            .last_modification_date = date,
            .crc32 = crc,
            .compressed_size = packed_len,
            .uncompressed_size = len,
            .filename_len = name_len,
            .extra_len = 0,
        });
        try out.appendSlice(gpa, entry.name);
        try out.appendSlice(gpa, body);

        try append(&directory, gpa, zip.CentralDirectoryFileHeader{
            .signature = zip.central_file_header_sig,
            .version_made_by = (3 << 8) | version,
            .version_needed_to_extract = version,
            .flags = @bitCast(@as(u16, 0)),
            .compression_method = method,
            .last_modification_time = 0,
            .last_modification_date = date,
            .crc32 = crc,
            .compressed_size = packed_len,
            .uncompressed_size = len,
            .filename_len = name_len,
            .extra_len = 0,
            .comment_len = 0,
            .disk_number = 0,
            .internal_file_attributes = 0,
            .external_file_attributes = 0o100644 << 16,
            .local_file_header_offset = offset,
        });
        try directory.appendSlice(gpa, entry.name);
    }

    const count = std.math.cast(u16, entries.len) orelse return error.ArchiveTooLarge;
    const start = std.math.cast(u32, out.items.len) orelse return error.ArchiveTooLarge;
    try out.appendSlice(gpa, directory.items);
    try append(&out, gpa, zip.EndRecord{
        .signature = zip.end_record_sig,
        .disk_number = 0,
        .central_directory_disk_number = 0,
        .record_count_disk = count,
        .record_count_total = count,
        .central_directory_size = @intCast(directory.items.len),
        .central_directory_offset = start,
        .comment_len = 0,
    });
    return out.toOwnedSlice(gpa);
}

fn append(out: *std.ArrayList(u8), gpa: std.mem.Allocator, record: anytype) !void {
    var copy = record;
    if (@import("builtin").cpu.arch.endian() != .little) std.mem.byteSwapAllFields(@TypeOf(copy), &copy);
    try out.appendSlice(gpa, std.mem.asBytes(&copy));
}

fn deflate(gpa: std.mem.Allocator, data: []const u8) ![]u8 {
    var sink = try std.Io.Writer.Allocating.initCapacity(gpa, 64 + data.len / 2);
    defer sink.deinit();
    const window = try gpa.alloc(u8, flate.max_window_len);
    defer gpa.free(window);
    const state = try gpa.create(flate.Compress);
    defer gpa.destroy(state);
    state.* = try .init(&sink.writer, window, .raw, .default);
    try state.writer.writeAll(data);
    try state.finish();
    return sink.toOwnedSlice();
}

test "an archive unpacks to what went in" {
    const io = std.testing.io;
    const gpa = std.testing.allocator;
    const page = "hello hello hello hello\n" ** 200;
    const bytes = try write(gpa, &.{ .{ .name = "index.html", .data = page }, .{ .name = "a/b.txt", .data = "x" } });
    defer gpa.free(bytes);
    try std.testing.expect(bytes.len < page.len);

    var tmp = std.testing.tmpDir(.{ .iterate = true });
    defer tmp.cleanup();
    try tmp.dir.writeFile(io, .{ .sub_path = "x.zip", .data = bytes });
    var file = try tmp.dir.openFile(io, "x.zip", .{});
    defer file.close(io);
    var buf: [4096]u8 = undefined;
    var reader = file.reader(io, &buf);
    try zip.extract(tmp.dir, &reader, .{});
    const got = try tmp.dir.readFileAlloc(io, "index.html", gpa, .unlimited);
    defer gpa.free(got);
    try std.testing.expectEqualStrings(page, got);
    const small = try tmp.dir.readFileAlloc(io, "a/b.txt", gpa, .unlimited);
    defer gpa.free(small);
    try std.testing.expectEqualStrings("x", small);
}
