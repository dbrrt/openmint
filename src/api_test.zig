//! Builds whole sites for specs/009: which API pages exist, where, and what they show.
const std = @import("std");
const Fixture = @import("visibility_test.zig").Fixture;
const File = @import("visibility_test.zig").File;

const t = std.testing;

const spec =
    \\openapi: 3.1.0
    \\info: {title: Shop, version: "1"}
    \\servers:
    \\  - url: https://{region}.e.test/v1
    \\    variables: {region: {default: eu}}
    \\security: [{key: []}]
    \\tags:
    \\  - name: Order items
    \\    x-group: Orders
    \\paths:
    \\  /orders/{id}/:
    \\    parameters:
    \\      - {name: id, in: path, required: true, schema: {type: string}, description: Shared}
    \\    get:
    \\      tags: [Order items]
    \\      summary: Get an order (v1.2)
    \\      operationId: getOrder_byID
    \\      description: |
    \\        Lede line.
    \\
    \\        More with **bold**.
    \\      parameters:
    \\        - {name: id, in: path, required: true, schema: {type: string, example: o-1}, x-mint: {pre: [first], post: [last]}}
    \\      responses:
    \\        "200":
    \\          description: OK
    \\          content:
    \\            application/json:
    \\              schema: {$ref: "#/components/schemas/Order"}
    \\  /orders:
    \\    post:
    \\      tags: [Order items]
    \\      summary: Same name
    \\      requestBody:
    \\        content:
    \\          application/json:
    \\            schema: {$ref: "#/components/schemas/Order"}
    \\      x-codeSamples:
    \\        - {lang: python, label: SDK, source: shop.create()}
    \\      responses: {}
    \\    put:
    \\      tags: [Order items]
    \\      summary: Same name
    \\      responses: {}
    \\    delete:
    \\      x-hidden: true
    \\      responses: {}
    \\    patch:
    \\      x-excluded: true
    \\      summary: Never shown
    \\      responses: {}
    \\  /own:
    \\    get:
    \\      summary: Own
    \\      x-mint:
    \\        href: /Custom/Place
    \\        metadata: {title: Renamed, sidebarTitle: Short, boost: 2}
    \\        content: "<Note>From the file</Note>"
    \\      responses: {}
    \\  /upload:
    \\    post:
    \\      summary: Upload
    \\      requestBody: {content: {multipart/form-data: {schema: {type: object, properties: {name: {type: string, example: a b}}}}}}
    \\      responses: {}
    \\  /form:
    \\    post:
    \\      summary: Form
    \\      requestBody: {content: {application/x-www-form-urlencoded: {schema: {type: object, properties: {name: {type: string, example: a b}}}}}}
    \\      responses: {}
    \\webhooks:
    \\  orderPlaced:
    \\    post:
    \\      summary: Order placed
    \\      requestBody:
    \\        content: {application/json: {schema: {$ref: "#/components/schemas/Order"}}}
    \\      responses: {}
    \\components:
    \\  securitySchemes: {key: {type: apiKey, in: header, name: X-Key}}
    \\  schemas:
    \\    Unused: {type: string}
    \\    Order:
    \\      allOf:
    \\        - {type: object, required: [id], properties: {id: {type: string, readOnly: true}}}
    \\        - {type: object, properties: {tags: {type: [array, "null"], items: {type: string}}, meta: {type: object, example: {a: [1, "x\"y"]}}}}
;

fn build(comptime nav: []const u8, comptime settings: []const u8, comptime files: []const File) !Fixture {
    return Fixture.init(&[_]File{
        .{ "docs.json", "{\"name\":\"T\",\"theme\":\"mint\",\"colors\":{\"primary\":\"#0D9373\"}," ++ settings ++ "\"navigation\":" ++ nav ++ "}" },
        .{ "index.mdx", "---\ntitle: Home\n---\nHi." },
        .{ "shop.yaml", spec },
    } ++ files);
}

fn expectPages(site: *Fixture, present: []const []const u8, absent: []const []const u8) !void {
    for (present) |path| if (site.site.files.get(path) == null) {
        std.debug.print("no file {s}\n", .{path});
        for (site.site.pages) |page| std.debug.print("  {s}\n", .{page.href});
        return error.TestExpectedEqual;
    };
    for (absent) |path| try t.expect(site.site.files.get(path) == null);
}

const whole = "{\"tabs\":[{\"tab\":\"Docs\",\"pages\":[\"index\"]},{\"tab\":\"API\",\"openapi\":\"/shop.yaml\"}]}";

test "a whole YAML file" {
    var site = try build(whole, "", &.{});
    defer site.deinit();
    const get = "api-reference/order-items/get-an-order-v12/index.html";
    try expectPages(&site, &.{
        get,
        "api-reference/order-items/same-name/index.html",
        "api-reference/order-items/same-name-1/index.html",
        "api-reference/delete-orders/index.html",
        "api-reference/order-placed/index.html",
        "custom/place/index.html",
    }, &.{"api-reference/never-shown/index.html"});
    // Labels, and the hidden page left out of the sidebar.
    for ([_][]const u8{ "Orders", "API Reference", "Short" }) |label| try site.expect(get, label, true);
    try site.expect(get, "/api-reference/delete-orders/", false);
    // Description, pills, servers and the parameter that replaces the shared one.
    try site.expect(get, "<strong>bold</strong>", true);
    try site.expect(get, "<span class=\"field-pill\">first</span>", true);
    try site.expect(get, "<span class=\"field-pill\">last</span>", true);
    try site.expect(get, "<span class=\"field-pill\">read-only</span>", true);
    try site.expect(get, "https://eu.e.test/v1/orders/", true);
    try site.expect(get, "Shared", false);
    try site.expect(get, "X-Key", true);
    try site.expect("custom/place/index.html", "Renamed", true);
    try site.expect("custom/place/index.html", "From the file", true);
}

test "the Markdown of an endpoint holds its part of the file" {
    var site = try build(whole, "", &.{});
    defer site.deinit();
    const page = "api-reference/order-items/get-an-order-v12.md";
    for ([_][]const u8{ "`GET /orders/{id}/`", "\"Order\"", "\"securitySchemes\"", "More with **bold**." }) |text| try site.expect(page, text, true);
    for ([_][]const u8{ "Unused", "orderPlaced" }) |text| try site.expect(page, text, false);
}

test "samples follow the content type" {
    var site = try build(whole, "", &.{});
    defer site.deinit();
    try site.expect("api-reference/upload/index.html", "--form &#39;name=a b&#39;", true);
    try site.expect("api-reference/upload/index.html", "import requests", false);
    try site.expect("api-reference/form/index.html", "name=a%20b", true);
    try site.expect("api-reference/form/index.html", "JSON.stringify", false);
}

test "addresses from operationId in a folder of their own" {
    var site = try build("{\"groups\":[{\"group\":\"G\",\"openapi\":{\"source\":\"shop.yaml\",\"directory\":\"Shop\",\"slug\":\"operationId\"}}]}", "", &.{});
    defer site.deinit();
    try expectPages(&site, &.{ "shop/order-items/get-order-by-id/index.html", "shop/order-items/same-name/index.html" }, &.{});
}

test "listed operations are the only ones" {
    var site = try build("{\"groups\":[{\"group\":\"G\",\"pages\":[\"index\",\"shop.yaml GET /orders/{id}\",\"shop.yaml webhook orderPlaced\"]}]}", "", &.{});
    defer site.deinit();
    try expectPages(&site, &.{ "api-reference/order-items/get-an-order-v12/index.html", "api-reference/order-placed/index.html" }, &.{"api-reference/order-items/same-name/index.html"});
    try site.expect("api-reference/order-placed/index.html", "<dialog class=\"play", false);
}

test "pages of the author show an operation" {
    var site = try build("{\"pages\":[\"index\",\"order\",\"named\",\"manual\",\"wrong\"]}", "\"api\":{\"playground\":{\"display\":\"simple\"},\"examples\":{\"languages\":[\"go\",\"python\"]}},", &.{
        .{ "order.mdx", "---\nopenapi: POST /orders\n---\nWords of the author." },
        .{ "named.mdx", "---\ntitle: Mine\nopenapi: \"shop.yaml GET /own\"\nplayground: interactive\n---\n" },
        .{ "manual.mdx", "---\ntitle: Manual\napi: \"PUT https://other.test/x\"\n---\n" },
        .{ "wrong.mdx", "---\ntitle: Wrong\nopenapi: GET /nowhere\n---\n" },
    });
    defer site.deinit();
    try site.expect("order/index.html", "Same name", true);
    try site.expect("order/index.html", "Words of the author.", true);
    try site.expect("order/index.html", "NewRequest", true);
    try site.expect("order/index.html", "shop.create()", true);
    try site.expect("order/index.html", "import requests", false);
    try site.expect("order/index.html", "curl --request", false);
    try site.expect("order/index.html", "<dialog class=\"play", false);
    try site.expect("named/index.html", "Mine", true);
    try site.expect("named/index.html", "<dialog class=\"play", true);
    try site.expect("manual/index.html", "other.test", true);
    var found = false;
    for (site.site.diagnostics) |diag| {
        if (std.mem.find(u8, diag.message, "/nowhere") != null) found = true;
    }
    try t.expect(found);
}

test "a Swagger 2.0 file makes the same kind of pages" {
    var site = try build("{\"tabs\":[{\"tab\":\"Docs\",\"pages\":[\"index\",\"mine\"]},{\"tab\":\"API\",\"openapi\":\"old.yaml\"}]}", "", &.{
        .{ "mine.mdx", "---\ntitle: Mine\nopenapi: old.yaml POST /pets\n---\n" },
        .{
            "old.yaml",
            \\swagger: "2.0"
            \\info: {title: Pets, version: "1"}
            \\host: pets.test
            \\basePath: /v2
            \\paths:
            \\  /pets:
            \\    post:
            \\      tags: [pets]
            \\      summary: Add a pet
            \\      parameters:
            \\        - {name: body, in: body, required: true, schema: {$ref: "#/definitions/Pet"}}
            \\      responses: {"200": {description: OK, schema: {$ref: "#/definitions/Pet"}}}
            \\definitions:
            \\  Pet: {type: object, properties: {nickname: {type: string, example: Rex}}}
        },
    });
    defer site.deinit();
    for ([_][]const u8{ "api-reference/pets/add-a-pet/index.html", "mine/index.html" }) |page| {
        for ([_][]const u8{ "https://pets.test/v2/pets", "nickname", "Rex" }) |text| try site.expect(page, text, true);
    }
    try site.expect("api-reference/pets/add-a-pet.md", "#/components/schemas/Pet", true);
}

test "plain http addresses are refused" {
    var site = try build("{\"tabs\":[{\"tab\":\"Docs\",\"pages\":[\"index\"]},{\"tab\":\"API\",\"openapi\":\"http://e.test/openapi.json\"}]}", "", &.{});
    defer site.deinit();
    try t.expectEqual(@as(usize, 1), site.site.diagnostics.len);
    try t.expect(std.mem.find(u8, site.site.diagnostics[0].message, "only https://") != null);
}

test "scripts of the author load on every page, after ours" {
    var site = try build("{\"pages\":[\"index\"]}", "", &.{ .{ "b.js", "1" }, .{ "lib/a.js", "2" }, .{ ".mintignore", "off.js" }, .{ "off.js", "3" } });
    defer site.deinit();
    for ([_][]const u8{ "index.html", "404.html" }) |page| {
        try site.expect(page, "<script src=\"/assets/site.js\"></script>\n<script src=\"/b.js\"></script>\n<script src=\"/lib/a.js\"></script>\n</body>", true);
        try site.expect(page, "off.js", false);
    }
}
