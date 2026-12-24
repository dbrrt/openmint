const std = @import("std");
const util = @import("util.zig");
const markdown = @import("markdown.zig");
const icons = @import("icons.zig");

pub const Operation = struct {
    method: []const u8,
    path: []const u8,
    slug: []const u8,
    summary: []const u8,
    description: []const u8,
    tag: []const u8,
    html: []const u8,
    plain: []const u8,
    /// Examples for the right-hand column. Version 1 keeps them inside `html`.
    rail: []const u8 = "",
    deprecated: bool = false,
};

pub fn load(arena: std.mem.Allocator, io: std.Io, root: []const u8, spec_path: []const u8) !std.json.Value {
    const path = try util.join(arena, &.{ root, spec_path });
    const text = try util.readAll(io, arena, path);
    if (util.ends(spec_path, ".yaml") or util.ends(spec_path, ".yml")) return error.YamlUnsupported;
    return std.json.parseFromSliceLeaky(std.json.Value, arena, text, .{}) catch return error.InvalidJson;
}

pub fn collect(arena: std.mem.Allocator, spec: std.json.Value, theme_version: i64) ![]Operation {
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
            const page: V2 = if (theme_version == 1)
                .{ .main = try renderOperation(arena, spec, item, op, upper, path, summary, description, server), .rail = "" }
            else
                try renderV2(arena, spec, item, op, upper, path, summary, server);
            const plain = try std.fmt.allocPrint(arena, "{s} {s} {s} {s}", .{ upper, path, summary, description });
            try out.append(arena, .{
                .method = upper,
                .path = path,
                .slug = slug,
                .summary = summary,
                .description = description,
                .tag = tag,
                .html = page.main,
                .rail = page.rail,
                .deprecated = util.jsonBool(op, "deprecated") orelse false,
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
    deprecated: bool = false,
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
            .deprecated = util.jsonBool(param, "deprecated") orelse false,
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

// Version 2 pages: the reference is ordinary page content and the examples sit
// in the right-hand column.

const V2 = struct { main: []const u8, rail: []const u8 };

fn renderV2(
    arena: std.mem.Allocator,
    spec: std.json.Value,
    path_item: std.json.Value,
    op: std.json.Value,
    method: []const u8,
    path: []const u8,
    summary: []const u8,
    server: []const u8,
) !V2 {
    var html: std.ArrayList(u8) = .empty;
    const params = try mergedParams(arena, spec, path_item, op);
    const auth = try authFields(arena, spec, op);
    const body: ?std.json.Value = if (util.jsonGet(op, "requestBody")) |b| resolve(spec, b, 0) else null;
    const body_schema = if (body) |b| jsonContent(b) else null;

    try writeEndpoint(&html, arena, method, path, true);

    if (auth.len > 0) {
        try openSection(&html, arena, "authorizations", "Authorizations", null);
        for (auth) |param| try writeField(&html, arena, spec, param.name, param.schema, param.where, true, false, param.description, 0);
        try html.appendSlice(arena, "</section>\n");
    }
    const groups = [_][3][]const u8{
        .{ "path", "path-parameters", "Path Parameters" }, .{ "query", "query-parameters", "Query Parameters" },
        .{ "header", "headers", "Headers" },               .{ "cookie", "cookies", "Cookies" },
    };
    for (groups) |group| {
        var open = false;
        for (params) |param| if (util.eql(param.where, group[0])) {
            if (!open) try openSection(&html, arena, group[1], group[2], null);
            open = true;
            try writeField(&html, arena, spec, param.name, param.schema, "", param.required, param.deprecated, param.description, 0);
        };
        if (open) try html.appendSlice(arena, "</section>\n");
    }
    if (body) |b| {
        try openSection(&html, arena, "body", "Body", contentName(b));
        try writeNote(&html, arena, util.jsonString(b, "description"));
        if (body_schema) |schema| try writeProps(&html, arena, spec, schema, 0);
        try html.appendSlice(arena, "</section>\n");
    }

    var rail: std.ArrayList(u8) = .empty;
    const samples = try sampleFences(arena, spec, method, path, server, params, auth, body_schema, summary);
    try rail.appendSlice(arena, "<div class=\"example\" data-component-item=\"api-examples\" data-example=\"request\">\n");
    try rail.appendSlice(arena, (try markdown.render(arena, samples, .{ .id_prefix = "req-" })).html);
    try rail.appendSlice(arena, "</div>\n");

    if (util.jsonGet(op, "responses")) |responses| if (responses == .object and responses.object.count() > 0) {
        var examples: std.ArrayList(u8) = .empty;
        const codes = responses.object.keys();
        try html.appendSlice(arena, "<section class=\"api-section\" data-component-item=\"api-fields\" data-statuses><div class=\"api-section-head\"><h2 id=\"response\">Response</h2><label class=\"pick\"><select aria-label=\"Response status\">");
        for (codes) |code| {
            try html.appendSlice(arena, "<option>");
            try util.appendEscaped(&html, arena, code);
            try html.appendSlice(arena, "</option>");
        }
        try html.appendSlice(arena, "</select>");
        try icons.appendSpan(&html, arena, "chevrons-up-down");
        try html.appendSlice(arena, "</label></div>\n");
        for (codes, responses.object.values(), 0..) |code, value, index| {
            const response = resolve(spec, value, 0);
            try html.appendSlice(arena, "<div class=\"status-panel");
            if (index == 0) try html.appendSlice(arena, " is-active");
            try html.appendSlice(arena, "\" data-status=\"");
            try util.appendEscaped(&html, arena, code);
            try html.appendSlice(arena, "\">");
            try writeNote(&html, arena, util.jsonString(response, "description"));
            if (jsonContent(response)) |schema| {
                try writeProps(&html, arena, spec, schema, 0);
                var compact: std.ArrayList(u8) = .empty;
                try writeExample(&compact, arena, spec, schema, 0);
                try examples.print(arena, "````json {s}\n{s}\n````\n", .{ code, try prettyJson(arena, compact.items) });
            }
            try html.appendSlice(arena, "</div>\n");
        }
        try html.appendSlice(arena, "</section>\n");
        if (examples.items.len > 0) {
            try rail.appendSlice(arena, "<div class=\"example\" data-component-item=\"api-examples\" data-example=\"response\">\n");
            const group = try std.fmt.allocPrint(arena, "<CodeGroup>\n{s}</CodeGroup>\n", .{examples.items});
            try rail.appendSlice(arena, (try markdown.render(arena, group, .{ .id_prefix = "res-" })).html);
            try rail.appendSlice(arena, "</div>\n");
        }
    };
    try writeDialog(&html, arena, spec, method, path, server, params, auth, body_schema, summary);
    return .{ .main = html.items, .rail = rail.items };
}

fn writeEndpoint(html: *std.ArrayList(u8), arena: std.mem.Allocator, method: []const u8, path: []const u8, button: bool) !void {
    const lower = try std.ascii.allocLowerString(arena, method);
    try html.print(arena, "<div class=\"endpoint\" data-component-item=\"api-endpoint\"><span class=\"method method-{s}\" data-component-item=\"api-method\">{s}</span><code class=\"endpoint-path\">", .{ lower, if (util.eql(method, "DELETE")) "DEL" else method });
    var parts = std.mem.tokenizeScalar(u8, path, '/');
    while (parts.next()) |part| {
        const variable = std.mem.findScalar(u8, part, '{') != null;
        try html.appendSlice(arena, if (variable) "<i>/</i><b>" else "<i>/</i>");
        try util.appendEscaped(html, arena, part);
        if (variable) try html.appendSlice(arena, "</b>");
    }
    try html.appendSlice(arena, "</code>");
    if (button) try html.appendSlice(arena, "<button type=\"button\" class=\"cta\" data-try data-component-item=\"api-playground-trigger\">Try it</button>");
    try html.appendSlice(arena, "</div>\n");
}

fn openSection(html: *std.ArrayList(u8), arena: std.mem.Allocator, id: []const u8, title: []const u8, side: ?[]const u8) !void {
    try html.print(arena, "<section class=\"api-section\" data-component-item=\"api-fields\"><div class=\"api-section-head\"><h2 id=\"{s}\">{s}</h2>", .{ id, title });
    if (side) |text| {
        try html.appendSlice(arena, "<span class=\"pick\">");
        try util.appendEscaped(html, arena, text);
        try html.appendSlice(arena, "</span>");
    }
    try html.appendSlice(arena, "</div>\n");
}

fn writeNote(html: *std.ArrayList(u8), arena: std.mem.Allocator, text: ?[]const u8) !void {
    const note = text orelse return;
    if (note.len == 0) return;
    try html.appendSlice(arena, "<div class=\"api-section-note flow\">");
    try html.appendSlice(arena, (try markdown.render(arena, note, .{})).html);
    try html.appendSlice(arena, "</div>\n");
}

fn contentName(value: std.json.Value) ?[]const u8 {
    const content = util.jsonGet(value, "content") orelse return null;
    if (content != .object or content.object.count() == 0) return null;
    return content.object.keys()[0];
}

/// Security schemes of the operation, or of the document, as header-like fields.
fn authFields(arena: std.mem.Allocator, spec: std.json.Value, op: std.json.Value) ![]Param {
    const rules = util.jsonArray(util.jsonGet(op, "security") orelse util.jsonGet(spec, "security") orelse return &.{}) orelse return &.{};
    const schemes = util.jsonGet(util.jsonGet(spec, "components") orelse return &.{}, "securitySchemes") orelse return &.{};
    var out: std.ArrayList(Param) = .empty;
    // The first rule is the default way in; the others are alternatives.
    if (rules.len == 0 or rules[0] != .object) return &.{};
    for (rules[0].object.keys()) |name| {
        const scheme = resolve(spec, util.jsonGet(schemes, name) orelse continue, 0);
        const api_key = util.eql(util.jsonString(scheme, "type") orelse "", "apiKey");
        const basic = util.eqlIgnore(util.jsonString(scheme, "scheme") orelse "", "basic");
        const fallback: []const u8 = if (api_key) "" else if (basic) "Basic authentication header of the form `Basic <encoded-value>`." else "Bearer authentication header of the form `Bearer <token>`.";
        try out.append(arena, .{
            .name = if (api_key) util.jsonString(scheme, "name") orelse name else "Authorization",
            .where = if (api_key) util.jsonString(scheme, "in") orelse "header" else "header",
            .required = true,
            .description = util.jsonString(scheme, "description") orelse fallback,
            .schema = null,
        });
    }
    return out.items;
}

/// `integer<int64>`, `string[]`, `enum<string>`, `object`.
fn typeLabel(arena: std.mem.Allocator, spec: std.json.Value, schema: std.json.Value) ![]const u8 {
    const kind = typeName(schema);
    if (util.eql(kind, "array")) {
        const items = util.jsonGet(schema, "items") orelse return "array";
        return std.fmt.allocPrint(arena, "{s}[]", .{try typeLabel(arena, spec, resolve(spec, items, 0))});
    }
    if (util.jsonGet(schema, "allOf") != null) return "object";
    if (util.jsonGet(schema, "enum") != null) return std.fmt.allocPrint(arena, "enum<{s}>", .{if (util.eql(kind, "enum")) "string" else kind});
    if (util.jsonString(schema, "format")) |format| return std.fmt.allocPrint(arena, "{s}<{s}>", .{ kind, format });
    return kind;
}

const Prop = struct { name: []const u8, schema: std.json.Value, required: bool };

fn propsOf(arena: std.mem.Allocator, spec: std.json.Value, schema_in: std.json.Value, out: *std.ArrayList(Prop), depth: usize) !void {
    if (depth > 8) return;
    const schema = resolve(spec, schema_in, 0);
    if (util.jsonGet(schema, "allOf")) |all| for (util.jsonArray(all) orelse &.{}) |part| try propsOf(arena, spec, part, out, depth + 1);
    const required = util.jsonArray(util.jsonGet(schema, "required") orelse .{ .null = {} }) orelse &.{};
    const props = util.jsonGet(schema, "properties") orelse return;
    if (props != .object) return;
    for (props.object.keys(), props.object.values()) |name, value| {
        var needed = false;
        for (required) |item| if (item == .string and util.eql(item.string, name)) {
            needed = true;
        };
        try out.append(arena, .{ .name = name, .schema = value, .required = needed });
    }
}

fn writeProps(html: *std.ArrayList(u8), arena: std.mem.Allocator, spec: std.json.Value, schema_in: std.json.Value, depth: usize) error{OutOfMemory}!void {
    if (depth > 6) return;
    const schema = resolve(spec, schema_in, 0);
    if (util.eql(typeName(schema), "array")) {
        if (util.jsonGet(schema, "items")) |items| try writeProps(html, arena, spec, items, depth + 1);
        return;
    }
    var props: std.ArrayList(Prop) = .empty;
    try propsOf(arena, spec, schema, &props, 0);
    for (props.items) |prop| {
        const value = resolve(spec, prop.schema, 0);
        try writeField(html, arena, spec, prop.name, value, "", prop.required, util.jsonBool(value, "deprecated") orelse false, util.jsonString(value, "description") orelse "", depth);
    }
    const choices = util.jsonGet(schema, "oneOf") orelse util.jsonGet(schema, "anyOf") orelse return;
    for (util.jsonArray(choices) orelse &.{}, 1..) |choice, n| {
        const option = resolve(spec, choice, 0);
        const label = util.jsonString(option, "title") orelse try std.fmt.allocPrint(arena, "Option {d}", .{n});
        try openExpandable(html, arena, label, n == 1);
        try writeProps(html, arena, spec, option, depth + 1);
        try html.appendSlice(arena, "</div></details>\n");
    }
}

fn openExpandable(html: *std.ArrayList(u8), arena: std.mem.Allocator, label: []const u8, open: bool) !void {
    try html.print(arena, "<details class=\"expandable\"{s}><summary>", .{if (open) " open" else ""});
    try icons.appendSpan(html, arena, "chevron-right");
    try html.appendSlice(arena, "<span>");
    try util.appendEscaped(html, arena, label);
    try html.appendSlice(arena, "</span></summary><div class=\"flow\">\n");
}

fn writeField(
    html: *std.ArrayList(u8),
    arena: std.mem.Allocator,
    spec: std.json.Value,
    name: []const u8,
    schema_in: ?std.json.Value,
    where: []const u8,
    required: bool,
    deprecated: bool,
    description: []const u8,
    depth: usize,
) error{OutOfMemory}!void {
    const schema: ?std.json.Value = if (schema_in) |s| resolve(spec, s, 0) else null;
    var default: std.ArrayList(u8) = .empty;
    if (schema) |s| if (util.jsonGet(s, "default")) |value| try writeRawJson(&default, arena, value);
    try html.appendSlice(arena, "<div class=\"field\" data-component-item=\"api-field\">");
    try markdown.writeFieldHead(html, arena, .{
        .name = name,
        .type = if (schema) |s| try typeLabel(arena, spec, s) else "string",
        .location = where,
        .required = required,
        .deprecated = deprecated,
        .default = if (default.items.len > 0) default.items else null,
    });
    var body: std.ArrayList(u8) = .empty;
    if (description.len > 0) try body.appendSlice(arena, (try markdown.render(arena, description, .{})).html);
    if (schema) |s| {
        if (util.jsonArray(util.jsonGet(s, "enum") orelse .{ .null = {} })) |choices| {
            try body.appendSlice(arena, "<p>Available options: ");
            for (choices, 0..) |choice, i| {
                try body.appendSlice(arena, if (i != 0) ", <code>" else "<code>");
                try appendJsonish(&body, arena, choice);
                try body.appendSlice(arena, "</code>");
            }
            try body.appendSlice(arena, "</p>\n");
        }
        if (util.jsonGet(s, "example")) |example| if (example != .object and example != .array) {
            var text: std.ArrayList(u8) = .empty;
            try writeRawJson(&text, arena, example);
            try body.appendSlice(arena, "<p>Example: <code>");
            try util.appendEscaped(&body, arena, text.items);
            try body.appendSlice(arena, "</code></p>\n");
        };
        const inner = if (util.eql(typeName(s), "array")) util.jsonGet(s, "items") orelse s else s;
        var children: std.ArrayList(Prop) = .empty;
        try propsOf(arena, spec, inner, &children, 0);
        const count = children.items.len;
        if (depth < 5 and (count > 0 or util.jsonGet(resolve(spec, inner, 0), "oneOf") != null or util.jsonGet(resolve(spec, inner, 0), "anyOf") != null)) {
            const label = if (count == 0) "Show options" else try std.fmt.allocPrint(arena, "Show {d} {s}", .{ count, if (count == 1) "child" else "children" });
            try openExpandable(&body, arena, label, false);
            try writeProps(&body, arena, spec, inner, depth + 1);
            try body.appendSlice(arena, "</div></details>\n");
        }
    }
    if (body.items.len > 0) {
        try html.appendSlice(arena, "<div class=\"field-body flow\">");
        try html.appendSlice(arena, body.items);
        try html.appendSlice(arena, "</div>");
    }
    try html.appendSlice(arena, "</div>\n");
}

/// Indents the compact JSON that `writeExample` produces.
fn prettyJson(arena: std.mem.Allocator, compact: []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    var depth: usize = 0;
    var quoted = false;
    for (compact, 0..) |c, i| {
        if (quoted) {
            try out.append(arena, c);
            if (c == '"' and !escaped(compact, i)) quoted = false;
            continue;
        }
        switch (c) {
            '"' => {
                quoted = true;
                try out.append(arena, c);
            },
            '{', '[' => {
                try out.append(arena, c);
                if (i + 1 < compact.len and (compact[i + 1] == '}' or compact[i + 1] == ']')) continue;
                depth += 1;
                try newline(&out, arena, depth);
            },
            '}', ']' => {
                if (i > 0 and compact[i - 1] != '{' and compact[i - 1] != '[') {
                    depth -|= 1;
                    try newline(&out, arena, depth);
                }
                try out.append(arena, c);
            },
            ',' => {
                try out.append(arena, c);
                try newline(&out, arena, depth);
            },
            ':' => try out.appendSlice(arena, ": "),
            else => try out.append(arena, c),
        }
    }
    return out.items;
}

fn escaped(text: []const u8, at: usize) bool {
    var n: usize = 0;
    while (n < at and text[at - 1 - n] == '\\') n += 1;
    return n % 2 == 1;
}

fn newline(out: *std.ArrayList(u8), arena: std.mem.Allocator, depth: usize) !void {
    try out.append(arena, '\n');
    try out.appendNTimes(arena, ' ', depth * 2);
}

fn sampleFences(
    arena: std.mem.Allocator,
    spec: std.json.Value,
    method: []const u8,
    path: []const u8,
    server: []const u8,
    params: []const Param,
    auth: []const Param,
    body_schema: ?std.json.Value,
    summary: []const u8,
) ![]const u8 {
    var example: std.ArrayList(u8) = .empty;
    if (body_schema) |schema| try writeExample(&example, arena, spec, schema, 0);
    const body = if (example.items.len > 0) try prettyJson(arena, example.items) else "";
    const url = try sampleUrl(arena, server, path, params);
    var curl: std.ArrayList(u8) = .empty;
    var js: std.ArrayList(u8) = .empty;
    var py: std.ArrayList(u8) = .empty;
    try curl.print(arena, "curl --request {s} \\\n  --url '{s}'", .{ method, url });
    try js.print(arena, "const response = await fetch(\"{s}\", {{\n  method: \"{s}\",\n", .{ url, method });
    try py.print(arena, "import requests\n\nresponse = requests.request(\n    \"{s}\",\n    \"{s}\",\n", .{ method, url });
    if (auth.len > 0 or body.len > 0) {
        try js.appendSlice(arena, "  headers: {\n");
        try py.appendSlice(arena, "    headers={\n");
        for (auth) |field| {
            const value: []const u8 = if (util.eql(field.name, "Authorization")) "Bearer <token>" else "<api-key>";
            try curl.print(arena, " \\\n  --header '{s}: {s}'", .{ field.name, value });
            try js.print(arena, "    \"{s}\": \"{s}\",\n", .{ field.name, value });
            try py.print(arena, "        \"{s}\": \"{s}\",\n", .{ field.name, value });
        }
        if (body.len > 0) {
            try curl.appendSlice(arena, " \\\n  --header 'Content-Type: application/json'");
            try js.appendSlice(arena, "    \"Content-Type\": \"application/json\",\n");
            try py.appendSlice(arena, "        \"Content-Type\": \"application/json\",\n");
        }
        try js.appendSlice(arena, "  },\n");
        try py.appendSlice(arena, "    },\n");
    }
    if (body.len > 0) {
        try curl.print(arena, " \\\n  --data '{s}'", .{body});
        try js.print(arena, "  body: JSON.stringify({s}),\n", .{body});
        // A raw string: JSON's true and null are not Python names.
        try py.print(arena, "    data=r\"\"\"{s}\"\"\",\n", .{body});
    }
    try js.appendSlice(arena, "});\nconst data = await response.json();");
    try py.appendSlice(arena, ")\nprint(response.json())");
    var name: std.ArrayList(u8) = .empty;
    for (summary) |c| try name.append(arena, if (c == '"' or c == '\n') ' ' else c);
    return std.fmt.allocPrint(arena, "<CodeGroup dropdown>\n````curl title=\"{s}\"\n{s}\n````\n````javascript title=\"{s}\"\n{s}\n````\n````python title=\"{s}\"\n{s}\n````\n</CodeGroup>\n", .{ name.items, curl.items, name.items, js.items, name.items, py.items });
}

fn writeDialog(
    html: *std.ArrayList(u8),
    arena: std.mem.Allocator,
    spec: std.json.Value,
    method: []const u8,
    path: []const u8,
    server: []const u8,
    params: []const Param,
    auth: []const Param,
    body_schema: ?std.json.Value,
    summary: []const u8,
) !void {
    try html.appendSlice(arena, "<dialog class=\"play\" data-component-item=\"api-playground\" aria-label=\"Try it\"><div class=\"play-bar\"><span>");
    try util.appendEscaped(html, arena, summary);
    try html.appendSlice(arena, "</span><button type=\"button\" class=\"tool\" data-close aria-label=\"Close\">");
    try icons.appendSpan(html, arena, "x");
    try html.appendSlice(arena, "</button></div><form class=\"play-form\" data-playground data-method=\"");
    try util.appendEscaped(html, arena, method);
    try html.appendSlice(arena, "\" data-server=\"");
    try util.appendEscaped(html, arena, server);
    try html.appendSlice(arena, "\" data-path=\"");
    try util.appendEscaped(html, arena, path);
    try html.appendSlice(arena, "\"><div class=\"play-line\">");
    try writeEndpoint(html, arena, method, path, false);
    try html.appendSlice(arena, "<button type=\"submit\" class=\"send\">Send</button></div><div class=\"play-cols\"><div>\n");
    if (auth.len > 0) {
        try openPlayGroup(html, arena, "Authorization");
        for (auth) |field| try writePlayField(html, arena, spec, field, field.where);
        try html.appendSlice(arena, "</details>\n");
    }
    const groups = [_][2][]const u8{ .{ "path", "Path" }, .{ "query", "Query" }, .{ "header", "Headers" } };
    for (groups) |group| {
        var open = false;
        for (params) |param| if (util.eql(param.where, group[0])) {
            if (!open) try openPlayGroup(html, arena, group[1]);
            open = true;
            try writePlayField(html, arena, spec, param, group[0]);
        };
        if (open) try html.appendSlice(arena, "</details>\n");
    }
    if (body_schema) |schema| {
        var example: std.ArrayList(u8) = .empty;
        try writeExample(&example, arena, spec, schema, 0);
        try openPlayGroup(html, arena, "Body");
        try html.appendSlice(arena, "<label class=\"play-field is-body\"><textarea name=\"body\" aria-label=\"Request body\" spellcheck=\"false\">");
        try util.appendEscaped(html, arena, try prettyJson(arena, example.items));
        try html.appendSlice(arena, "</textarea></label></details>\n");
    }
    try html.appendSlice(arena, "</div><pre class=\"play-out\" aria-live=\"polite\">The response will appear here.</pre></div></form></dialog>\n");
}

fn openPlayGroup(html: *std.ArrayList(u8), arena: std.mem.Allocator, title: []const u8) !void {
    try html.appendSlice(arena, "<details class=\"play-group\" open><summary>");
    try icons.appendSpan(html, arena, "chevron-down");
    try html.print(arena, "{s}</summary>", .{title});
}

fn writePlayField(html: *std.ArrayList(u8), arena: std.mem.Allocator, spec: std.json.Value, param: Param, where: []const u8) !void {
    try html.appendSlice(arena, "<label class=\"play-field\">");
    try markdown.writeFieldHead(html, arena, .{
        .name = param.name,
        .type = if (param.schema) |s| try typeLabel(arena, spec, resolve(spec, s, 0)) else "string",
        .required = param.required,
    });
    try html.print(arena, "<input name=\"{s}:", .{where});
    try util.appendEscaped(html, arena, param.name);
    try html.appendSlice(arena, "\" autocomplete=\"off\" placeholder=\"enter ");
    try util.appendEscaped(html, arena, param.name);
    try html.appendSlice(arena, "\" value=\"");
    try util.appendEscaped(html, arena, try exampleText(arena, param.schema));
    try html.appendSlice(arena, "\"></label>");
}

test "version 2 operation: sections, types, rail examples and playground" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const spec = try std.json.parseFromSliceLeaky(std.json.Value, arena,
        \\{"servers":[{"url":"https://api.test"}],"security":[{"key":[]}],
        \\ "components":{"securitySchemes":{"key":{"type":"apiKey","in":"header","name":"X-Key"}}},
        \\ "paths":{"/pets/{id}":{"post":{"summary":"Update a pet","deprecated":true,
        \\  "parameters":[{"name":"id","in":"path","required":true,"schema":{"type":"integer","format":"int64"}}],
        \\  "requestBody":{"content":{"application/json":{"schema":{"type":"object","required":["name"],"properties":{
        \\    "name":{"type":"string","example":"a:b,{c}"},"tags":{"type":"array","items":{"type":"object","properties":{"id":{"type":"integer"}}}},
        \\    "status":{"type":"string","enum":["on","off"]}}}}}},
        \\  "responses":{"200":{"description":"Done","content":{"application/json":{"schema":{"type":"object","properties":{"ok":{"type":"boolean"}}}}}}}}}}}
    , .{});
    const ops = try collect(arena, spec, 2);
    try std.testing.expectEqual(@as(usize, 1), ops.len);
    try std.testing.expect(ops[0].deprecated);
    for ([_][]const u8{
        "Authorizations",     "X-Key",                                                "Path Parameters", "integer&lt;int64&gt;",   "object[]",         "Show 1 child",
        "enum&lt;string&gt;", "Available options: <code>on</code>, <code>off</code>", "data-try",        "<dialog class=\"play\"", "name=\"path:id\"", "name=\"header:X-Key\"",
    }) |needle| if (std.mem.find(u8, ops[0].html, needle) == null) {
        std.debug.print("missing {s}\n", .{needle});
        return error.TestExpectedEqual;
    };
    try std.testing.expect(std.mem.find(u8, ops[0].rail, "data-example=\"request\"") != null);
    try std.testing.expect(std.mem.find(u8, ops[0].rail, "data-example=\"response\"") != null);
    // Punctuation inside a string is not structure.
    try std.testing.expectEqualStrings("{\n  \"a\": \"a:b,{c}\",\n  \"b\": []\n}", try prettyJson(arena, "{\"a\":\"a:b,{c}\",\"b\":[]}"));
}
