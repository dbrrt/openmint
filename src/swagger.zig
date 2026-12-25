//! Rewrites a Swagger 2.0 document as OpenAPI 3.0, so that the rest of the
//! build only knows one format.
const std = @import("std");
const util = @import("util.zig");

const Allocator = std.mem.Allocator;
const Value = std.json.Value;
const Map = std.json.ObjectMap;
const Error = Allocator.Error;

const methods = [_][]const u8{ "get", "put", "post", "delete", "options", "head", "patch" };

/// Keys of a parameter or header that belong to its schema in OpenAPI 3.
const schema_keys = [_][]const u8{
    "type",      "format",           "items",     "default",    "maximum",  "exclusiveMaximum", "minimum",
    "maxLength", "exclusiveMinimum", "minLength", "pattern",    "maxItems", "minItems",         "uniqueItems",
    "enum",      "multipleOf",       "x-default", "x-nullable",
};

pub fn isSwagger(root: Value) bool {
    const version = util.jsonGet(root, "swagger") orelse return false;
    return switch (version) {
        .string => |s| util.eql(s, "2.0"),
        // Unquoted in YAML, `2.0` is a number.
        .float => |n| n == 2,
        .integer => |n| n == 2,
        else => false,
    };
}

pub fn toOpenApi(arena: Allocator, root: Value) Error!Value {
    const self = Converter{ .arena = arena, .root = root };
    var out: Map = .empty;
    try out.put(arena, "openapi", .{ .string = "3.0.3" });
    for (root.object.keys(), root.object.values()) |key, value| {
        const kept = for ([_][]const u8{ "info", "tags", "externalDocs", "security" }) |name| {
            if (util.eql(name, key)) break true;
        } else util.starts(key, "x-");
        if (kept) try out.put(arena, key, value);
    }
    if (try self.servers(util.jsonGet(root, "schemes"))) |list| try out.put(arena, "servers", list);

    var paths: Map = .empty;
    if (object(util.jsonGet(root, "paths"))) |entries| for (entries.keys(), entries.values()) |path, item| {
        try paths.put(arena, path, if (util.starts(path, "x-")) item else try self.pathItem(item));
    };
    try out.put(arena, "paths", .{ .object = paths });
    try out.put(arena, "components", .{ .object = try self.components() });
    return .{ .object = out };
}

const Converter = struct {
    arena: Allocator,
    root: Value,

    fn servers(self: Converter, schemes: ?Value) Error!?Value {
        const base = std.mem.trimEnd(u8, util.jsonString(self.root, "basePath") orelse "", "/");
        const host = util.jsonString(self.root, "host") orelse {
            // Without a host the API is where the document is served.
            return if (base.len == 0) null else try self.serverList(base);
        };
        var scheme: []const u8 = "https";
        if (util.jsonArray(schemes orelse .null)) |list| if (list.len > 0) {
            const secure = for (list) |item| {
                if (item == .string and util.eql(item.string, "https")) break true;
            } else false;
            if (!secure and list[0] == .string) scheme = list[0].string;
        };
        return try self.serverList(try std.fmt.allocPrint(self.arena, "{s}://{s}{s}", .{ scheme, host, base }));
    }

    fn serverList(self: Converter, url: []const u8) Error!Value {
        var server: Map = .empty;
        try server.put(self.arena, "url", .{ .string = url });
        var list = std.json.Array.init(self.arena);
        try list.append(.{ .object = server });
        return .{ .array = list };
    }

    fn components(self: Converter) Error!Map {
        const arena = self.arena;
        var out: Map = .empty;
        if (object(util.jsonGet(self.root, "definitions"))) |all| {
            try out.put(arena, "schemas", .{ .object = try self.schemaMap(all) });
        }
        if (object(util.jsonGet(self.root, "parameters"))) |all| {
            var group: Map = .empty;
            // Body and form parameters are written into the operations that use them.
            for (all.keys(), all.values()) |name, value| if (!inBody(value)) try group.put(arena, name, try self.parameter(value));
            try out.put(arena, "parameters", .{ .object = group });
        }
        if (object(util.jsonGet(self.root, "responses"))) |all| {
            var group: Map = .empty;
            for (all.keys(), all.values()) |name, value| try group.put(arena, name, try self.response(value, util.jsonGet(self.root, "produces")));
            try out.put(arena, "responses", .{ .object = group });
        }
        if (object(util.jsonGet(self.root, "securityDefinitions"))) |all| {
            var group: Map = .empty;
            for (all.keys(), all.values()) |name, value| try group.put(arena, name, try self.security(value));
            try out.put(arena, "securitySchemes", .{ .object = group });
        }
        return out;
    }

    fn security(self: Converter, value: Value) Error!Value {
        const kind = util.jsonString(value, "type") orelse return value;
        var out: Map = .empty;
        if (util.jsonGet(value, "description")) |text| try out.put(self.arena, "description", text);
        if (util.eql(kind, "basic")) {
            try out.put(self.arena, "type", .{ .string = "http" });
            try out.put(self.arena, "scheme", .{ .string = "basic" });
            return .{ .object = out };
        }
        if (!util.eql(kind, "oauth2")) return value;
        try out.put(self.arena, "type", .{ .string = "oauth2" });
        var flow: Map = .empty;
        for ([_][]const u8{ "authorizationUrl", "tokenUrl", "scopes" }) |key| if (util.jsonGet(value, key)) |item| try flow.put(self.arena, key, item);
        const old = util.jsonString(value, "flow") orelse "";
        const name = if (util.eql(old, "application")) "clientCredentials" else if (util.eql(old, "accessCode")) "authorizationCode" else old;
        var flows: Map = .empty;
        try flows.put(self.arena, name, .{ .object = flow });
        try out.put(self.arena, "flows", .{ .object = flows });
        return .{ .object = out };
    }

    fn pathItem(self: Converter, item: Value) Error!Value {
        const entries = object(item) orelse return item;
        const shared = util.jsonArray(util.jsonGet(item, "parameters") orelse .null) orelse &.{};
        var out: Map = .empty;
        for (entries.keys(), entries.values()) |key, value| {
            const is_method = for (methods) |method| {
                if (util.eql(method, key)) break true;
            } else false;
            if (is_method) {
                try out.put(self.arena, key, try self.operation(value, shared));
            } else if (util.eql(key, "parameters")) {
                var list = std.json.Array.init(self.arena);
                for (shared) |param| if (!inBody(self.target(param))) try list.append(try self.parameter(param));
                try out.put(self.arena, key, .{ .array = list });
            } else try out.put(self.arena, key, value);
        }
        return .{ .object = out };
    }

    fn operation(self: Converter, op: Value, shared: []const Value) Error!Value {
        const arena = self.arena;
        const entries = object(op) orelse return op;
        const own = util.jsonArray(util.jsonGet(op, "parameters") orelse .null) orelse &.{};
        const produces = util.jsonGet(op, "produces") orelse util.jsonGet(self.root, "produces");
        const consumes = util.jsonGet(op, "consumes") orelse util.jsonGet(self.root, "consumes");
        var out: Map = .empty;
        for (entries.keys(), entries.values()) |key, value| {
            if (util.eql(key, "consumes") or util.eql(key, "produces")) continue;
            if (util.eql(key, "parameters")) {
                var list = std.json.Array.init(arena);
                for (own) |param| if (!inBody(self.target(param))) try list.append(try self.parameter(param));
                try out.put(arena, key, .{ .array = list });
            } else if (util.eql(key, "schemes")) {
                if (try self.servers(value)) |list| try out.put(arena, "servers", list);
            } else if (util.eql(key, "responses")) {
                const responses = object(value) orelse continue;
                var group: Map = .empty;
                for (responses.keys(), responses.values()) |code, item| {
                    try group.put(arena, code, if (util.starts(code, "x-")) item else try self.response(item, produces));
                }
                try out.put(arena, key, .{ .object = group });
            } else try out.put(arena, key, value);
        }
        if (try self.requestBody(own, consumes) orelse try self.requestBody(shared, consumes)) |body| try out.put(arena, "requestBody", body);
        return .{ .object = out };
    }

    /// The `body` parameter, or all `formData` parameters as one object.
    fn requestBody(self: Converter, params: []const Value, consumes: ?Value) Error!?Value {
        const arena = self.arena;
        var out: Map = .empty;
        var properties: Map = .empty;
        var required = std.json.Array.init(arena);
        var has_file = false;
        for (params) |raw| {
            const param = self.target(raw);
            const where = util.jsonString(param, "in") orelse continue;
            if (util.eql(where, "body")) {
                if (util.jsonGet(param, "description")) |text| try out.put(arena, "description", text);
                if (util.jsonGet(param, "required")) |value| try out.put(arena, "required", value);
                const shape = try self.schema(util.jsonGet(param, "schema") orelse .{ .object = .empty });
                try out.put(arena, "content", try self.content(shape, consumes, "application/json", util.jsonGet(param, "x-example")));
                return .{ .object = out };
            }
            if (!util.eql(where, "formData")) continue;
            const name = util.jsonString(param, "name") orelse continue;
            if (util.eql(util.jsonString(param, "type") orelse "", "file")) has_file = true;
            var field = (try self.valueSchema(param)).object;
            for ([_][]const u8{ "description", "x-example" }) |key| if (util.jsonGet(param, key)) |value| {
                try field.put(arena, if (util.eql(key, "x-example")) "example" else key, value);
            };
            try properties.put(arena, name, .{ .object = field });
            if (util.jsonBool(param, "required") orelse false) try required.append(.{ .string = name });
        }
        if (properties.count() == 0) return null;
        var form: Map = .empty;
        try form.put(arena, "type", .{ .string = "object" });
        try form.put(arena, "properties", .{ .object = properties });
        if (required.items.len > 0) {
            try form.put(arena, "required", .{ .array = required });
            try out.put(arena, "required", .{ .bool = true });
        }
        const fallback = if (has_file) "multipart/form-data" else "application/x-www-form-urlencoded";
        // A file cannot be sent any other way, whatever `consumes` says.
        try out.put(arena, "content", try self.content(.{ .object = form }, if (has_file) null else consumes, fallback, null));
        return .{ .object = out };
    }

    /// One entry per media type, all with the same schema.
    fn content(self: Converter, shape: ?Value, types: ?Value, fallback: []const u8, example: ?Value) Error!Value {
        var media: Map = .empty;
        if (shape) |value| try media.put(self.arena, "schema", value);
        if (example) |value| try media.put(self.arena, "example", value);
        var out: Map = .empty;
        for (util.jsonArray(types orelse .null) orelse &.{}) |name| if (name == .string) try out.put(self.arena, name.string, .{ .object = media });
        if (out.count() == 0) try out.put(self.arena, fallback, .{ .object = media });
        return .{ .object = out };
    }

    fn parameter(self: Converter, value: Value) Error!Value {
        const arena = self.arena;
        if (util.jsonGet(value, "$ref") != null) return self.reference(value);
        const entries = object(value) orelse return value;
        var out: Map = .empty;
        for (entries.keys(), entries.values()) |key, item| {
            if (isSchemaKey(key) or util.eql(key, "collectionFormat")) continue;
            try out.put(arena, if (util.eql(key, "x-example")) "example" else key, item);
        }
        try out.put(arena, "schema", try self.valueSchema(value));
        if (util.jsonString(value, "collectionFormat")) |format| {
            const query = util.eql(util.jsonString(value, "in") orelse "", "query");
            if (util.eql(format, "multi")) {
                try out.put(arena, "explode", .{ .bool = true });
            } else if (query) {
                const style: []const u8 = if (util.eql(format, "ssv")) "spaceDelimited" else if (util.eql(format, "pipes")) "pipeDelimited" else "form";
                try out.put(arena, "style", .{ .string = style });
                try out.put(arena, "explode", .{ .bool = false });
            }
        }
        return .{ .object = out };
    }

    /// The type keys that Swagger writes next to `name` and `in`.
    fn valueSchema(self: Converter, value: Value) Error!Value {
        const entries = object(value) orelse return .{ .object = .empty };
        var out: Map = .empty;
        for (entries.keys(), entries.values()) |key, item| if (isSchemaKey(key)) try out.put(self.arena, key, item);
        return self.schema(.{ .object = out });
    }

    fn response(self: Converter, value: Value, produces: ?Value) Error!Value {
        const arena = self.arena;
        if (util.jsonGet(value, "$ref") != null) return self.reference(value);
        const entries = object(value) orelse return value;
        var out: Map = .empty;
        for (entries.keys(), entries.values()) |key, item| {
            if (util.eql(key, "schema") or util.eql(key, "examples")) continue;
            if (!util.eql(key, "headers")) {
                try out.put(arena, key, item);
                continue;
            }
            const headers = object(item) orelse continue;
            var group: Map = .empty;
            for (headers.keys(), headers.values()) |name, header| {
                var made: Map = .empty;
                if (util.jsonGet(header, "description")) |text| try made.put(arena, "description", text);
                try made.put(arena, "schema", try self.valueSchema(header));
                try group.put(arena, name, .{ .object = made });
            }
            try out.put(arena, key, .{ .object = group });
        }
        const shape: ?Value = if (util.jsonGet(value, "schema")) |raw| try self.schema(raw) else null;
        const examples = object(util.jsonGet(value, "examples"));
        if (shape == null and examples == null) return .{ .object = out };
        var bodies: Map = if (shape != null) (try self.content(shape, produces, "application/json", null)).object else .empty;
        // Examples are listed by media type.
        if (examples) |all| for (all.keys(), all.values()) |name, example| {
            var media: Map = .empty;
            if (shape) |item| try media.put(arena, "schema", item);
            try media.put(arena, "example", example);
            try bodies.put(arena, name, .{ .object = media });
        };
        try out.put(arena, "content", .{ .object = bodies });
        return .{ .object = out };
    }

    fn schemaMap(self: Converter, all: Map) Error!Map {
        var out: Map = .empty;
        for (all.keys(), all.values()) |name, value| try out.put(self.arena, name, try self.schema(value));
        return out;
    }

    fn schema(self: Converter, value: Value) Error!Value {
        const arena = self.arena;
        const entries = object(value) orelse return value;
        var out: Map = .empty;
        for (entries.keys(), entries.values()) |key, item| {
            if (util.eql(key, "$ref") and item == .string) {
                try out.put(arena, key, .{ .string = try self.pointer(item.string) });
            } else if (util.eql(key, "properties") and item == .object) {
                try out.put(arena, key, .{ .object = try self.schemaMap(item.object) });
            } else if (util.eql(key, "items") or util.eql(key, "additionalProperties")) {
                try out.put(arena, key, try self.schema(item));
            } else if (util.eql(key, "allOf") and item == .array) {
                var list = std.json.Array.init(arena);
                for (item.array.items) |part| try list.append(try self.schema(part));
                try out.put(arena, key, .{ .array = list });
            } else if (util.eql(key, "discriminator") and item == .string) {
                var named: Map = .empty;
                try named.put(arena, "propertyName", item);
                try out.put(arena, key, .{ .object = named });
            } else if (util.eql(key, "x-nullable")) {
                try out.put(arena, "nullable", item);
            } else if (util.eql(key, "type") and item == .string and util.eql(item.string, "file")) {
                try out.put(arena, "type", .{ .string = "string" });
                try out.put(arena, "format", .{ .string = "binary" });
            } else try out.put(arena, key, item);
        }
        return .{ .object = out };
    }

    fn reference(self: Converter, value: Value) Error!Value {
        const ref = util.jsonString(value, "$ref") orelse return value;
        var out: Map = .empty;
        try out.put(self.arena, "$ref", .{ .string = try self.pointer(ref) });
        return .{ .object = out };
    }

    fn pointer(self: Converter, ref: []const u8) Error![]const u8 {
        for ([_][2][]const u8{
            .{ "#/definitions/", "#/components/schemas/" },
            .{ "#/parameters/", "#/components/parameters/" },
            .{ "#/responses/", "#/components/responses/" },
        }) |pair| if (util.starts(ref, pair[0])) return std.mem.concat(self.arena, u8, &.{ pair[1], ref[pair[0].len..] });
        return ref;
    }

    /// A parameter written in place, or the shared one it points at.
    fn target(self: Converter, param: Value) Value {
        const ref = util.jsonString(param, "$ref") orelse return param;
        if (!util.starts(ref, "#/parameters/")) return param;
        const all = util.jsonGet(self.root, "parameters") orelse return param;
        return util.jsonGet(all, ref["#/parameters/".len..]) orelse param;
    }
};

fn object(value: ?Value) ?Map {
    return util.jsonObject(value orelse return null);
}

fn inBody(param: Value) bool {
    const where = util.jsonString(param, "in") orelse return false;
    return util.eql(where, "body") or util.eql(where, "formData");
}

fn isSchemaKey(key: []const u8) bool {
    for (schema_keys) |name| if (util.eql(name, key)) return true;
    return false;
}

test "a Swagger 2.0 document becomes OpenAPI 3" {
    const t = std.testing;
    var arena_state = std.heap.ArenaAllocator.init(t.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const text =
        \\{"swagger":"2.0","info":{"title":"S","version":"1"},"host":"e.test","basePath":"/v2/","schemes":["http","https"],
        \\ "produces":["application/xml"],
        \\ "securityDefinitions":{"b":{"type":"basic"},"o":{"type":"oauth2","flow":"accessCode","authorizationUrl":"a","tokenUrl":"t","scopes":{}}},
        \\ "parameters":{"Lim":{"name":"limit","in":"query","type":"integer","maximum":9},"Pet":{"name":"p","in":"body","required":true,"schema":{"$ref":"#/definitions/Pet"}}},
        \\ "paths":{"/pets":{
        \\   "parameters":[{"$ref":"#/parameters/Lim"}],
        \\   "post":{"parameters":[{"$ref":"#/parameters/Pet"}],"responses":{"200":{"description":"ok","schema":{"$ref":"#/definitions/Pet"},"examples":{"application/json":{"id":1}}}}},
        \\   "put":{"schemes":["http"],"parameters":[{"name":"f","in":"formData","type":"file","required":true},{"name":"tags","in":"query","type":"array","items":{"type":"string"},"collectionFormat":"pipes"}],"responses":{}}}},
        \\ "definitions":{"Pet":{"discriminator":"kind","properties":{"discriminator":{"type":"string"},"mum":{"$ref":"#/definitions/Pet"}}}}}
    ;
    const root = try std.json.parseFromSliceLeaky(Value, arena, text, .{});
    try t.expect(isSwagger(root));
    const out = try std.json.Stringify.valueAlloc(arena, try toOpenApi(arena, root), .{});
    for ([_][]const u8{
        "\"openapi\":\"3.0.3\"",
        "\"servers\":[{\"url\":\"https://e.test/v2\"}],\"paths\"",
        "\"servers\":[{\"url\":\"http://e.test/v2\"}]",
        "\"parameters\":[{\"$ref\":\"#/components/parameters/Lim\"}]",
        "\"parameters\":{\"Lim\":{\"name\":\"limit\",\"in\":\"query\",\"schema\":{\"type\":\"integer\",\"maximum\":9}}}",
        "\"requestBody\":{\"required\":true,\"content\":{\"application/json\":{\"schema\":{\"$ref\":\"#/components/schemas/Pet\"}}}}",
        "\"application/xml\":{\"schema\":{\"$ref\":\"#/components/schemas/Pet\"}}",
        "\"application/json\":{\"schema\":{\"$ref\":\"#/components/schemas/Pet\"},\"example\":{\"id\":1}}",
        "\"multipart/form-data\":{\"schema\":{\"type\":\"object\",\"properties\":{\"f\":{\"type\":\"string\",\"format\":\"binary\"}},\"required\":[\"f\"]}}",
        "\"style\":\"pipeDelimited\",\"explode\":false",
        "\"b\":{\"type\":\"http\",\"scheme\":\"basic\"}",
        "\"flows\":{\"authorizationCode\":{\"authorizationUrl\":\"a\"",
        // The key, and a property that happens to have its name.
        "\"discriminator\":{\"propertyName\":\"kind\"}",
        "\"properties\":{\"discriminator\":{\"type\":\"string\"}",
    }) |part| if (std.mem.find(u8, out, part) == null) {
        std.debug.print("missing {s}\nin {s}\n", .{ part, out });
        return error.TestExpectedEqual;
    };
}
