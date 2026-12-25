const std = @import("std");
const util = @import("util.zig");
const markdown = @import("markdown.zig");
const icons = @import("icons.zig");
const yaml_reader = @import("yaml.zig");
const swagger = @import("swagger.zig");
const remote = @import("remote.zig");

const Value = std.json.Value;

/// One operation or webhook of a file, not rendered yet.
pub const Operation = struct {
    /// Upper case; `WEBHOOK` for webhooks.
    method: []const u8,
    /// The path, or the name of the webhook.
    path: []const u8,
    title: []const u8,
    /// First paragraph of the description, and the Markdown after it.
    description: []const u8,
    details: []const u8,
    /// Name of the first tag. Empty without tags.
    tag: []const u8,
    /// Last part of the address, from the summary and from `operationId`.
    slug: []const u8,
    id_slug: []const u8,
    /// `x-mint.href`: the whole address.
    href: ?[]const u8,
    /// `x-mint.content`: MDX shown before the reference.
    content: []const u8,
    /// `x-mint.metadata` and `x-hidden`, written as frontmatter.
    meta: []const u8,
    deprecated: bool,
    item: Value,
    value: Value,

    pub fn isWebhook(self: Operation) bool {
        return util.eql(self.method, "WEBHOOK");
    }
};

pub const Display = enum { interactive, simple, none };

pub const Options = struct {
    theme_version: i64 = 2,
    display: Display = .interactive,
    /// `api.examples`: which snippets, in which order. Empty means all.
    languages: []const []const u8 = &.{},
    required_only: bool = false,
    autogenerate: bool = true,
    /// `api.params.post`: spec fields shown as pills on every parameter.
    post: []const []const u8 = &.{},
};

const Doc = struct { spec: Value, options: Options };

const methods = [_][]const u8{ "get", "post", "put", "patch", "delete", "head", "options", "trace" };

pub const Failure = struct { message: []const u8 = "" };

/// Reads a JSON or YAML file of the project or at an `https` address.
/// `failure` says what is wrong with it.
pub fn load(arena: std.mem.Allocator, io: std.Io, root: []const u8, spec_path: []const u8, cache: ?*remote.Cache, failure: *Failure) !Value {
    if (remote.isAddress(spec_path)) {
        if (!util.starts(spec_path, "https://")) {
            failure.message = "only https:// addresses are downloaded";
            return error.BadSpec;
        }
        const fetched = if (cache) |kept| kept.fetch(arena, io, spec_path, &failure.message) else remote.fetch(arena, io, spec_path, &failure.message);
        const text = fetched catch |err| return if (err == error.Unreachable) error.BadSpec else err;
        // An address need not end in the name of a format.
        const json = util.starts(util.trim(text), "{");
        return parse(arena, if (json) "spec.json" else "spec.yaml", text, failure);
    }
    const text = util.readAll(io, arena, try util.join(arena, &.{ root, spec_path })) catch |err| {
        failure.message = if (err == error.FileNotFound) "no such file" else @errorName(err);
        return error.BadSpec;
    };
    return parse(arena, spec_path, text, failure);
}

pub fn parse(arena: std.mem.Allocator, name: []const u8, text: []const u8, failure: *Failure) !Value {
    const value = if (util.ends(name, ".yaml") or util.ends(name, ".yml")) yaml: {
        var problem: yaml_reader.Failure = .{};
        break :yaml yaml_reader.parse(arena, text, &problem) catch |err| {
            if (err == error.OutOfMemory) return err;
            failure.message = try std.fmt.allocPrint(arena, "line {d}: {s}", .{ problem.line, problem.message });
            return error.BadSpec;
        };
    } else json: {
        var scanner = std.json.Scanner.initCompleteInput(arena, text);
        var place: std.json.Diagnostics = .{};
        scanner.enableDiagnostics(&place);
        break :json std.json.parseFromTokenSourceLeaky(Value, arena, &scanner, .{}) catch |err| {
            if (err == error.OutOfMemory) return error.OutOfMemory;
            failure.message = try std.fmt.allocPrint(arena, "line {d}: not valid JSON", .{place.getLine()});
            return error.BadSpec;
        };
    };
    if (swagger.isSwagger(value)) return swagger.toOpenApi(arena, value);
    if (util.jsonGet(value, "swagger") != null) {
        failure.message = "of the Swagger versions, only 2.0 is supported";
        return error.BadSpec;
    }
    const version = util.jsonGet(value, "openapi") orelse {
        failure.message = "it has no `openapi` version, so it is not an OpenAPI file";
        return error.BadSpec;
    };
    // Unquoted in YAML, `3.1` is a number.
    if (switch (version) {
        .string => |s| !util.starts(s, "3."),
        .float => |n| n < 3 or n >= 4,
        else => true,
    }) {
        failure.message = "OpenAPI 3.0, 3.1 and 3.2 are supported";
        return error.BadSpec;
    }
    return value;
}

/// Every operation and webhook that has a page, in the order of the file.
pub fn collect(arena: std.mem.Allocator, spec: Value) ![]Operation {
    var out: std.ArrayList(Operation) = .empty;
    for ([_][]const u8{ "paths", "webhooks" }) |section| {
        const entries = util.jsonGet(spec, section) orelse continue;
        if (entries != .object) continue;
        const webhook = util.eql(section, "webhooks");
        for (entries.object.keys(), entries.object.values()) |path, raw| {
            const item = resolve(spec, raw, 0);
            for (methods) |method| {
                const op = util.jsonGet(item, method) orelse continue;
                if (op != .object or util.jsonBool(op, "x-excluded") orelse false) continue;
                try out.append(arena, try read(arena, item, op, if (webhook) "WEBHOOK" else try std.ascii.allocUpperString(arena, method), path));
            }
        }
    }
    return out.items;
}

fn read(arena: std.mem.Allocator, item: Value, op: Value, method: []const u8, path: []const u8) !Operation {
    const mint = util.jsonGet(op, "x-mint") orelse Value.null;
    const summary = util.jsonString(op, "summary") orelse "";
    const slug = if (summary.len > 0) try slugPart(arena, summary) else try pathSlug(arena, method, path);
    var meta: std.ArrayList(u8) = .empty;
    if (util.jsonBool(op, "x-hidden") orelse false) try meta.appendSlice(arena, "hidden: true\n");
    if (util.jsonGet(mint, "metadata")) |data| if (data == .object) {
        for (data.object.keys(), data.object.values()) |key, value| try writeMeta(&meta, arena, key, value);
    };
    const text = util.trim(util.jsonString(op, "description") orelse "");
    const cut = std.mem.find(u8, text, "\n\n") orelse text.len;
    return .{
        .method = method,
        .path = path,
        .title = if (summary.len > 0) summary else try sentence(arena, slug),
        .description = try std.mem.replaceOwned(u8, arena, text[0..cut], "\n", " "),
        .details = util.trim(text[cut..]),
        .tag = firstTag(op) orelse "",
        .slug = slug,
        .id_slug = if (util.jsonString(op, "operationId")) |id| try kebab(arena, id) else slug,
        .href = util.jsonString(mint, "href"),
        .content = util.jsonString(mint, "content") orelse "",
        .meta = meta.items,
        .deprecated = util.jsonBool(op, "deprecated") orelse false,
        .item = item,
        .value = op,
    };
}

fn writeMeta(out: *std.ArrayList(u8), arena: std.mem.Allocator, key: []const u8, value: Value) !void {
    if (util.eql(key, "openapi")) return;
    const name = try std.fmt.allocPrint(arena, "\"{s}\": ", .{key});
    switch (value) {
        .string => |s| try out.print(arena, "{s}\"{s}\"\n", .{ name, try std.mem.replaceOwned(u8, arena, s, "\n", " ") }),
        .bool => |b| try out.print(arena, "{s}{}\n", .{ name, b }),
        .integer => |n| try out.print(arena, "{s}{d}\n", .{ name, n }),
        .float => |n| try out.print(arena, "{s}{d}\n", .{ name, n }),
        .array => |list| {
            try out.print(arena, "{s}[", .{name});
            for (list.items, 0..) |item, i| if (item == .string) try out.print(arena, "{s}\"{s}\"", .{ if (i > 0) ", " else "", item.string });
            try out.appendSlice(arena, "]\n");
        },
        else => {},
    }
}

/// Spaces become hyphens. The other marks removed here would end a path.
pub fn slugPart(arena: std.mem.Allocator, text: []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    for (util.trim(text)) |c| {
        if (c == ' ' or c == '\n' or c == '\t') try out.append(arena, '-') else if (std.mem.findScalar(u8, "{}(),.'/?#%\"<>\\`", c) == null) try out.append(arena, std.ascii.toLower(c));
    }
    return out.items;
}

/// `GET /users/{id}/posts` is `get-users-posts`.
fn pathSlug(arena: std.mem.Allocator, method: []const u8, path: []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    try out.appendSlice(arena, try std.ascii.allocLowerString(arena, method));
    var parts = std.mem.tokenizeScalar(u8, path, '/');
    while (parts.next()) |part| if (part[0] != '{') try out.print(arena, "-{s}", .{try slugPart(arena, part)});
    return out.items;
}

/// `getActions` and `get_actions` are `get-actions`.
fn kebab(arena: std.mem.Allocator, id: []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    for (id, 0..) |c, i| {
        if (std.ascii.isAlphanumeric(c)) {
            const word = std.ascii.isUpper(c) and i > 0 and (std.ascii.isLower(id[i - 1]) or std.ascii.isDigit(id[i - 1]) or
                (std.ascii.isUpper(id[i - 1]) and i + 1 < id.len and std.ascii.isLower(id[i + 1])));
            if (word) try out.append(arena, '-');
            try out.append(arena, std.ascii.toLower(c));
        } else if ((c == '_' or c == '-' or c == ' ') and out.items.len > 0 and out.getLast() != '-') try out.append(arena, '-');
    }
    return out.items;
}

fn sentence(arena: std.mem.Allocator, slug: []const u8) ![]const u8 {
    const out = try arena.dupe(u8, slug);
    std.mem.replaceScalar(u8, out, '-', ' ');
    if (out.len > 0) out[0] = std.ascii.toUpper(out[0]);
    return out;
}

/// The sidebar label of a tag.
pub fn tagLabel(spec: Value, tag: []const u8) []const u8 {
    for (util.jsonArray(util.jsonGet(spec, "tags") orelse return tag) orelse return tag) |entry| {
        if (!util.eql(util.jsonString(entry, "name") orelse continue, tag)) continue;
        return util.jsonString(entry, "x-group") orelse util.jsonString(entry, "x-displayName") orelse util.jsonString(entry, "summary") orelse tag;
    }
    return tag;
}

/// A trailing slash makes no difference.
pub fn find(ops: []const Operation, method: []const u8, path: []const u8) ?*const Operation {
    for (ops) |*op| if (util.eql(op.method, method) and util.eql(trimSlash(op.path), trimSlash(path))) return op;
    return null;
}

fn trimSlash(path: []const u8) []const u8 {
    return if (path.len > 1) std.mem.trimEnd(u8, path, "/") else path;
}

pub const Rendered = struct {
    /// Method and path; text of the author goes below it.
    head: []const u8 = "",
    body: []const u8,
    /// Examples for the right-hand column. Version 1 keeps them in `body`.
    rail: []const u8 = "",
    /// For search.
    plain: []const u8,
};

pub fn render(arena: std.mem.Allocator, spec: Value, op: Operation, options: Options) !Rendered {
    var plain: std.ArrayList(u8) = .empty;
    try plain.print(arena, "{s} {s} {s} {s}", .{ op.method, op.path, op.description, op.details });
    for (try mergedParams(arena, spec, op.item, op.value)) |param| try plain.print(arena, " {s} {s}", .{ param.name, param.description });
    var settled = options;
    // Without a server there is nothing to send to.
    if (settled.display == .interactive and (op.isWebhook() or (try serverUrl(arena, spec, op)).len == 0)) settled.display = .simple;
    const doc = Doc{ .spec = spec, .options = settled };
    if (options.theme_version == 1) return .{ .body = try renderOperation(arena, doc, op), .plain = plain.items };
    var out = try renderV2(arena, doc, op);
    out.plain = plain.items;
    return out;
}

/// The part of the file an operation needs, for its Markdown page.
pub fn slice(arena: std.mem.Allocator, spec: Value, op: Operation) ![]const u8 {
    var used: std.json.ObjectMap = .empty;
    try gather(arena, spec, op.item, op.value, &used, 0);
    const rules = util.jsonGet(op.value, "security") orelse util.jsonGet(spec, "security");
    if (rules) |list| for (util.jsonArray(list) orelse &.{}) |rule| if (rule == .object) for (rule.object.keys()) |name| {
        const schemes = util.jsonGet(util.jsonGet(spec, "components") orelse break, "securitySchemes") orelse break;
        try addComponent(arena, &used, "securitySchemes", name, util.jsonGet(schemes, name) orelse continue);
    };
    var out: std.json.ObjectMap = .empty;
    for ([_][]const u8{ "openapi", "info", "servers", "security" }) |key| if (util.jsonGet(spec, key)) |value| try out.put(arena, key, value);
    var item: std.json.ObjectMap = .empty;
    if (util.jsonGet(op.item, "parameters")) |shared| try item.put(arena, "parameters", shared);
    try item.put(arena, if (op.isWebhook()) "post" else try std.ascii.allocLowerString(arena, op.method), op.value);
    var paths: std.json.ObjectMap = .empty;
    try paths.put(arena, op.path, .{ .object = item });
    try out.put(arena, if (op.isWebhook()) "webhooks" else "paths", .{ .object = paths });
    if (used.count() > 0) try out.put(arena, "components", .{ .object = used });
    return std.json.Stringify.valueAlloc(arena, Value{ .object = out }, .{ .whitespace = .indent_2 });
}

fn gather(arena: std.mem.Allocator, spec: Value, item: Value, op: Value, used: *std.json.ObjectMap, depth: usize) !void {
    if (util.jsonGet(item, "parameters")) |shared| try gatherRefs(arena, spec, shared, used, depth);
    try gatherRefs(arena, spec, op, used, depth);
}

fn gatherRefs(arena: std.mem.Allocator, spec: Value, value: Value, used: *std.json.ObjectMap, depth: usize) error{OutOfMemory}!void {
    if (depth > 200) return;
    switch (value) {
        .array => |list| for (list.items) |item| try gatherRefs(arena, spec, item, used, depth + 1),
        .object => |map| {
            if (util.jsonString(value, "$ref")) |ref| if (util.starts(ref, "#/components/")) {
                var parts = std.mem.splitScalar(u8, ref["#/components/".len..], '/');
                const kind = parts.next() orelse return;
                const name = parts.next() orelse return;
                const known = if (used.get(kind)) |group| group.object.contains(name) else false;
                const target = util.jsonGet(util.jsonGet(util.jsonGet(spec, "components") orelse return, kind) orelse return, name) orelse return;
                if (known) return;
                try addComponent(arena, used, kind, name, target);
                try gatherRefs(arena, spec, target, used, depth + 1);
            };
            for (map.values()) |child| try gatherRefs(arena, spec, child, used, depth + 1);
        },
        else => {},
    }
}

fn addComponent(arena: std.mem.Allocator, used: *std.json.ObjectMap, kind: []const u8, name: []const u8, value: Value) !void {
    const group = try used.getOrPut(arena, kind);
    if (!group.found_existing) group.value_ptr.* = .{ .object = .empty };
    try group.value_ptr.object.put(arena, name, value);
}

fn firstTag(op: std.json.Value) ?[]const u8 {
    const tags = util.jsonArray(util.jsonGet(op, "tags") orelse return null) orelse return null;
    if (tags.len == 0 or tags[0] != .string) return null;
    return tags[0].string;
}

/// The nearest `servers` list wins; variables take their defaults.
fn serverUrl(arena: std.mem.Allocator, spec: Value, op: Operation) ![]const u8 {
    for ([_]Value{ op.value, op.item, spec }) |level| {
        const servers = util.jsonArray(util.jsonGet(level, "servers") orelse continue) orelse continue;
        if (servers.len == 0) continue;
        var url = util.jsonString(servers[0], "url") orelse return "";
        if (util.jsonGet(servers[0], "variables")) |variables| if (variables == .object) {
            for (variables.object.keys(), variables.object.values()) |name, value| {
                const default = util.jsonString(value, "default") orelse continue;
                url = try std.mem.replaceOwned(u8, arena, url, try std.fmt.allocPrint(arena, "{{{s}}}", .{name}), default);
            }
        };
        return url;
    }
    return "";
}

fn renderOperation(arena: std.mem.Allocator, doc: Doc, operation: Operation) ![]u8 {
    const spec = doc.spec;
    const op = operation.value;
    const method = operation.method;
    const path = operation.path;
    const description = util.jsonString(op, "description") orelse "";
    const server = try serverUrl(arena, spec, operation);
    var html: std.ArrayList(u8) = .empty;
    const method_class = std.ascii.lowerString(try arena.alloc(u8, method.len), method);
    try html.print(arena, "<div class=\"api\"><div class=\"api-main\"><header class=\"api-head\"><span class=\"method method-{s}\">{s}</span><code class=\"api-path\">", .{ method_class, method });
    try util.appendEscaped(&html, arena, path);
    try html.appendSlice(arena, "</code></header><h1>");
    try util.appendEscaped(&html, arena, operation.title);
    try html.appendSlice(arena, "</h1>\n");
    if (description.len > 0) {
        const text = try markdown.render(arena, description, .{});
        try html.appendSlice(arena, text.html);
    }

    const params = try mergedParams(arena, spec, operation.item, op);
    if (params.len > 0) {
        try html.appendSlice(arena, "<h2 id=\"parameters\">Parameters</h2>\n");
        for (params) |param| try writeParam(&html, arena, spec, param);
    }

    if (util.jsonGet(op, "requestBody")) |body| {
        const resolved = resolve(spec, body, 0);
        try html.appendSlice(arena, "<h2 id=\"request-body\">Request body</h2>\n");
        if (util.jsonString(resolved, "description")) |desc| {
            const text = try markdown.render(arena, desc, .{});
            try html.appendSlice(arena, text.html);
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
    if (doc.options.display == .interactive) try writePlayground(&html, arena, method, path, server, params, if (util.jsonGet(op, "requestBody")) |b| jsonContent(resolve(spec, b, 0)) else null, spec);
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
    /// The parameter object, for its extensions.
    raw: Value = .null,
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
        const read_param = Param{
            .name = name,
            .where = where,
            .required = util.jsonBool(param, "required") orelse util.eql(where, "path"),
            .description = util.jsonString(param, "description") orelse "",
            .schema = util.jsonGet(param, "schema") orelse mediaOf(param).schema,
            .deprecated = util.jsonBool(param, "deprecated") orelse false,
            .raw = param,
        };
        // One on the operation replaces the same one on the path.
        for (out.items) |*existing| {
            if (!util.eql(existing.name, name) or !util.eql(existing.where, where)) continue;
            existing.* = read_param;
            break;
        } else try out.append(arena, read_param);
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

const Media = struct {
    name: []const u8 = "",
    schema: ?Value = null,
    /// `example`, else the first of `examples`.
    example: ?Value = null,
    examples: ?Value = null,
};

/// The JSON body of a request or response, else the first one there is.
fn mediaOf(value: Value) Media {
    const content = util.jsonGet(value, "content") orelse return .{};
    if (content != .object or content.object.count() == 0) return .{};
    const names = content.object.keys();
    const pick = for (names, 0..) |name, i| {
        const kind = std.mem.sliceTo(name, ';');
        if (util.eql(kind, "application/json") or util.ends(kind, "+json")) break i;
    } else 0;
    const media = content.object.values()[pick];
    var out = Media{ .name = names[pick], .schema = util.jsonGet(media, "schema"), .example = util.jsonGet(media, "example") };
    if (util.jsonGet(media, "examples")) |examples| if (examples == .object and examples.object.count() > 0) {
        out.examples = examples;
        if (out.example == null) out.example = util.jsonGet(examples.object.values()[0], "value");
    };
    return out;
}

fn jsonContent(value: Value) ?Value {
    return mediaOf(value).schema;
}

fn typeName(schema: Value) []const u8 {
    if (util.jsonString(schema, "type")) |t| return t;
    // 3.1: `["string", "null"]`.
    if (util.jsonArray(util.jsonGet(schema, "type") orelse .null)) |list| for (list) |item| {
        if (item == .string and !util.eql(item.string, "null")) return item.string;
    };
    if (util.jsonGet(schema, "enum") != null) return "enum";
    if (util.jsonGet(schema, "properties") != null or util.jsonGet(schema, "allOf") != null) return "object";
    if (util.jsonGet(schema, "anyOf") != null or util.jsonGet(schema, "oneOf") != null) return "one of";
    return "any";
}

fn resolve(spec: Value, value: Value, depth: usize) Value {
    if (depth > 8 or value != .object) return value;
    const ref = util.jsonString(value, "$ref") orelse return value;
    if (!util.starts(ref, "#/")) return value;
    var cursor = spec;
    var it = std.mem.splitScalar(u8, ref[2..], '/');
    while (it.next()) |part| cursor = pointed(cursor, part) orelse return value;
    return resolve(spec, cursor, depth + 1);
}

/// JSON pointers write `~` as `~0` and `/` as `~1`.
fn pointed(value: Value, part: []const u8) ?Value {
    if (std.mem.findScalar(u8, part, '~') == null) return util.jsonGet(value, part);
    if (value != .object) return null;
    for (value.object.keys(), value.object.values()) |key, child| {
        var i: usize = 0;
        const same = for (key) |c| {
            const coded: []const u8 = switch (c) {
                '~' => "~0",
                '/' => "~1",
                else => &.{c},
            };
            if (!util.starts(part[@min(i, part.len)..], coded)) break false;
            i += coded.len;
        } else i == part.len;
        if (same) return child;
    }
    return null;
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
    if (body_schema) |schema| try writeExample(&example, arena, spec, schema, 0, false);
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

fn writeExample(buf: *std.ArrayList(u8), arena: std.mem.Allocator, spec: Value, schema_in: Value, depth: usize, required_only: bool) error{OutOfMemory}!void {
    if (depth > 5) return buf.appendSlice(arena, "null");
    const schema = resolve(spec, schema_in, 0);
    for ([_][]const u8{ "example", "const", "default" }) |key| if (util.jsonGet(schema, key)) |value| return writeRawJson(buf, arena, value);
    for ([_][]const u8{ "examples", "enum" }) |key| if (util.jsonArray(util.jsonGet(schema, key) orelse .null)) |choices| {
        if (choices.len > 0) return writeRawJson(buf, arena, choices[0]);
    };
    for ([_][]const u8{ "oneOf", "anyOf" }) |key| if (util.jsonArray(util.jsonGet(schema, key) orelse .null)) |choices| {
        if (choices.len > 0) return writeExample(buf, arena, spec, choices[0], depth + 1, required_only);
    };
    const kind = typeName(schema);
    if (util.eql(kind, "object")) {
        var props: std.ArrayList(Prop) = .empty;
        try propsOf(arena, spec, schema, &props, 0);
        try buf.append(arena, '{');
        var first = true;
        for (props.items) |prop| {
            if (required_only and !prop.required) continue;
            if (!first) try buf.append(arena, ',');
            first = false;
            try writeRawJson(buf, arena, .{ .string = prop.name });
            try buf.append(arena, ':');
            try writeExample(buf, arena, spec, prop.schema, depth + 1, required_only);
        }
        return buf.append(arena, '}');
    }
    if (util.eql(kind, "array")) {
        try buf.append(arena, '[');
        if (util.jsonGet(schema, "items")) |items| try writeExample(buf, arena, spec, items, depth + 1, required_only);
        return buf.append(arena, ']');
    }
    if (util.eql(kind, "integer") or util.eql(kind, "number")) return buf.appendSlice(arena, "1");
    if (util.eql(kind, "boolean")) return buf.appendSlice(arena, "true");
    if (util.eql(kind, "null")) return buf.appendSlice(arena, "null");
    const format = util.jsonString(schema, "format") orelse "";
    const formats = [_][2][]const u8{ .{ "email", "dev@example.com" }, .{ "date-time", "2026-01-01T00:00:00Z" }, .{ "date", "2026-01-01" }, .{ "uuid", "3c90c3cc-0d44-4b50-8888-8dd25736052a" }, .{ "uri", "https://example.com" } };
    for (formats) |known| if (util.eql(format, known[0])) return buf.print(arena, "\"{s}\"", .{known[1]});
    try buf.appendSlice(arena, "\"string\"");
}

fn writeRawJson(buf: *std.ArrayList(u8), arena: std.mem.Allocator, value: Value) error{OutOfMemory}!void {
    try buf.appendSlice(arena, try std.json.Stringify.valueAlloc(arena, value, .{}));
}

/// The example of the file, else one made from the schema.
fn bodyExample(arena: std.mem.Allocator, doc: Doc, media: Media, required_only: bool) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    if (media.example) |example| {
        try writeRawJson(&out, arena, example);
    } else if (media.schema) |schema| try writeExample(&out, arena, doc.spec, schema, 0, required_only);
    return out.items;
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
        try writeExample(&example, arena, spec, schema, 0, false);
        try html.appendSlice(arena, "<label>Body <textarea name=\"body\">");
        try util.appendEscaped(html, arena, example.items);
        try html.appendSlice(arena, "</textarea></label>");
    }
    try html.appendSlice(arena, "<button type=\"submit\">Send request</button><pre class=\"play-out\">The response will appear here.</pre></form>\n");
}

// Version 2 pages: the reference is ordinary page content and the examples sit
// in the right-hand column.

fn renderV2(arena: std.mem.Allocator, doc: Doc, operation: Operation) !Rendered {
    const spec = doc.spec;
    const op = operation.value;
    const interactive = doc.options.display == .interactive;
    var html: std.ArrayList(u8) = .empty;
    var head: std.ArrayList(u8) = .empty;
    const params = try mergedParams(arena, spec, operation.item, op);
    const auth = try authFields(arena, spec, op);
    const server = try serverUrl(arena, spec, operation);
    const body: ?Value = if (util.jsonGet(op, "requestBody")) |b| resolve(spec, b, 0) else null;
    const media: Media = if (body) |b| mediaOf(b) else .{};

    try writeEndpoint(&head, arena, operation.method, operation.path, interactive);

    if (auth.len > 0) {
        try openSection(&html, arena, "authorizations", "Authorizations", null);
        for (auth) |param| try writeField(&html, arena, doc, param, param.where, 0);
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
            try writeField(&html, arena, doc, param, "", 0);
        };
        if (open) try html.appendSlice(arena, "</section>\n");
    }
    if (body) |b| {
        try openSection(&html, arena, "body", "Body", if (media.name.len > 0) media.name else null);
        try writeNote(&html, arena, util.jsonString(b, "description"));
        if (media.schema) |schema| try writeProps(&html, arena, doc, schema, 0);
        try html.appendSlice(arena, "</section>\n");
    }

    var rail: std.ArrayList(u8) = .empty;
    const samples = if (operation.isWebhook()) try payloadFence(arena, doc, media) else try sampleFences(arena, doc, operation, server, params, auth, media);
    if (samples.len > 0) {
        try rail.appendSlice(arena, "<div class=\"example\" data-component-item=\"api-examples\" data-example=\"request\">\n");
        try rail.appendSlice(arena, (try markdown.render(arena, samples, .{ .id_prefix = "req-" })).html);
        try rail.appendSlice(arena, "</div>\n");
    }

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
            const reply = mediaOf(response);
            if (reply.schema) |schema| try writeProps(&html, arena, doc, schema, 0);
            if (reply.examples) |named| {
                for (named.object.keys(), named.object.values()) |name, entry| {
                    const example = resolve(spec, entry, 0);
                    var compact: std.ArrayList(u8) = .empty;
                    try writeRawJson(&compact, arena, util.jsonGet(example, "value") orelse continue);
                    const label = if (named.object.count() == 1) code else try std.fmt.allocPrint(arena, "{s} {s}", .{ code, util.jsonString(example, "summary") orelse name });
                    try examples.print(arena, "````json title=\"{s}\"\n{s}\n````\n", .{ try fenceTitle(arena, label), try prettyJson(arena, compact.items) });
                }
            } else if (reply.schema != null or reply.example != null) {
                try examples.print(arena, "````json {s}\n{s}\n````\n", .{ code, try prettyJson(arena, try bodyExample(arena, doc, reply, false)) });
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
    if (interactive) try writeDialog(&html, arena, doc, operation, server, params, auth, media);
    return .{ .head = head.items, .body = html.items, .rail = rail.items, .plain = "" };
}

pub fn writeEndpoint(html: *std.ArrayList(u8), arena: std.mem.Allocator, method: []const u8, path: []const u8, button: bool) !void {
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

/// Security schemes of the operation, or of the document, as header-like fields.
fn authFields(arena: std.mem.Allocator, spec: std.json.Value, op: std.json.Value) ![]Param {
    const rules = util.jsonArray(util.jsonGet(op, "security") orelse util.jsonGet(spec, "security") orelse return &.{}) orelse return &.{};
    const schemes = util.jsonGet(util.jsonGet(spec, "components") orelse return &.{}, "securitySchemes") orelse return &.{};
    var out: std.ArrayList(Param) = .empty;
    // The first rule is the default way in; the others are alternatives.
    if (rules.len == 0 or rules[0] != .object) return &.{};
    for (rules[0].object.keys()) |name| {
        const scheme = resolve(spec, util.jsonGet(schemes, name) orelse continue, 0);
        const kind = util.jsonString(scheme, "type") orelse "";
        const api_key = util.eql(kind, "apiKey");
        const basic = util.eqlIgnore(util.jsonString(scheme, "scheme") orelse "", "basic");
        const fallback: []const u8 = if (api_key) "" else if (basic) "Basic authentication header of the form `Basic <encoded-value>`." else "Bearer authentication header of the form `Bearer <token>`.";
        try out.append(arena, .{
            .name = if (api_key) util.jsonString(scheme, "name") orelse name else "Authorization",
            .where = if (api_key) util.jsonString(scheme, "in") orelse "header" else "header",
            .required = true,
            .description = util.jsonString(scheme, "description") orelse fallback,
            .schema = null,
            .raw = scheme,
        });
    }
    return out.items;
}

/// `integer<int64>`, `string[]`, `enum<string>`, `object`.
fn typeLabel(arena: std.mem.Allocator, spec: std.json.Value, schema: std.json.Value) ![]const u8 {
    const kind = typeName(schema);
    if (util.jsonArray(util.jsonGet(schema, "type") orelse .null)) |list| if (list.len > 1) {
        var out: std.ArrayList(u8) = .empty;
        for (list) |item| if (item == .string) try out.print(arena, "{s}{s}", .{ if (out.items.len > 0) " | " else "", item.string });
        return out.items;
    };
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

fn writeProps(html: *std.ArrayList(u8), arena: std.mem.Allocator, doc: Doc, schema_in: Value, depth: usize) error{OutOfMemory}!void {
    const spec = doc.spec;
    if (depth > 6) return;
    const schema = resolve(spec, schema_in, 0);
    if (util.eql(typeName(schema), "array")) {
        if (util.jsonGet(schema, "items")) |items| try writeProps(html, arena, doc, items, depth + 1);
        return;
    }
    var props: std.ArrayList(Prop) = .empty;
    try propsOf(arena, spec, schema, &props, 0);
    for (props.items) |prop| {
        const value = resolve(spec, prop.schema, 0);
        try writeField(html, arena, doc, .{
            .name = prop.name,
            .where = "",
            .required = prop.required,
            .deprecated = util.jsonBool(value, "deprecated") orelse false,
            .description = util.jsonString(value, "description") orelse "",
            .schema = value,
        }, "", depth);
    }
    const choices = util.jsonGet(schema, "oneOf") orelse util.jsonGet(schema, "anyOf") orelse return;
    for (util.jsonArray(choices) orelse &.{}, 1..) |choice, n| {
        const option = resolve(spec, choice, 0);
        const label = util.jsonString(option, "title") orelse try std.fmt.allocPrint(arena, "Option {d}", .{n});
        try openExpandable(html, arena, label, n == 1);
        try writeProps(html, arena, doc, option, depth + 1);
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

fn writeField(html: *std.ArrayList(u8), arena: std.mem.Allocator, doc: Doc, param: Param, where: []const u8, depth: usize) error{OutOfMemory}!void {
    const spec = doc.spec;
    const description = param.description;
    const schema: ?Value = if (param.schema) |s| resolve(spec, s, 0) else null;
    var default: std.ArrayList(u8) = .empty;
    if (schema) |s| if (util.jsonGet(s, "default")) |value| try writeRawJson(&default, arena, value);
    try html.appendSlice(arena, "<div class=\"field\" data-component-item=\"api-field\">");
    var before: std.ArrayList([]const u8) = .empty;
    var after: std.ArrayList([]const u8) = .empty;
    if (schema) |s| {
        if (util.jsonBool(s, "readOnly") orelse false) try after.append(arena, "read-only");
        if (util.jsonBool(s, "writeOnly") orelse false) try after.append(arena, "write-only");
    }
    for (doc.options.post) |key| {
        const value = util.jsonGet(param.raw, key) orelse util.jsonGet(schema orelse .null, key) orelse continue;
        if (value == .array) {
            for (value.array.items) |item| if (item != .bool) if (try pillText(arena, key, item)) |text| try after.append(arena, text);
        } else if (try pillText(arena, key, value)) |text| try after.append(arena, text);
    }
    for ([_]Value{ param.raw, schema orelse .null }) |holder| {
        const mint = util.jsonGet(holder, "x-mint") orelse continue;
        for (util.jsonArray(util.jsonGet(mint, "pre") orelse .null) orelse &.{}) |pill| if (pill == .string) try before.append(arena, pill.string);
        for (util.jsonArray(util.jsonGet(mint, "post") orelse .null) orelse &.{}) |pill| if (pill == .string) try after.append(arena, pill.string);
    }
    try markdown.writeFieldHead(html, arena, .{
        .name = param.name,
        .type = if (schema) |s| try typeLabel(arena, spec, s) else "string",
        .location = where,
        .required = param.required,
        .deprecated = param.deprecated,
        .before = before.items,
        .after = after.items,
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
            try writeProps(&body, arena, doc, inner, depth + 1);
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

/// What `api.params.post` shows for a value: nothing for false, null, "" and objects.
fn pillText(arena: std.mem.Allocator, key: []const u8, value: Value) !?[]const u8 {
    return switch (value) {
        .string => |s| if (s.len > 0) s else null,
        .bool => |b| if (b) key else null,
        .integer => |n| try std.fmt.allocPrint(arena, "{d}", .{n}),
        .float => |n| try std.fmt.allocPrint(arena, "{d}", .{n}),
        else => null,
    };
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

fn fenceTitle(arena: std.mem.Allocator, text: []const u8) ![]const u8 {
    const out = try arena.dupe(u8, text);
    for (out) |*c| if (c.* == '"' or c.* == '\n') {
        c.* = ' ';
    };
    return out;
}

fn payloadFence(arena: std.mem.Allocator, doc: Doc, media: Media) ![]const u8 {
    const example = try bodyExample(arena, doc, media, false);
    if (example.len == 0) return "";
    return std.fmt.allocPrint(arena, "````json Payload\n{s}\n````\n", .{try prettyJson(arena, example)});
}

const Language = struct { fence: []const u8, names: []const []const u8, write: *const fn (*std.ArrayList(u8), std.mem.Allocator, Sample) error{OutOfMemory}!void };

/// Snippets that can be generated, in the order they are shown.
const languages = [_]Language{
    .{ .fence = "curl", .names = &.{ "bash", "curl", "sh", "shell" }, .write = writeCurl },
    .{ .fence = "python", .names = &.{ "python", "py" }, .write = writePython },
    .{ .fence = "javascript", .names = &.{ "javascript", "js", "node", "nodejs", "node.js" }, .write = writeJavaScript },
    .{ .fence = "php", .names = &.{"php"}, .write = writePhp },
    .{ .fence = "go", .names = &.{ "go", "golang" }, .write = writeGo },
    .{ .fence = "java", .names = &.{"java"}, .write = writeJava },
    .{ .fence = "ruby", .names = &.{ "ruby", "rb" }, .write = writeRuby },
};

fn languageOf(name: []const u8) ?Language {
    for (languages) |language| for (language.names) |known| if (util.eqlIgnore(known, name)) return language;
    return null;
}

const Header = struct { name: []const u8, value: []const u8 };
const Sample = struct {
    method: []const u8,
    url: []const u8,
    headers: []const Header,
    body: []const u8,
    kind: BodyKind,
    /// Fields of a multipart body, as `name=value`.
    parts: []const []const u8 = &.{},
};

const BodyKind = enum { json, form, multipart, binary, text };

fn bodyKind(media: Media) BodyKind {
    const name = std.mem.trimEnd(u8, std.mem.sliceTo(media.name, ';'), " ");
    if (name.len == 0 or util.eql(name, "application/json") or util.ends(name, "+json") or util.eql(name, "*/*")) return .json;
    if (util.eql(name, "application/x-www-form-urlencoded")) return .form;
    if (util.starts(name, "multipart/")) return .multipart;
    if (util.starts(name, "text/") or util.ends(name, "xml")) return .text;
    return .binary;
}

/// The fields of an example object, as `name=value`.
fn formParts(arena: std.mem.Allocator, example: []const u8, encode: bool) ![]const []const u8 {
    const value = std.json.parseFromSliceLeaky(Value, arena, example, .{}) catch return &.{};
    if (value != .object) return &.{};
    var out: std.ArrayList([]const u8) = .empty;
    for (value.object.keys(), value.object.values()) |name, field| {
        const text = if (field == .string) field.string else try std.json.Stringify.valueAlloc(arena, field, .{});
        try out.append(arena, try std.fmt.allocPrint(arena, "{s}={s}", .{ name, if (encode) try percent(arena, text) else text }));
    }
    return out.items;
}

fn percent(arena: std.mem.Allocator, text: []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    for (text) |c| {
        if (std.ascii.isAlphanumeric(c) or std.mem.findScalar(u8, "-_.~", c) != null) try out.append(arena, c) else try out.print(arena, "%{X:0>2}", .{c});
    }
    return out.items;
}

/// `x-codeSamples` first, then a generated snippet for every other language.
fn sampleFences(arena: std.mem.Allocator, doc: Doc, op: Operation, server: []const u8, params: []const Param, auth: []const Param, media: Media) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    const title = try fenceTitle(arena, op.title);
    var custom: std.ArrayList(Language) = .empty;
    const own = util.jsonGet(op.value, "x-codeSamples") orelse util.jsonGet(op.value, "x-code-samples") orelse .null;
    for (util.jsonArray(own) orelse &.{}) |entry| {
        const lang = util.jsonString(entry, "lang") orelse continue;
        const source = util.jsonString(entry, "source") orelse continue;
        const known = languageOf(lang);
        if (known) |language| try custom.append(arena, language);
        const fence = if (known) |language| language.fence else try std.ascii.allocLowerString(arena, try slugPart(arena, lang));
        try out.print(arena, "````{s} title=\"{s}\"\n{s}\n````\n", .{ fence, try fenceTitle(arena, util.jsonString(entry, "label") orelse op.title), util.trim(source) });
    }
    if (doc.options.autogenerate) {
        var wanted: std.ArrayList(Language) = .empty;
        for (doc.options.languages) |name| if (languageOf(name)) |language| try wanted.append(arena, language);
        const compact = try bodyExample(arena, doc, media, doc.options.required_only);
        var kept: std.ArrayList(Param) = .empty;
        for (params) |param| if (param.required or !doc.options.required_only) try kept.append(arena, param);
        var headers: std.ArrayList(Header) = .empty;
        for (auth) |field| {
            const basic = util.eqlIgnore(util.jsonString(field.raw, "scheme") orelse "", "basic");
            const value: []const u8 = if (util.eql(field.name, "Authorization")) (if (basic) "Basic <encoded-value>" else "Bearer <token>") else "<api-key>";
            if (util.eql(field.where, "query")) {
                try kept.append(arena, field);
            } else if (util.eql(field.where, "cookie")) {
                try headers.append(arena, .{ .name = "Cookie", .value = try std.fmt.allocPrint(arena, "{s}={s}", .{ field.name, value }) });
            } else try headers.append(arena, .{ .name = field.name, .value = value });
        }
        for (kept.items) |param| if (param.required and util.eql(param.where, "header")) {
            const value = try exampleText(arena, param.schema);
            try headers.append(arena, .{ .name = param.name, .value = if (value.len > 0) value else "<value>" });
        };
        const kind = bodyKind(media);
        // curl adds this header itself, with the boundary between the parts.
        if (compact.len > 0 and kind != .multipart) try headers.append(arena, .{ .name = "Content-Type", .value = if (media.name.len > 0 and !util.eql(media.name, "*/*")) media.name else "application/json" });
        const parsed: Value = if (kind == .text) std.json.parseFromSliceLeaky(Value, arena, compact, .{}) catch .null else .null;
        const sample = Sample{
            .method = op.method,
            .url = try sampleUrl(arena, server, op.path, kept.items),
            .headers = headers.items,
            .kind = kind,
            .parts = if (kind == .multipart) try formParts(arena, compact, false) else &.{},
            .body = if (compact.len == 0) "" else switch (kind) {
                .json => try prettyJson(arena, compact),
                .form => try std.mem.join(arena, "&", try formParts(arena, compact, true)),
                .text => if (parsed == .string) parsed.string else "<body>",
                .multipart, .binary => "",
            },
        };
        next: for (if (wanted.items.len > 0) wanted.items else &languages) |language| {
            for (custom.items) |known| if (util.eql(known.fence, language.fence)) continue :next;
            // Uploads are written very differently in each library; only curl's form is generated.
            if (compact.len > 0 and (kind == .multipart or kind == .binary) and !util.eql(language.fence, "curl")) continue;
            var code: std.ArrayList(u8) = .empty;
            try language.write(&code, arena, sample);
            try out.print(arena, "````{s} title=\"{s}\"\n{s}\n````\n", .{ language.fence, title, code.items });
        }
    }
    if (out.items.len == 0) return "";
    return std.fmt.allocPrint(arena, "<CodeGroup dropdown>\n{s}</CodeGroup>\n", .{out.items});
}

const Code = std.ArrayList(u8);
const Allocator = std.mem.Allocator;

/// `text` between single quotes of a shell.
fn shell(arena: Allocator, text: []const u8) ![]const u8 {
    return std.mem.replaceOwned(u8, arena, text, "'", "'\\''");
}

/// A double-quoted literal; JSON's rules hold in all languages used here.
fn literal(arena: Allocator, text: []const u8) ![]const u8 {
    return std.json.Stringify.valueAlloc(arena, text, .{});
}

fn writeCurl(out: *Code, arena: Allocator, sample: Sample) !void {
    try out.print(arena, "curl --request {s} \\\n  --url '{s}'", .{ sample.method, try shell(arena, sample.url) });
    for (sample.headers) |header| try out.print(arena, " \\\n  --header '{s}: {s}'", .{ header.name, try shell(arena, header.value) });
    for (sample.parts) |part| try out.print(arena, " \\\n  --form '{s}'", .{try shell(arena, part)});
    if (sample.kind == .binary) for (sample.headers) |header| if (util.eql(header.name, "Content-Type")) try out.appendSlice(arena, " \\\n  --data-binary '@file'");
    if (sample.body.len > 0) try out.print(arena, " \\\n  --data '{s}'", .{try shell(arena, sample.body)});
}

fn writePython(out: *Code, arena: Allocator, sample: Sample) !void {
    try out.print(arena, "import requests\n\nresponse = requests.request(\n    \"{s}\",\n    {s},\n", .{ sample.method, try literal(arena, sample.url) });
    if (sample.headers.len > 0) {
        try out.appendSlice(arena, "    headers={\n");
        for (sample.headers) |header| try out.print(arena, "        \"{s}\": {s},\n", .{ header.name, try literal(arena, header.value) });
        try out.appendSlice(arena, "    },\n");
    }
    // A raw string: JSON's true and null are not Python names.
    const raw = std.mem.find(u8, sample.body, "\"\"\"") == null and !util.ends(sample.body, "\"") and !util.ends(sample.body, "\\");
    if (sample.body.len > 0) try out.print(arena, "    data={s}{s}{s},\n", .{ if (raw) "r\"\"\"" else "", if (raw) sample.body else try literal(arena, sample.body), if (raw) "\"\"\"" else "" });
    try out.appendSlice(arena, ")\nprint(response.json())");
}

fn writeJavaScript(out: *Code, arena: Allocator, sample: Sample) !void {
    try out.print(arena, "const response = await fetch({s}, {{\n  method: \"{s}\",\n", .{ try literal(arena, sample.url), sample.method });
    if (sample.headers.len > 0) {
        try out.appendSlice(arena, "  headers: {\n");
        for (sample.headers) |header| try out.print(arena, "    \"{s}\": {s},\n", .{ header.name, try literal(arena, header.value) });
        try out.appendSlice(arena, "  },\n");
    }
    if (sample.body.len > 0) try out.print(arena, "  body: {s}{s}{s},\n", .{ if (sample.kind == .json) "JSON.stringify(" else "", if (sample.kind == .json) sample.body else try literal(arena, sample.body), if (sample.kind == .json) ")" else "" });
    try out.appendSlice(arena, "});\nconst data = await response.json();");
}

fn writePhp(out: *Code, arena: Allocator, sample: Sample) !void {
    try out.print(arena, "<?php\n\n$curl = curl_init();\ncurl_setopt_array($curl, [\n    CURLOPT_URL => '{s}',\n    CURLOPT_RETURNTRANSFER => true,\n    CURLOPT_CUSTOMREQUEST => '{s}',\n", .{ try phpQuote(arena, sample.url), sample.method });
    if (sample.headers.len > 0) {
        try out.appendSlice(arena, "    CURLOPT_HTTPHEADER => [\n");
        for (sample.headers) |header| try out.print(arena, "        '{s}: {s}',\n", .{ header.name, try phpQuote(arena, header.value) });
        try out.appendSlice(arena, "    ],\n");
    }
    if (sample.body.len > 0) try out.print(arena, "    CURLOPT_POSTFIELDS => '{s}',\n", .{try phpQuote(arena, sample.body)});
    try out.appendSlice(arena, "]);\n\necho curl_exec($curl);");
}

fn phpQuote(arena: Allocator, text: []const u8) ![]const u8 {
    return std.mem.replaceOwned(u8, arena, try std.mem.replaceOwned(u8, arena, text, "\\", "\\\\"), "'", "\\'");
}

fn writeGo(out: *Code, arena: Allocator, sample: Sample) !void {
    const body = sample.body.len > 0;
    try out.print(arena, "package main\n\nimport (\n\t\"fmt\"\n\t\"io\"\n\t\"net/http\"\n{s})\n\nfunc main() {{\n", .{if (body) "\t\"strings\"\n" else ""});
    if (body) {
        // Backquoted text holds anything but a backquote.
        const raw = std.mem.findScalar(u8, sample.body, '`') == null;
        try out.print(arena, "\tpayload := strings.NewReader({s}{s}{s})\n", .{ if (raw) "`" else "", if (raw) sample.body else try literal(arena, sample.body), if (raw) "`" else "" });
    }
    try out.print(arena, "\treq, err := http.NewRequest(\"{s}\", {s}, {s})\n\tif err != nil {{\n\t\tpanic(err)\n\t}}\n", .{ sample.method, try literal(arena, sample.url), if (body) "payload" else "nil" });
    for (sample.headers) |header| try out.print(arena, "\treq.Header.Add(\"{s}\", {s})\n", .{ header.name, try literal(arena, header.value) });
    try out.appendSlice(arena, "\tres, err := http.DefaultClient.Do(req)\n\tif err != nil {\n\t\tpanic(err)\n\t}\n\tdefer res.Body.Close()\n\ttext, _ := io.ReadAll(res.Body)\n\tfmt.Println(string(text))\n}");
}

fn writeJava(out: *Code, arena: Allocator, sample: Sample) !void {
    try out.print(arena, "HttpRequest request = HttpRequest.newBuilder()\n    .uri(URI.create({s}))\n", .{try literal(arena, sample.url)});
    for (sample.headers) |header| try out.print(arena, "    .header(\"{s}\", {s})\n", .{ header.name, try literal(arena, header.value) });
    if (sample.body.len > 0) {
        try out.print(arena, "    .method(\"{s}\", HttpRequest.BodyPublishers.ofString({s}))\n", .{ sample.method, try literal(arena, sample.body) });
    } else try out.print(arena, "    .method(\"{s}\", HttpRequest.BodyPublishers.noBody())\n", .{sample.method});
    try out.appendSlice(arena, "    .build();\nHttpResponse<String> response = HttpClient.newHttpClient()\n    .send(request, HttpResponse.BodyHandlers.ofString());\nSystem.out.println(response.body());");
}

fn writeRuby(out: *Code, arena: Allocator, sample: Sample) !void {
    const verb = try std.ascii.allocLowerString(arena, sample.method);
    if (verb.len > 0) verb[0] = std.ascii.toUpper(verb[0]);
    try out.print(arena, "require \"net/http\"\n\nuri = URI({s})\nrequest = Net::HTTP::{s}.new(uri)\n", .{ try literal(arena, sample.url), verb });
    for (sample.headers) |header| try out.print(arena, "request[\"{s}\"] = {s}\n", .{ header.name, try literal(arena, header.value) });
    // The quoted marker turns interpolation off.
    if (sample.body.len > 0) try out.print(arena, "request.body = <<~'JSON'\n{s}\nJSON\n", .{sample.body});
    try out.appendSlice(arena, "\nresponse = Net::HTTP.start(uri.hostname, uri.port, use_ssl: uri.scheme == \"https\") do |http|\n  http.request(request)\nend\nputs response.body");
}

fn writeDialog(
    html: *std.ArrayList(u8),
    arena: std.mem.Allocator,
    doc: Doc,
    operation: Operation,
    server: []const u8,
    params: []const Param,
    auth: []const Param,
    media: Media,
) !void {
    const spec = doc.spec;
    const method = operation.method;
    const path = operation.path;
    try html.appendSlice(arena, "<dialog class=\"play\" data-component-item=\"api-playground\" aria-label=\"Try it\"><div class=\"play-bar\"><span>");
    try util.appendEscaped(html, arena, operation.title);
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
    const example = try bodyExample(arena, doc, media, false);
    if (example.len > 0) {
        try openPlayGroup(html, arena, "Body");
        try html.appendSlice(arena, "<label class=\"play-field is-body\"><textarea name=\"body\" aria-label=\"Request body\" spellcheck=\"false\" data-type=\"");
        try util.appendEscaped(html, arena, if (bodyKind(media) == .json) "application/json" else media.name);
        try html.appendSlice(arena, "\">");
        try util.appendEscaped(html, arena, try prettyJson(arena, example));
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
    try util.appendEscaped(html, arena, try prefill(arena, param));
    try html.appendSlice(arena, "\"></label>");
}

/// `x-default` is meant for the playground and wins over the example.
fn prefill(arena: std.mem.Allocator, param: Param) ![]const u8 {
    for ([_]Value{ param.schema orelse .null, param.raw }) |holder| {
        if (try pillText(arena, "true", util.jsonGet(holder, "x-default") orelse continue)) |text| return text;
    }
    return exampleText(arena, param.schema);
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
    const ops = try collect(arena, spec);
    try std.testing.expectEqual(@as(usize, 1), ops.len);
    try std.testing.expect(ops[0].deprecated);
    const rendered = try render(arena, spec, ops[0], .{});
    const page = .{ .html = try std.mem.concat(arena, u8, &.{ rendered.head, rendered.body }), .rail = rendered.rail };
    for ([_][]const u8{
        "Authorizations",     "X-Key",                                                "Path Parameters", "integer&lt;int64&gt;",   "object[]",         "Show 1 child",
        "enum&lt;string&gt;", "Available options: <code>on</code>, <code>off</code>", "data-try",        "<dialog class=\"play\"", "name=\"path:id\"", "name=\"header:X-Key\"",
    }) |needle| if (std.mem.find(u8, page.html, needle) == null) {
        std.debug.print("missing {s}\n", .{needle});
        return error.TestExpectedEqual;
    };
    try std.testing.expect(std.mem.find(u8, page.rail, "data-example=\"request\"") != null);
    try std.testing.expect(std.mem.find(u8, page.rail, "data-example=\"response\"") != null);
    // Punctuation inside a string is not structure.
    try std.testing.expectEqualStrings("{\n  \"a\": \"a:b,{c}\",\n  \"b\": []\n}", try prettyJson(arena, "{\"a\":\"a:b,{c}\",\"b\":[]}"));
}
