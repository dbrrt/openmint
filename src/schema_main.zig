//! Prints the JSON Schema of docs.json, for `zig build schema`.
const std = @import("std");
const openmint = @import("openmint");

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    var out: std.Io.Writer.Allocating = .init(arena);
    try openmint.docs_schema.writeJsonSchema(arena, &out.writer);
    try std.Io.File.stdout().writeStreamingAll(init.io, out.written());
}
