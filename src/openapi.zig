const std = @import("std");
const util = @import("util.zig");
const markdown = @import("markdown.zig");

pub const Operation = struct {
    method: []const u8,
    path: []const u8,
    slug: []const u8,
    summary: []const u8,
    description: []const u8,
    tag: []const u8,
    html: []const u8,
    plain: []const u8,
};

pub fn load(arena: std.mem.Allocator, io: std.Io, root: []const u8, spec_path: []const u8) !std.json.Value {
    const path = try util.join(arena, &.{ root, spec_path });
    const text = try util.readAll(io, arena, path);
    if (util.ends(spec_path, ".yaml") or util.ends(spec_path, ".yml")) return error.YamlUnsupported;
    return std.json.parseFromSliceLeaky(std.json.Value, arena, text, .{}) catch return error.InvalidJson;
}

pub fn collect(arena: std.mem.Allocator, spec: std.json.Value) ![]Operation {
    const paths = util.jsonGet(spec, "paths") orelse return &.{};
    if (paths != .object) return &.{};
    const server = serverUrl(spec);
    var out: std.ArrayList(Operation) = .empty;
    var it = paths.object.iterator();
    while (it.next()) |entry| {
        const path = entry.key_ptr.*;
        const item = entry.value_ptr.*;
        if (item != .object) continue;
        const methods = [_][]const u8{ "get", "post", "put", "patch", "delete", "head", "options" };
        for (methods) |method| {
            const op = util.jsonGet(item, method) orelse continue;
            if (op != .object) continue;
            const upper = try std.ascii.allocUpperString(arena, method);
            const summary = util.jsonString(op, "summary") orelse util.jsonString(op, "operationId") orelse try std.fmt.allocPrint(arena, "{s} {s}", .{ upper, path });
            const description = util.jsonString(op, "description") orelse "";
            const tag = firstTag(op) orelse "Endpoints";
            const slug_src = util.jsonString(op, "operationId") orelse try std.fmt.allocPrint(arena, "{s}-{s}", .{ method, path });
            const slug = try util.slugify(arena, slug_src);
            const html = try renderOperation(arena, spec, item, op, upper, path, summary, description, server);
            const plain = try std.fmt.allocPrint(arena, "{s} {s} {s} {s}", .{ upper, path, summary, description });
            try out.append(arena, .{
                .method = upper,
                .path = path,
                .slug = slug,
                .summary = summary,
                .description = description,
                .tag = tag,
                .html = html,
                .plain = plain,
            });
        }
    }
    return out.items;
}

pub fn find(ops: []const Operation, method: []const u8, path: []const u8) ?*const Operation {
    for (ops) |*op| if (util.eqlIgnore(op.method, method) and util.eql(op.path, path)) return op;
    return null;
}

fn firstTag(op: std.json.Value) ?[]const u8 {
    const tags = util.jsonArray(util.jsonGet(op, "tags") orelse return null) orelse return null;
    if (tags.len == 0 or tags[0] != .string) return null;
    return tags[0].string;
}

fn serverUrl(spec: std.json.Value) []const u8 {
    const servers = util.jsonArray(util.jsonGet(spec, "servers") orelse return "") orelse return "";
    if (servers.len == 0) return "";
    return util.jsonString(servers[0], "url") orelse "";
}

fn renderOperation(
    arena: std.mem.Allocator,
    spec: std.json.Value,
    path_item: std.json.Value,
    op: std.json.Value,
    method: []const u8,
    path: []const u8,
    summary: []const u8,
    description: []const u8,
    server: []const u8,
) ![]u8 {
    var html: std.ArrayList(u8) = .empty;
    const method_class = std.ascii.lowerString(try arena.alloc(u8, method.len), method);
    try html.print(arena, "<div class=\"api\"><div class=\"api-main\"><header class=\"api-head\"><span class=\"method method-{s}\">{s}</span><code class=\"api-path\">", .{ method_class, method });
    try util.appendEscaped(&html, arena, path);
    try html.appendSlice(arena, "</code></header><h1>");
    try util.appendEscaped(&html, arena, summary);
    try html.appendSlice(arena, "</h1>\n");
    if (description.len > 0) {
        const doc = try markdown.render(arena, description, .{});
        try html.appendSlice(arena, doc.html);
    }

    const params = try mergedParams(arena, spec, path_item, op);
    if (params.len > 0) {
        try html.appendSlice(arena, "<h2 id=\"parameters\">Parameters</h2>\n");
        for (params) |param| try writeParam(&html, arena, spec, param);
    }

    if (util.jsonGet(op, "requestBody")) |body| {
        const resolved = resolve(spec, body, 0);
        try html.appendSlice(arena, "<h2 id=\"request-body\">Request body</h2>\n");
        if (util.jsonString(resolved, "description")) |desc| {
            const doc = try markdown.render(arena, desc, .{});
            try html.appendSlice(arena, doc.html);
        }
        if (jsonContent(resolved)) |schema| try writeSchema(&html, arena, spec, schema, 0);
    }

    if (util.jsonGet(op, "responses")) |responses| if (responses == .object) {
        try html.appendSlice(arena, "<h2 id=\"responses\">Responses</h2>\n");
        var rit = responses.object.iterator();
        while (rit.next()) |entry| {
            const code = entry.key_ptr.*;
            const response = resolve(spec, entry.value_ptr.*, 0);
            try html.appendSlice(arena, "<div class=\"response-code\"><span class=\"status\">");
            try util.appendEscaped(&html, arena, code);
            try html.appendSlice(arena, "</span>");
            if (util.jsonString(response, "description")) |desc| {
                try html.appendSlice(arena, "<p>");
                try util.appendEscaped(&html, arena, desc);
                try html.appendSlice(arena, "</p>");
            }
            try html.appendSlice(arena, "</div>\n");
            if (jsonContent(response)) |schema| try writeSchema(&html, arena, spec, schema, 0);
        }
    };

    try html.appendSlice(arena, "</div><div class=\"api-side\">\n");
    const samples = try codeSamples(arena, method, path, server, params, if (util.jsonGet(op, "requestBody")) |b| jsonContent(resolve(spec, b, 0)) else null, spec);
    const sample_doc = try markdown.render(arena, samples, .{});
    try html.appendSlice(arena, sample_doc.html);
    try writePlayground(&html, arena, method, path, server, params, if (util.jsonGet(op, "requestBody")) |b| jsonContent(resolve(spec, b, 0)) else null, spec);
    try html.appendSlice(arena, "</div></div>\n");
    return html.items;
}

const Param = struct {
    name: []const u8,
    where: []const u8,
    required: bool,
    description: []const u8,
    schema: ?std.json.Value,
};

fn mergedParams(arena: std.mem.Allocator, spec: std.json.Value, path_item: std.json.Value, op: std.json.Value) ![]Param {
    var out: std.ArrayList(Param) = .empty;
    try appendParams(&out, arena, spec, util.jsonGet(path_item, "parameters"));
    try appendParams(&out, arena, spec, util.jsonGet(op, "parameters"));
    return out.items;
}

fn appendParams(out: *std.ArrayList(Param), arena: std.mem.Allocator, spec: std.json.Value, value: ?std.json.Value) !void {
    const items = util.jsonArray(value orelse return) orelse return;
    for (items) |item| {
        const param = resolve(spec, item, 0);
        const name = util.jsonString(param, "name") orelse continue;
        const where = util.jsonString(param, "in") orelse "query";
        var replaced = false;
        for (out.items) |*existing| {
            if (util.eql(existing.name, name) and util.eql(existing.where, where)) {
                existing.* = .{
                    .name = name,
                    .where = where,
                    .required = util.jsonBool(param, "required") orelse false,
                    .description = util.jsonString(param, "description") orelse "",
                    .schema = util.jsonGet(param, "schema"),
                };
                replaced = true;
            }
        }
        if (!replaced) try out.append(arena, .{
            .name = name,
            .where = where,
            .required = util.jsonBool(param, "required") orelse util.eql(where, "path"),
            .description = util.jsonString(param, "description") orelse "",
            .schema = util.jsonGet(param, "schema"),
        });
    }
}

fn writeParam(html: *std.ArrayList(u8), arena: std.mem.Allocator, spec: std.json.Value, param: Param) !void {
    try html.appendSlice(arena, "<div class=\"field\"><div class=\"field-head\"><code class=\"field-name\">");
    try util.appendEscaped(html, arena, param.name);
    try html.appendSlice(arena, "</code>");
    if (param.schema) |schema| {
        try html.appendSlice(arena, "<span class=\"field-type\">");
        try util.appendEscaped(html, arena, typeName(resolve(spec, schema, 0)));
        try html.appendSlice(arena, "</span>");
    }
    try html.print(arena, "<span class=\"field-loc\">{s}</span>", .{param.where});
    if (param.required) try html.appendSlice(arena, "<span class=\"field-flag\">required</span>");
    try html.appendSlice(arena, "</div>");
    if (param.description.len > 0) {
        try html.appendSlice(arena, "<div class=\"field-body\"><p>");
        try util.appendEscaped(html, arena, param.description);
        try html.appendSlice(arena, "</p></div>");
    }
    try html.appendSlice(arena, "</div>\n");
}

fn writeSchema(html: *std.ArrayList(u8), arena: std.mem.Allocator, spec: std.json.Value, schema_in: std.json.Value, depth: usize) !void {
    if (depth > 6) return;
    const schema = resolve(spec, schema_in, 0);
    const kind = typeName(schema);
    if (util.eql(kind, "array")) {
        try html.appendSlice(arena, "<p class=\"schema-note\">Array of ");
        try util.appendEscaped(html, arena, if (util.jsonGet(schema, "items")) |items| typeName(resolve(spec, items, 0)) else "items");
        try html.appendSlice(arena, "</p>\n");
        if (util.jsonGet(schema, "items")) |items| try writeSchema(html, arena, spec, items, depth + 1);
        return;
    }
    const props = util.jsonGet(schema, "properties") orelse return;
    if (props != .object) return;
    const required = util.jsonArray(util.jsonGet(schema, "required") orelse .{ .null = {} });
    var it = props.object.iterator();
    while (it.next()) |entry| {
        const name = entry.key_ptr.*;
        const prop = resolve(spec, entry.value_ptr.*, 0);
        var is_required = false;
        if (required) |list| for (list) |item| if (item == .string and util.eql(item.string, name)) {
            is_required = true;
        };
        try html.appendSlice(arena, "<div class=\"field response\"><div class=\"field-head\"><code class=\"field-name\">");
        try util.appendEscaped(html, arena, name);
        try html.appendSlice(arena, "</code><span class=\"field-type\">");
        try util.appendEscaped(html, arena, typeName(prop));
        try html.appendSlice(arena, "</span>");
        if (is_required) try html.appendSlice(arena, "<span class=\"field-flag\">required</span>");
        try html.appendSlice(arena, "</div><div class=\"field-body\">");
        if (util.jsonString(prop, "description")) |desc| {
            try html.appendSlice(arena, "<p>");
            try util.appendEscaped(html, arena, desc);
            try html.appendSlice(arena, "</p>");
        }
        if (util.jsonArray(util.jsonGet(prop, "enum") orelse .{ .null = {} })) |choices| {
            try html.appendSlice(arena, "<p>");
            for (choices, 0..) |choice, i| {
                if (i != 0) try html.appendSlice(arena, ", ");
                try html.appendSlice(arena, "<code>");
                try appendJsonish(html, arena, choice);
                try html.appendSlice(arena, "</code>");
            }
            try html.appendSlice(arena, "</p>");
        }
        try writeSchema(html, arena, spec, prop, depth + 1);
        try html.appendSlice(arena, "</div></div>\n");
    }
}

fn jsonContent(value: std.json.Value) ?std.json.Value {
    const content = util.jsonGet(value, "content") orelse return null;
    const json = util.jsonGet(content, "application/json") orelse util.jsonGet(content, "application/problem+json") orelse return null;
    return util.jsonGet(json, "schema");
}

fn typeName(schema: std.json.Value) []const u8 {
    if (util.jsonString(schema, "type")) |t| return t;
    if (util.jsonGet(schema, "enum") != null) return "enum";
    if (util.jsonGet(schema, "properties") != null) return "object";
    if (util.jsonGet(schema, "anyOf") != null or util.jsonGet(schema, "oneOf") != null) return "one of";
    return "any";
}

fn resolve(spec: std.json.Value, value: std.json.Value, depth: usize) std.json.Value {
    if (depth > 8 or value != .object) return value;
    const ref = util.jsonString(value, "$ref") orelse return value;
    if (!util.starts(ref, "#/")) return value;
    var cursor = spec;
    var it = std.mem.splitScalar(u8, ref[2..], '/');
    while (it.next()) |part| {
        const key = unescapePointer(part);
        cursor = util.jsonGet(cursor, key) orelse return value;
    }
    return resolve(spec, cursor, depth + 1);
}

fn unescapePointer(part: []const u8) []const u8 {
    if (std.mem.findScalar(u8, part, '~') == null) return part;
    return part;
}

fn appendJsonish(html: *std.ArrayList(u8), arena: std.mem.Allocator, value: std.json.Value) !void {
    switch (value) {
        .string => |s| try util.appendEscaped(html, arena, s),
        .integer => |n| try html.print(arena, "{d}", .{n}),
        .float => |n| try html.print(arena, "{d}", .{n}),
        .bool => |b| try html.appendSlice(arena, if (b) "true" else "false"),
        .null => try html.appendSlice(arena, "null"),
        else => try html.appendSlice(arena, "…"),
    }
}

fn codeSamples(
    arena: std.mem.Allocator,
    method: []const u8,
    path: []const u8,
    server: []const u8,
    params: []const Param,
    body_schema: ?std.json.Value,
    spec: std.json.Value,
) ![]u8 {
    var example: std.ArrayList(u8) = .empty;
    if (body_schema) |schema| try writeExample(&example, arena, spec, schema, 0);
    const body = example.items;
    const url = try sampleUrl(arena, server, path, params);
    var curl: std.ArrayList(u8) = .empty;
    try curl.print(arena, "curl -X {s} '{s}'", .{ method, url });
    if (!util.eql(method, "GET") and !util.eql(method, "HEAD") and body.len > 0) {
        try curl.appendSlice(arena, " \\\n  -H 'content-type: application/json'");
        try curl.appendSlice(arena, " \\\n  -d '");
        try curl.appendSlice(arena, body);
        try curl.appendSlice(arena, "'");
    }
    var js: std.ArrayList(u8) = .empty;
    try js.print(arena, "const response = await fetch(\"{s}\", {{\n  method: \"{s}\"", .{ url, method });
    if (body.len > 0 and !util.eql(method, "GET")) {
        try js.appendSlice(arena, ",\n  headers: { \"content-type\": \"application/json\" },\n  body: JSON.stringify(");
        try js.appendSlice(arena, body);
        try js.appendSlice(arena, ")");
    }
    try js.appendSlice(arena, ",\n});\nconst data = await response.json();");
    var py: std.ArrayList(u8) = .empty;
    try py.print(arena, "import urllib.request\n\nrequest = urllib.request.Request(\n    \"{s}\",\n    method=\"{s}\",\n", .{ url, method });
    if (body.len > 0 and !util.eql(method, "GET")) {
        try py.appendSlice(arena, "    data=b\"\"\"");
        try py.appendSlice(arena, body);
        try py.appendSlice(arena, "\"\"\",\n    headers={\"content-type\": \"application/json\"},\n");
    }
    try py.appendSlice(arena, ")\nwith urllib.request.urlopen(request) as response:\n    print(response.read().decode())");

    var md: std.ArrayList(u8) = .empty;
    try md.appendSlice(arena, "<CodeGroup>\n```bash curl\n");
    try md.appendSlice(arena, curl.items);
    try md.appendSlice(arena, "\n```\n```javascript fetch.js\n");
    try md.appendSlice(arena, js.items);
    try md.appendSlice(arena, "\n```\n```python request.py\n");
    try md.appendSlice(arena, py.items);
    try md.appendSlice(arena, "\n```\n</CodeGroup>\n");
    return md.items;
}

fn sampleUrl(arena: std.mem.Allocator, server: []const u8, path: []const u8, params: []const Param) ![]u8 {
    var filled: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    while (i < path.len) {
        if (path[i] == '{') {
            const end = std.mem.findScalarPos(u8, path, i, '}') orelse path.len;
            const name = path[i + 1 .. @min(end, path.len)];
            const value = (try exampleFor(arena, params, "path", name)) orelse "id";
            try filled.appendSlice(arena, value);
            i = if (end < path.len) end + 1 else path.len;
        } else {
            try filled.append(arena, path[i]);
            i += 1;
        }
    }
    var query: std.ArrayList(u8) = .empty;
    for (params) |param| if (util.eql(param.where, "query")) {
        if (query.items.len == 0) try query.append(arena, '?') else try query.append(arena, '&');
        try query.appendSlice(arena, param.name);
        try query.append(arena, '=');
        try query.appendSlice(arena, (try exampleFor(arena, &.{param}, "query", param.name)) orelse "value");
    };
    const base = if (server.len > 0) server else "";
    return try std.fmt.allocPrint(arena, "{s}{s}{s}", .{ base, filled.items, query.items });
}

fn exampleFor(arena: std.mem.Allocator, params: []const Param, where: []const u8, name: []const u8) !?[]const u8 {
    for (params) |param| if (util.eql(param.where, where) and util.eql(param.name, name)) {
        const text = try exampleText(arena, param.schema);
        if (text.len > 0) return text;
    };
    return null;
}

fn exampleText(arena: std.mem.Allocator, schema: ?std.json.Value) ![]const u8 {
    const spec = schema orelse return "";
    const ex = util.jsonGet(spec, "example") orelse return "";
    return switch (ex) {
        .string => |v| v,
        .integer => |n| try std.fmt.allocPrint(arena, "{d}", .{n}),
        .float => |n| try std.fmt.allocPrint(arena, "{d}", .{n}),
        .bool => |b| if (b) "true" else "false",
        else => "",
    };
}

fn writeExample(buf: *std.ArrayList(u8), arena: std.mem.Allocator, spec: std.json.Value, schema_in: std.json.Value, depth: usize) error{OutOfMemory}!void {
    if (depth > 5) {
        try buf.appendSlice(arena, "null");
        return;
    }
    const schema = resolve(spec, schema_in, 0);
    if (util.jsonGet(schema, "example")) |ex| {
        try writeRawJson(buf, arena, ex);
        return;
    }
    if (util.jsonGet(schema, "default")) |ex| {
        try writeRawJson(buf, arena, ex);
        return;
    }
    if (util.jsonArray(util.jsonGet(schema, "enum") orelse .{ .null = {} })) |choices| if (choices.len > 0) {
        try writeRawJson(buf, arena, choices[0]);
        return;
    };
    const kind = util.jsonString(schema, "type") orelse if (util.jsonGet(schema, "properties") != null) "object" else "string";
    if (util.eql(kind, "object")) {
        try buf.append(arena, '{');
        const props = util.jsonGet(schema, "properties");
        if (props != null and props.? == .object) {
            var it = props.?.object.iterator();
            var first = true;
            while (it.next()) |entry| {
                if (!first) try buf.append(arena, ',');
                first = false;
                try buf.append(arena, '"');
                try buf.appendSlice(arena, entry.key_ptr.*);
                try buf.appendSlice(arena, "\":");
                try writeExample(buf, arena, spec, entry.value_ptr.*, depth + 1);
            }
        }
        try buf.append(arena, '}');
        return;
    }
    if (util.eql(kind, "array")) {
        try buf.append(arena, '[');
        if (util.jsonGet(schema, "items")) |items| try writeExample(buf, arena, spec, items, depth + 1);
        try buf.append(arena, ']');
        return;
    }
    if (util.eql(kind, "integer") or util.eql(kind, "number")) {
        try buf.appendSlice(arena, "1");
        return;
    }
    if (util.eql(kind, "boolean")) {
        try buf.appendSlice(arena, "true");
        return;
    }
    const format = util.jsonString(schema, "format") orelse "";
    if (util.eql(format, "email")) try buf.appendSlice(arena, "\"dev@example.com\"") else if (util.eql(format, "date-time")) try buf.appendSlice(arena, "\"2026-01-01T00:00:00Z\"") else try buf.appendSlice(arena, "\"string\"");
}

fn writeRawJson(buf: *std.ArrayList(u8), arena: std.mem.Allocator, value: std.json.Value) !void {
    switch (value) {
        .string => |s| {
            try buf.append(arena, '"');
            try buf.appendSlice(arena, s);
            try buf.append(arena, '"');
        },
        .integer => |n| try buf.print(arena, "{d}", .{n}),
        .float => |n| try buf.print(arena, "{d}", .{n}),
        .bool => |b| try buf.appendSlice(arena, if (b) "true" else "false"),
        .null => try buf.appendSlice(arena, "null"),
        else => try buf.appendSlice(arena, "null"),
    }
}

fn writePlayground(
    html: *std.ArrayList(u8),
    arena: std.mem.Allocator,
    method: []const u8,
    path: []const u8,
    server: []const u8,
    params: []const Param,
    body_schema: ?std.json.Value,
    spec: std.json.Value,
) !void {
    try html.appendSlice(arena, "<form class=\"play\" data-playground data-method=\"");
    try util.appendEscaped(html, arena, method);
    try html.appendSlice(arena, "\" data-server=\"");
    try util.appendEscaped(html, arena, if (server.len > 0) server else "");
    try html.appendSlice(arena, "\" data-path=\"");
    try util.appendEscaped(html, arena, path);
    try html.appendSlice(arena, "\"><div class=\"play-title\">Try it</div>");
    try html.appendSlice(arena, "<label>Authorization <input name=\"header:Authorization\" placeholder=\"Bearer token\" autocomplete=\"off\"></label>");
    for (params) |param| {
        if (!util.eql(param.where, "path") and !util.eql(param.where, "query")) continue;
        try html.appendSlice(arena, "<label>");
        try util.appendEscaped(html, arena, param.name);
        try html.print(arena, " <span>{s}</span><input name=\"{s}:{s}\" value=\"", .{ param.where, param.where, param.name });
        try util.appendEscaped(html, arena, try exampleText(arena, param.schema));
        try html.appendSlice(arena, "\"></label>");
    }
    if (body_schema) |schema| {
        var example: std.ArrayList(u8) = .empty;
        try writeExample(&example, arena, spec, schema, 0);
        try html.appendSlice(arena, "<label>Body <textarea name=\"body\">");
        try util.appendEscaped(html, arena, example.items);
        try html.appendSlice(arena, "</textarea></label>");
    }
    try html.appendSlice(arena, "<button type=\"submit\">Send request</button><pre class=\"play-out\">The response will appear here.</pre></form>\n");
}
