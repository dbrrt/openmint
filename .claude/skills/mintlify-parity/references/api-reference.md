# API reference generation and playground

Scope: how API documentation pages are produced (OpenAPI, AsyncAPI, GraphQL, SDK reference, hand-written MDX), how they enter navigation and URLs, every `api` setting in docs.json, every recognised OpenAPI extension, page anatomy, the playground, and validation behaviour. Clean-room spec of publicly documented behaviour; "not stated" means the public docs give no answer and the implementer must choose.

Sources: api-playground/asyncapi-setup, api-playground/code-examples, api-playground/configure-playground, api-playground/customize-endpoint-pages, api-playground/endpoint-urls, api-playground/graphql-setup, api-playground/mdx-setup, api-playground/openapi-extensions, api-playground/openapi-setup, api-playground/organize-endpoints, api-playground/overlays, api-playground/overview, api-playground/schemas-and-responses, api-playground/sdk-reference-setup, api-playground/troubleshooting, organize/settings-api, guides/migrating-from-mdx

## Contents

1. Source types at a glance
2. OpenAPI input rules
3. Overlays
4. Navigation keys that generate pages
5. Endpoint selection, grouping, ordering, hiding
6. URL, slug and title rules
7. MDX pages that reference specs (frontmatter forms)
8. Hand-written MDX API pages (no spec)
9. AsyncAPI
10. GraphQL
11. SDK reference
12. `api` settings in docs.json
13. OpenAPI extensions and tag fields
14. Endpoint page anatomy
15. Schema rendering rules
16. Code examples
17. Playground
18. Spec access, download, catalog
19. Validation and troubleshooting rules
20. Migration MDX to OpenAPI
21. Gaps in the source

---

## 1. Source types at a glance

| Source | Navigation key | Frontmatter form | Generates |
|---|---|---|---|
| OpenAPI 3.0 / 3.1 / 3.2 | `openapi` | `openapi: "[file] METHOD /path"`, `openapi: "[file] webhook name"`, `openapi-schema: "[file] SchemaName"` | One page per operation and per webhook; optional schema pages |
| AsyncAPI 3.0 | `asyncapi` | `asyncapi: "/path/to/file.json channelName"` | One page per channel (WebSocket) |
| GraphQL SDL | `graphql` | none (selectors in `pages`) | Query, Mutation, Type pages |
| SDK doc-tool artifact | `sdk` | `sdk: "kind name"` or object | Class/module/function pages |
| Nothing (hand-written) | none | `api: "METHOD url-or-path"` | Page with fields you write |

Sources can be combined in one site (e.g. OpenAPI tab plus SDK tab). Exclusivity rules between keys are in sections 10 and 11.

## 2. OpenAPI input rules

| Rule | Behaviour |
|---|---|
| Versions | 3.0, 3.1, 3.2. Swagger/OpenAPI 2.0 is unsupported: all pages render blank; user must convert first. |
| Formats | JSON or YAML. |
| Location | File path in the docs repo, or a public HTTPS URL. HTTP URLs only for local dev (`mint dev --local-schema`, also `mint validate --local-schema`); deployments require HTTPS. |
| `$ref` | Internal refs only, within one document. Multi-file specs must be bundled into one file first. |
| Auto-detection | Every OpenAPI spec file in the repo is uploaded, even if docs.json does not reference it. An MDX `openapi: "METHOD /path"` without a file searches all uploaded specs; on duplicate method+path, first match in alphabetical filename order wins. |
| URL fetching | Builds fetch URL specs from the public internet with no credentials. A change at the URL does not trigger a rebuild; a deploy trigger must be called after the new spec is live. |
| Local dev | Editing a spec or overlay rebuilds affected pages. |
| Trailing slash | `GET /users/{id}/` in a reference matches spec path `/users/{id}`. |
| Method case | HTTP methods in references must be uppercase; matching is case-sensitive. |
| Required for requests | A `servers` entry. With none, the playground cannot send requests and the endpoint renders in `simple` mode. |
| `paths` override | `servers` may be overridden per path or operation. |

## 3. Overlays

OpenAPI Overlay Specification 1.0 and 1.1 supported. Applied after parsing, before validation; generated pages, navigation, `openapi` frontmatter references and `mint validate` all see the transformed document.

Overlay document fields:

| Field | Notes |
|---|---|
| `overlay` | Version string (e.g. `1.1.0`). Any JSON/YAML file with a top-level `overlay` key is treated as an overlay. |
| `info.title`, `info.version` | Required by the Overlay spec. |
| `extends` | Optional. Path relative to the overlay file, or the exact URL used in docs.json for a hosted spec. Enables auto-discovery. |
| `actions[]` | Ordered list. |

Action fields:

| Field | Behaviour |
|---|---|
| `target` | RFC 9535 JSONPath selecting nodes. |
| `update` | Merge into each node: objects merge recursively, arrays append the value, primitives replace. |
| `remove` | `true` deletes each targeted node. |
| `copy` | JSONPath of a source node copied into each target. Overlay 1.1 only. |

Referencing: object form of `openapi` with `overlays` (array of paths inside the repo, or https URLs), applied in listed order. Works anywhere `openapi` is accepted, including inside arrays.

| Case | Behaviour |
|---|---|
| Same spec referenced with different `overlays` lists in different places | Build fails. |
| Auto-discovery | Overlay with `extends` resolving to a known spec applies automatically; multiple apply in alphabetical order of file path. Without `extends`, never auto-applies. |
| Explicit `overlays` list | Replaces auto-discovery for that spec. `"overlays": []` disables all, including auto-discovered. |
| Failure of explicit overlay | Spec fails validation; deployment reports a spec error. |
| Failure of auto-discovered overlay | Skipped silently; spec publishes without it. |
| Renaming a path | No move action. Use three actions: `update` `$.paths` with the new key `{}`, `copy` old path item to the new target, `remove` the old path. Frontmatter references must then use the post-overlay path. |

Short example:

```yaml
overlay: 1.1.0
info: { title: Acme tweaks, version: 1.0.0 }
extends: ./acme.json
actions:
  - target: $.paths['/internal/ping']
    remove: true
```

## 4. Navigation keys that generate pages

`openapi`, `asyncapi`, `graphql`, `sdk` are navigation-element properties. Where each may appear:

| Key | Allowed on | Value forms |
|---|---|---|
| `openapi` | tab, anchor, group (any navigation element per the docs, e.g. tab, anchor, group) | string path or URL; object `{source, directory, slug, overlays}`; array (only the FIRST spec generates pages, so do not use arrays to combine specs) |
| `asyncapi` | any navigation element | string path or URL; array of paths/URLs (each file generates its own pages); object `{source, directory}` |
| `graphql` | tab or group only | string (local path or HTTPS URL) or object `{source, directory}` |
| `sdk` | tab or group only | object `{format, source, directory}` |

`openapi` object fields (navigation form):

| Field | Type | Default | Behaviour |
|---|---|---|---|
| `source` | string | required in object form | Path or URL of the spec. |
| `directory` | string | `api-reference` | First segment of generated page URLs; lowercased; no leading slash. |
| `slug` | string | summary-based | Only documented value: `operationId`. Builds slug from `operationId`. |
| `overlays` | string[] | auto-discovery | See section 3. |

`asyncapi` `directory` default when unspecified: files go under the `api-reference` folder. `graphql` `directory` default: `graphql-reference`. `sdk` `directory` default: `sdk-reference`.

## 5. Endpoint selection, grouping, ordering, hiding

### 5.1 Two modes

| Mode | Trigger | Result |
|---|---|---|
| Whole-spec | Element has `openapi` and no `pages` | Every non-excluded operation and webhook gets a page, grouped by tag. |
| Listed endpoints | Element has default `openapi` and `pages` containing `METHOD /path` strings | Only listed operations get pages, in listed order, mixed freely with MDX page paths and groups. |

Critical rule: if ANY endpoint of a spec is listed anywhere (including child elements), only explicitly listed operations of that spec appear; nothing else is auto-added.

### 5.2 `pages` entry resolution

| Entry | Meaning |
|---|---|
| `"GET /users"` | Operation in the inherited/nearest `openapi` spec. |
| `"/path/to/spec.json POST /users"` | Operation in a specific spec, no default needed. |
| Anything not matching an operation | Treated as an MDX file path. |

Child navigation elements inherit the parent's `openapi` unless they set their own. A listed operation must not also have an MDX file with a navigation entry (conflict); if an MDX file must share a name, give the operation `x-mint.href` pointing elsewhere.

### 5.3 Grouping by tag (whole-spec mode)

| Condition | Placement |
|---|---|
| Operation has tags | Group of its FIRST tag (3.0/3.1). |
| No tags | Group named `API Reference`. |
| Group label | Tag `x-group`, else tag `x-displayName`, else tag `name`. |
| Order inside group / between groups | Not stated (follow spec order). |
| `x-tagGroups` | NOT read. |

OpenAPI 3.2 tag hierarchy (3.0/3.1 stay flat, one group per tag):

| Tag field | Effect |
|---|---|
| `parent` | Nest this tag's group in the parent tag's group. |
| `summary` | Group label. `x-group` beats `x-displayName` beats `summary`. |
| `kind` | `nav` or absent: navigation group. `badge`: no group; shows `summary` (or `name` if no summary) as a pill by the endpoint in the sidebar. Any other value (e.g. `audience`): no group, no pill. |

Multi-tag placement in 3.2: first tag with `kind: nav`; else first declared tag with no `kind`; else first tag not declared in `tags`. Per-endpoint pill via `x-mint.metadata.tag` overrides badge tags. Validation fails on duplicate tag names, `parent` naming a nonexistent tag, or `parent` cycles.

### 5.4 Multiple specs

One spec per navigation element, each with its own `directory`. Two specs sharing a `directory` and producing the same URL: one page silently replaces the other. Large-spec strategies (since `x-tagGroups` is unsupported): split per area or strip with overlays; 3.2 tag hierarchy; list endpoints explicitly.

### 5.5 Hide / exclude

| Extension | Page created | In navigation | Notes |
|---|---|---|---|
| `x-hidden: true` | yes | no | Reachable by URL. Works on operations and webhooks. |
| `x-excluded: true` | no | no | Works on operations and webhooks. Spec file still contains it. |
| `x-mint.groups` | yes | only for listed groups | Per-operation or per-path audience filter. |

## 6. URL, slug and title rules

Generated URL: `/<directory>/<tag>/<slug>`. Example: tag `users`, summary `Get user` gives `/api-reference/users/get-user`.

| Part | Rule |
|---|---|
| directory | Navigation `directory`, lowercased; default `api-reference`. |
| tag | Tag `name` (not `x-group`, `x-displayName`, 3.2 `summary`). No tags: segment omitted. Parent tags in 3.2 add no segments. |
| slug (default) | Operation `summary`; with no summary, method + path (`GET /users/{id}/posts` gives `get-users-posts`). |
| slug (`slug: "operationId"`) | `operationId` converted to kebab case (`getActions` to `get-actions`, `create_action` to `create-action`); any char not ASCII letter/digit is dropped; operations with no `operationId` fall back to summary. |
| Conversion for summary/tag | Spaces to hyphens; remove `{ } ( ) , . ' /`; lowercase. Other characters (`? & :` and non-ASCII) remain. |
| `x-mint.href` | Replaces the whole URL (directory+tag+slug). Lowercased; everything after the last `.` in the final segment is dropped (`/reference/v1.2` becomes `/reference/v1`). |

Duplicates: later colliding URL in the same group gets `-1`, `-2` suffix. Silent replacement (no suffix, no error) when: two specs share a `directory`, the same spec is used in two nav places, or an `x-hidden` endpoint collides.

Title: operation `summary`; else built from the URL slug. Override with `x-mint.metadata.title` / `sidebarTitle`. Webhook titles are built from the slug (summary `New PR Opened` becomes `New pr opened`), so set `x-mint.metadata.title` to preserve formatting.

Localization: same spec in several languages shares pages unless each language gets its own `directory`; translated summaries give different slugs unless `slug: operationId`.

Stability advice: use `slug: operationId`, stable tag names, `x-group` for labels, `x-mint.href` for fixed URLs, redirects when a URL changes. Changing `slug` on an existing site changes every URL.

## 7. MDX pages that reference specs (frontmatter forms)

| Frontmatter | Form | Notes |
|---|---|---|
| `openapi` | `"[spec-path] METHOD /path"` | Single string referencing one operation. A list or non-string fails the deployment. Method and path must match the spec exactly (trailing slash tolerated). Include the spec path whenever more than one spec exists. The spec "path" may be a short name (e.g. `v1 GET /users/{id}` for `openapi/v1.json`). |
| `openapi` | `"[spec-path] webhook webhookName"` | Name must equal the key in the spec's `webhooks`. |
| `openapi-schema` | `SchemaName` or `file.json SchemaName` | Renders a `components.schemas` model page. File path required if the same schema name exists in several specs. |
| `title`, `description`, `deprecated` (boolean), `version` (string) | normal | Overlay generated content. |
| `playground` | `interactive` / `simple` / `none` / `auth` | Per-page display mode. |
| `groups` | string[] | With `playground: auth`, limits playground to those user groups; none listed means every signed-in reader. |
| `public` | boolean | Used with `auth` mode (page readable by anyone). |

Rules: do not also list the same operation as `"GET /users"` in navigation when an MDX page exists. Scraper CLI `npx @mintlify/scraping@latest openapi-file <path> -o <folder>` generates one MDX file per endpoint (output defaults to current dir). Generated-page frontmatter can be overridden with `x-mint.metadata` (any MDX frontmatter field except `openapi`).

## 8. Hand-written MDX API pages (no spec)

Frontmatter:

| Key | Values | Behaviour |
|---|---|---|
| `title` | string | Page title. |
| `api` | `"METHOD /relative/path"` or `"METHOD https://full.url/path"` | Full URL ignores `api.mdx.server`. Relative path requires `api.mdx.server` and is appended to it. Path params use `{name}`. |
| `playground` | `interactive` (default) / `simple` / `none` | Per-page override of the global mode. |
| `authMethod` | `bearer` / `basic` / `key` / `none` | Per-page override of `api.mdx.auth.method`. `none` disables auth for the page. |

Body components: `ParamField` with location attribute (`path`, `body`, and other locations by analogy: `query`, `header` are not shown in this source), `type`, `required`; `ResponseField` with `name`, `type`, `required`; `RequestExample` and `ResponseExample` render code in the right-hand panel. Field and example component prop details live in the components reference.

If playground `display` is `none`, `api.mdx.auth` is not needed.

Pages join navigation like any page (path without extension, e.g. `api-reference/users/create-user` for `api-reference/users/create-user.mdx`). Spec endpoints can be mixed into the same navigation as MDX pages (section 5).

## 9. AsyncAPI

| Aspect | Behaviour |
|---|---|
| Spec | AsyncAPI 3.0, JSON or YAML; path or URL. |
| Auto-generation | `asyncapi` on any navigation element generates pages for ALL channels. Supports nested groups (pages added alongside existing pages in the group). |
| Multiple files | Array value: each file generates its own set of channel pages. |
| Object form | `{ "source": ..., "directory": ... }`; `directory` optional, default folder `api-reference`. |
| Single channel / ordering | MDX page with frontmatter `asyncapi: "/path/to/asyncapi.json channelName"` (path, space, channel name). Use to order channels or reference only some. |
| Schema rendering | Arrays and `oneOf`/`anyOf`/`allOf` expand inline; array items in an expandable section; a tab per `oneOf`/`anyOf` option. |
| Playground | WebSocket playground (separate page not covered by this source). |

## 10. GraphQL

| Aspect | Behaviour |
|---|---|
| Input | SDL file, local path or HTTPS URL (HTTP rejected). |
| `source` | string, required in object form. |
| `directory` | string, default `graphql-reference`. |
| Allowed placement | Only on a tab or group. A tab with `graphql` may contain `groups` only (no `pages`, `versions`, `languages`). A group with `graphql` may contain `pages`. |
| Generated sections | Queries (one page per field of root `Query`), Mutations (per field of `Mutation`), Types (per named object, input, enum, interface, union, custom scalar). On a tab: sections after defined groups. On a group: nested groups after listed pages. |
| URLs | Names as written: `graphql-reference/types/Cart`. Names that differ only by case: the first-sorting name keeps its URL, the other uses a kebab-case URL (e.g. `.../types/storefront-config-type`); build logs a warning; `mint validate` reports a `url-collision` warning that does not fail. |
| Operation page | Description, arguments, return type, links to referenced types, generated example operation, required variables, sample JSON response. |
| Type page | Read-only schema definition with linked field types. |
| Deprecation | `@deprecated` fields/arguments flagged; reason shown beside field. |
| Selectors | `pages` entries of the form `KIND name`, KIND uppercase: `QUERY <field>`, `MUTATION <field>`, `TYPE <name>`. Dotted path allowed for QUERY/MUTATION namespaces (`MUTATION cart.createCart`); not for TYPE. Sidebar label is the last segment; URL keeps full path. |
| Curated mode | Any selector under a `graphql` element disables full Queries/Mutations/Types generation for it; regular page paths still work. Selectors work in groups nested under a graphql tab/group. Operation pages link only to type pages that selectors produced. |
| Errors | Unmatched selector fails the build naming the missing operation/type. |
| Refresh | Regenerated on `mint dev` and on push; URL-hosted schema refreshes at next build. |

## 11. SDK reference

| `format` | Tool | Artifact |
|---|---|---|
| `typedoc` | TypeDoc | JSON export file |
| `docfx` | DocFX | `docfx metadata` output dir (ManagedReference YAML) |
| `javadoc` | Javadoc | Standard doclet HTML dir |
| `sphinx` | Sphinx | JSON builder output dir |
| `phpdoc` | phpDocumentor | `structure.xml` file |
| `go` | `mintlify-go-extractor` | JSON artifact file |

Nav `sdk` object:

| Field | Type | Req. | Default | Notes |
|---|---|---|---|---|
| `format` | string | yes | | One of the six values. |
| `source` | string | yes | | Repo-relative path or HTTPS URL (no HTTP). Single-file formats (`typedoc`, `phpdoc`, `go`): direct file URL. Directory formats (`docfx`, `javadoc`, `sphinx`): zip archive URL (Maven Central javadoc jars work). Remote limit: 50 MB download, 200 MB extracted. |
| `directory` | string | no | `sdk-reference` | URL prefix. Use a unique one per library. |

Placement and inheritance: on tab or group. A tab with `sdk` may contain `groups` only and cannot also have `openapi`, `asyncapi` or `graphql`. A group with `sdk` may have `pages` and nested groups, but no `graphql`. Descendants inherit `sdk`; a nested group's own `sdk` replaces it. User-written `pages` in an `sdk` group come first, generated groups after. Artifact dirs should be listed in `.mintignore`.

Generated structure rules:

| Topic | Rule |
|---|---|
| Group naming | By module, package, namespace or symbol type depending on format. Leftover pages go to a `Reference` group. |
| Nesting | Javadoc, DocFX, phpDoc: package/namespace group nests in its closest documented parent package. |
| Landing page | Placed without its own group. In an `sdk` group: after the group's pages, before generated groups. In a tab: appended to the tab's `Overview` group if present, else a new `Overview` group before generated groups. |
| Sphinx | Guide pages in `Getting Started`, module pages in `API Reference`; if root is the only guide page it becomes the landing page. |
| TypeDoc | `@category` and `@group` tags define groups; categories inside groups nest; namespaces nest after. No categories: group by symbol type. Multiple modules: group per module; module name containing `/` nests in closest parent module; modules with no symbols and no README get no group. README present: overview page at `<directory>/package-overview`; per-module README at `<module>/package-overview`; overview shows README plus symbol index. |
| Javadoc | Group by package; mixed kinds nest under Interfaces, Classes, Enums, Records, Exceptions, Errors, Annotations (Javadoc order). |
| Go | Group by package; subdirectory packages nest in closest parent directory package; each package starts with an overview page (README + doc comment + index); mixed kinds nest under Interfaces, Structs, Types, Functions in that order; each type and package-level function has a page; a type page includes fields, constructors, methods. |

Go extractor CLI options named in the source: `-o`, `-comments=godoc` (default reads Markdown), `-exclude`, `-exclude-symbols`, `-goos`, `-goarch`, `-tags` (default `linux/amd64`); package patterns like `./option/...`. Excludes `internal` packages and commands by default; reads source with the Go standard library only.

Single-symbol pages via frontmatter `sdk`:

| Form | Syntax |
|---|---|
| String | `sdk: "[source] kind name"` (inherits format from the tab/group; works only under an `sdk` tab/group). Methods/properties: `method Client.getUser`. |
| Object | fields below. |

| Field | Type | Req. | Notes |
|---|---|---|---|
| `kind` | string | yes | `package`, `class`, `interface`, `enum`, `function`, `type`, `variable`, `method`, `property`. |
| `name` | string | yes | Symbol name as in the artifact. |
| `parent` | string | for `method`/`property` | Enclosing class/interface/type. |
| `namespace` | string | no | Go: containing package, e.g. `openai.option`. |
| `format` | string | when not under an `sdk` tab/group | Object form only. |
| `source` | string | when not under an `sdk` tab/group | |

Go specifics: structs and other defined types use `type`, interfaces `interface`, struct fields `property`, package overviews `package` (`package openai`, `package openai.option`); prefix package for ambiguous names (`type option.RequestOption`). Missing `title`/`description` use generated ones. Body content of the page renders first, generated reference appended. Only pages present in navigation get SDK content. Once an `sdk` tab/group contains any page with `sdk` frontmatter, auto-population stops for it and only authored pages show.

## 12. `api` settings in docs.json

All under top-level `api` (object).

| Key | Type | Default | Behaviour |
|---|---|---|---|
| `api.openapi` | string \| array \| object | none | Spec(s) for API pages: single path/URL, array of paths/URLs/objects, or `{source, directory, overlays}`. |
| `api.openapi.source` | string (min length 1) | | Path or URL. |
| `api.openapi.directory` | string | not stated | Described as the directory to search for OpenAPI files; no leading slash. |
| `api.openapi.overlays` | string[] | auto-discovery | Overlay paths or URLs in order; `[]` disables all. |
| `api.asyncapi` | string \| array \| object | none | Same shapes; object `{source, directory}`. |
| `api.asyncapi.source` | string (min 1) | | |
| `api.asyncapi.directory` | string | not stated | No leading slash. |
| `api.playground.display` | `interactive` \| `simple` \| `none` \| `auth` | `interactive` | See 17.1. |
| `api.playground.proxy` | boolean | `true` | Route playground requests through the server proxy. |
| `api.playground.credentials` | boolean | `false` | Send cookies/auth headers/TLS certs on cross-origin direct requests; only meaningful when `proxy` is `false`. |
| `api.params.expanded` | `all` \| `closed` | `closed` | Whether parameters start expanded. |
| `api.params.post` | string[] | none | Spec field keys rendered as "post" pills on every parameter (see below). |
| `api.optional` | `collapsed` \| `expanded` \| `static` | `collapsed` | Optional-field display in playground; required fields always first. |
| `api.url` | `full` | unset | `full` always shows the complete base URL in the endpoint header. Unset: only shown when multiple base URLs are selectable. |
| `api.examples.languages` | string[] | not stated (all supported languages / spec-driven) | Languages for generated snippets, shown in listed order. |
| `api.examples.defaults` | `required` \| `all` | `all` | `required` omits optional parameters from generated examples. |
| `api.examples.prefill` | boolean | `false` | Prefill playground from spec examples. |
| `api.examples.autogenerate` | boolean | `true` | `false`: only `x-codeSamples` / `<RequestExample>` shown. |
| `api.mdx.auth.method` | `bearer` \| `basic` \| `key` \| `cobo` | not stated | Auth method for MDX-based pages. (`cobo` appears in the enum only; behaviour not described.) |
| `api.mdx.auth.name` | string | not stated | Credential parameter name (e.g. header name for `key`). |
| `api.mdx.server` | string \| array | none | Base URL(s) prepended to relative `api:` frontmatter paths. |

`api.params.post` pill value rules: string renders verbatim; `true` renders the key name; `false`, `null`, empty string render nothing; number renders stringified; arrays of strings/numbers render one pill each; objects and other values skipped. Pill order on a parameter: built-in pills, then `api.params.post`, then per-schema `x-mint.post`.

Example config shape:

```json
{ "api": { "playground": { "display": "simple", "proxy": true },
           "examples": { "languages": ["curl","python"], "defaults": "required" } } }
```

## 13. OpenAPI extensions and tag fields

### 13.1 Operation level (e.g. `paths./users.get`)

| Extension | Value | Effect |
|---|---|---|
| `x-mint.metadata` | object | Override page frontmatter: any MDX frontmatter key except `openapi` (`title`, `sidebarTitle`, `description`, `og:title`, `playground`, `groups`, `public`, `tag`). `tag` sets a sidebar pill and beats badge tags. |
| `x-mint.content` | string (MDX) | MDX placed before generated API content; all components allowed. |
| `x-mint.href` | string | Entire page URL (see section 6). |
| `x-mint.playground.expand` | boolean | `false`: nested object fields start collapsed. Authorization, Headers, Query, Path, Body sections and the top-level body object always stay expanded. Default behaviour: expanded. |
| `x-mint.groups` | string[] | Show endpoint only to listed user groups. Also valid on a path. |
| `x-hidden` | boolean | Page exists but not in navigation. Also on webhooks. |
| `x-excluded` | boolean | No page. Also on webhooks. |
| `x-codeSamples` | array | Custom request examples (alias `x-code-samples`). See section 16. |

### 13.2 Schema / property level

| Extension | Value | Effect |
|---|---|---|
| `x-mint.pre` | string[] | Pills before parameter name; one pill per string. |
| `x-mint.post` | string[] | Pills after the name, next to built-ins (`required`, `read-only`, `write-only`). |
| `x-mint.groups` | string[] | Show property or `oneOf` variant only to listed user groups. |
| `x-mint-enum` | not stated shape | Show individual enum values only to listed groups. |
| `x-default` | any | Playground prefill without changing documented `example`/`default`. Priority rules in 17.4. |

### 13.3 Security scheme level

| Extension | Effect |
|---|---|
| `x-default` | Prefill credential input; works on `apiKey` and `http` bearer schemes. Visible to every reader, so never use real credentials. |

Also: scheme `description` (Markdown) replaces the generated authorization description and applies to every endpoint using that scheme.

### 13.4 Tag level

| Field | Effect |
|---|---|
| `x-group` | Navigation group label (wins over `x-displayName`). |
| `x-displayName` | Group label when no `x-group`. |
| `parent`, `kind`, `summary` | OpenAPI 3.2 only (section 5.3). |

None alter URLs (URLs use tag `name`). `x-tagGroups` is not read. Any other spec field can be shown as a pill via `api.params.post`.

## 14. Endpoint page anatomy

Order of the main column (as described across the docs):

1. Header: method and path, base URL (per `api.url`/server count), title, description, `x-mint.content` block (before generated documentation), optional sidebar `tag` pill.
2. Authorization section (from `security`/`securitySchemes`).
3. Scopes section (after authorization) when `security` lists scopes.
4. Parameters grouped by location: Path, Query, Header, Body (cookie parameters are prefillable per the source, so they exist in the model; their section label is not stated).
5. Callbacks: collapsible section between request body and responses; each shows HTTP method and expression, and the same body/response layout as the parent.
6. Responses by status code with schema and examples.
7. Right-hand panel: request code examples (languages tabs) and response examples (see 14.3).

Playground panel (when enabled) is alongside; see section 17.

### 14.1 Authorization section

| Item | Behaviour |
|---|---|
| Input per scheme | One input for each security scheme; alternative requirements (`security` array entries) appear as selectable options. |
| Types supported | `apiKey` (header, query, cookie), `http` bearer, `http` basic, `oauth2` (scopes described). |
| Description | Generated from scheme type; replaced by scheme `description` (Markdown). |
| Scopes | Union of scopes across ALL `security` options is listed, regardless of selected option; descriptions from the OAuth2 flow `scopes` map. In 3.1, role lists on `apiKey`/`http` requirements also appear. If several schemes need scopes, each scope is labelled with its scheme name. Also listed under the selected option's input in the playground. |
| Per-operation override | Operation-level `security` replaces global. |

### 14.2 Parameter markers

| Marker | Source |
|---|---|
| `required` pill | Schema/parameter `required`. In 3.1 conditional requirements produce a pill followed by a condition (section 15.3). |
| `read-only`, `write-only` | Built-in pills. |
| `deprecated`, `default`, enum values | Not stated in detail; implement as standard. |
| Custom pills | `x-mint.pre`, `x-mint.post`, `api.params.post`. |
| Anchor link | Every parameter has an anchor: hover name, click link icon; URL `<docs-url>/<endpoint-path>#parameter-name`; nested parameters include parent path in the anchor. |
| Expansion | `api.params.expanded`, `x-mint.playground.expand`, `api.optional`. |

### 14.3 Responses and examples

| Topic | Behaviour |
|---|---|
| Multiple examples | Use the `examples` map on the response media type (each entry with `summary` and `value`); each is selectable. |
| Audio sample | Content type `audio/*` and example `value` = URL of audio file renders a player. |
| Example selection order for schemas without examples | Not stated; generate from schema. |
| MDX pages | `RequestExample` / `ResponseExample` supply the right panel. |
| Deprecated | MDX `deprecated: true` frontmatter; spec `deprecated` marker rendering not stated. |

## 15. Schema rendering rules

### 15.1 Composition

| Keyword | Behaviour |
|---|---|
| `allOf` | Merged: properties of all object subschemas become one object. |
| `oneOf`, `anyOf` | Treated identically; options shown in a tabbed container; tab labels from each subschema `title`. |
| `not` | Unsupported. |
| Field typed `any` or undefined | Rendered like `oneOf` with a picker so reader chooses a concrete shape before sending. |

### 15.2 Types and formats

| Input | Rendering |
|---|---|
| Arrays | Item schema in expandable section; type shown like `object[]`. |
| Objects | Nested; expandable. |
| File upload (3.1, 3.2) | String schema with binary `contentMediaType` renders as file input, sent in `multipart/form-data`. Binary types: `application/octet-stream`, images, audio, video, PDFs, archives. Structured types such as `application/json` are not files. |
| `contentEncoding` | `base64` or `base64url` with binary `contentMediaType`: base64 file. Other/no value: binary file handling. `contentEncoding` without binary `contentMediaType`: stays text. |
| Legacy | `format: "binary"` and `format: "base64"` still supported. |

### 15.3 Conditional requirements (3.1)

Keywords read: `if`, `then`, `else`, `dependentRequired`, `dependentSchemas`. Each affected field gets a `required` pill plus a condition:

| Schema | Label |
|---|---|
| `if` tests sibling `const`/`enum`, `then.required` lists field | required if `method` = `card` |
| field in `else.required` | required unless `method` = `card` |
| `dependentRequired` | required if `tax_id` is set |
| Condition too complex | `conditionally required` pill |

A property test inside `if` also passes when the property is absent; to get a specific label the tested property must be required (in the object `required` list or the `if` schema's `required`), otherwise the generic `conditionally required` pill appears. Conditions are summarised only for `const`, `enum` value tests and `required` presence tests.

### 15.4 Webhooks and callbacks

| Feature | Behaviour |
|---|---|
| Webhooks | Spec field `webhooks` (3.1+), sibling of `paths`. Page per webhook unless `x-excluded`. MDX form: `openapi: "openapi.json webhook orderUpdated"`. |
| Callbacks | Operation `callbacks`; collapsible section between request body and responses. |

## 16. Code examples

Generated request examples: shown on every endpoint next to the playground unless `api.examples.autogenerate` is `false`.

Languages (display name | key | aliases):

| Display | Key | Aliases |
|---|---|---|
| cURL | `bash` | `curl`, `sh`, `shell` |
| Python | `python` | `py` |
| JavaScript | `javascript` | `js` |
| Node.js | `node` | `nodejs`, `node.js` |
| PHP | `php` | |
| Go | `go` | `golang` |
| Java | `java` | |
| Ruby | `ruby` | `rb` |
| PowerShell | `powershell` | |
| Swift | `swift` | |
| C# | `csharp` | `c#` |
| .NET | `dotnet` | `.net`, `.NET`, `dot-net` |
| TypeScript | `typescript` | `ts` |
| C | `c` | |
| C++ | `c++` | `cpp` |
| Kotlin | `kotlin` | `kt` |
| Rust | `rust` | `rs` |
| Dart | `dart` | `flutter` |

Behaviour: languages appear in the order listed in `api.examples.languages`. `api.examples.defaults: "required"` leaves optional params out of generated snippets.

Custom samples: `x-codeSamples` (alias `x-code-samples`) on an operation, array of:

| Field | Type | Req. | Notes |
|---|---|---|---|
| `lang` | string | yes | Language of the sample. |
| `label` | string | no | Distinguishes several samples for one endpoint; same `lang` can repeat with different labels. |
| `source` | string | yes | Code. |

Override rule: with `autogenerate: false` only custom samples (or `RequestExample`) show; otherwise whether custom samples replace or append to generated ones is not stated.

Speakeasy: put the `*-with-code-samples` combined spec public URL (from the Speakeasy API Registry) as the `openapi` value of an anchor or tab; snippets then appear in the playground, languages matching configured SDK targets. Requires publicly reachable URL and a configured automated code sample URL. (Implementer note: this is just an OpenAPI spec already containing `x-codeSamples`.)

## 17. Interactive playground

### 17.1 Display modes

| Value | Behaviour |
|---|---|
| `interactive` (default) | Full playground. |
| `simple` | Copyable endpoint, no request builder. Also the fallback when no server URL. |
| `none` | No playground. |
| `auth` | Full playground only for signed-in readers; nothing for others. Requires site authentication. Page frontmatter `groups` narrows to user groups; page can stay readable with `public: true`. |

Scope: global via `api.playground.display`; per page via frontmatter `playground`; per generated page via `x-mint.metadata.playground` (with `groups`, `public` likewise).

### 17.2 Request form and base URL

| Topic | Behaviour |
|---|---|
| Base URL | From spec `servers`; endpoint path appended. Multiple servers: dropdown. Path/operation-level `servers` override. |
| Form | Fields generated from parameters and request body schema, grouped Authorization, Headers, Query, Path, Body. Required first; optional fields per `api.optional`. |
| JSON body toggle | For `application/json` and `+json` media types, Form/JSON toggle on the Body section. Both edit the same body and stay in sync; code samples always match. JSON view keeps and sends properties not in schema. Invalid JSON: shows line, column, likely cause of first error and blocks sending. Chosen view persists across endpoints. No toggle for `multipart/form-data` or `application/x-www-form-urlencoded`. |
| Files | File input for binary string schemas; sent as `multipart/form-data`. |
| Union fields | Picker for `oneOf`/`anyOf`/`any`. |
| Prefill | See 17.4. |

### 17.3 Sending: proxy vs direct

| Mode | Setting | Behaviour |
|---|---|---|
| Proxy (default) | `proxy: true` | Browser POSTs each request to `/_mintlify/api/request` on the docs origin; the server forwards to the API, so the API needs no CORS for the docs domain. Reverse proxies on custom domains must allow POST to that path. Proxy requires API response headers within 30 seconds; ends a stream after five minutes. |
| Direct | `proxy: false` | Browser calls the API directly; API must allow CORS from docs domain. Use when headers cannot be forwarded by the proxy or requests must originate from the browser (cookie auth). `credentials: true` additionally sends cookies, authorization headers, TLS client certs. |

For a self-hosted clone: implement a `POST /_mintlify/api/request` forwarder, or default to direct. The request envelope format is not stated.

### 17.4 Prefill rules

`api.examples.prefill` (default false) only applies to endpoints with a base URL.

Parameters, first hit wins (prefill on): schema `x-default`; parameter `example`; first of parameter `examples`; schema `example`, then first of schema `examples`; schema `default`. With prefill off: only `x-default` and `default`. Empty strings never prefill; `0`/`false` prefill only when sourced from an example. `Authorization`, `Content-Type`, `Accept` header parameters never prefill from examples.

Request body: prefill on and body has own `example`/`examples`: fill from the selected example. Otherwise each field from `example` then `default`; strings with neither show placeholder `<string>`; `x-default` on body fields is NOT used. Prefill off: fields fill from `x-default` then `default`, only when the body has no example of its own and `examples.defaults` is not `required`.

Security scheme `x-default` always applies.

### 17.5 Response display

| Content-Type | Rendering |
|---|---|
| `image/*` | Inline image. |
| `audio/*` | Audio player. |
| `video/*` | Video player. |
| Other | Code block. |

Streaming media types: `text/event-stream`, `application/jsonl`, `application/x-ndjson`, `application/json-seq`, `multipart/mixed` (only if declared in the operation responses; requests with `multipart/form-data` body never stream). While streaming: panel shows `Streaming…`, send button becomes `Stop`; stop keeps received data and shows `Stream stopped`. Body displayed as plain text without JSON formatting. Ends: at 10 MB shows `Stream truncated at 10 MB`; premature close shows `Stream interrupted`.

### 17.6 State and deep links

Stated: playground remembers the Form vs JSON choice across endpoints; parameter anchors `#parameter-name` deep link (nested include parent path). Not stated: persistence of entered values/credentials, any query-string state, or URL scheme for playground state. Implementer choice.

## 18. Spec access, download, catalog

| Topic | Behaviour |
|---|---|
| Public serving | On sites without authentication, every JSON and YAML file in the repo is served at its repo path (e.g. `/openapi.json`), including unreferenced specs. `x-hidden`/`x-excluded` do not remove content from the served file. |
| Download option | Add `"download-spec"` to `contextual.options` in docs.json (alongside e.g. `copy`, `chatgpt`, `claude`) for a "Download API spec" menu item. One spec: that file; several: `api-specs.zip`. On authenticated sites only signed-in readers; file is unfiltered by user group. |
| API catalog | `download-spec` also publishes an RFC 9727 catalog at `/.well-known/api-catalog` linking each spec in docs.json. Without `download-spec`: 404. |

## 19. Validation and troubleshooting rules

CLI: `mint validate` (specs, pages, navigation), `mint validate --local-schema`, `mint openapi-check` (validates post-overlay), `mint dev --local-schema`.

| Symptom | Cause / rule |
|---|---|
| `Failed to load OpenAPI file "<url>" referenced by tab "<name>": <reason>` | Names the spec, referencing nav elements, and reason. Causes: unreachable/private host, auth-required URL, bad cert/DNS, transient 5xx/timeout, spec republished mid-build (partial body), missing referenced endpoint, validation errors. Fallback message if spec unknown: `Failed to generate OpenAPI pages for navigation`. Fix: commit spec to repo, or host publicly with valid TLS and full document. |
| All OpenAPI pages blank | Spec not found or invalid; wrong `openapi` path; version below 3.0. |
| One page blank | Misspelled `openapi` frontmatter: method/path mismatch (`/user/{id}` vs `/users/{id}`), wrong filename or short name. |
| Playground requests fail | Reverse proxy only allows GET; must allow POST to `/_mintlify/api/request`, or set `proxy: false` with CORS on the API. |
| Nav entries generate nothing | No default `openapi` on element; `openapi` is an array (only first used); child group not inheriting/setting spec; invalid spec. |
| Some operations missing | `x-hidden`; operations with validation errors may be skipped; explicit-listing mode suppresses auto-add. |
| Mixed nav broken | MDX file and nav entry for same operation (unsupported); non-operation entries treated as file paths; lowercase methods do not match. |
| MDX `openapi` value a list/non-string | Deployment fails. |
| Hard validation failures | Duplicate tag names, unknown `parent`, parent cycles (3.2); unmatched GraphQL selector; same spec with differing `overlays` lists; failed explicit overlay. |
| Soft warnings | GraphQL `url-collision` (does not fail). |
| Silent overwrites | Shared `directory` URL collisions; `x-hidden` colliding URL. |

## 20. Migration MDX to OpenAPI

Steps: (1) make spec valid; add `x-mint` to endpoints needing custom metadata/content; add `x-hidden` for endpoints to leave out of docs (the migration page says `x-hidden`; section 5.5 shows `x-excluded` is the one that creates no page). (2) Replace MDX endpoint references in navigation with `"METHOD /path"` entries under a group with default `openapi`, interleaved with regular pages. (3) Delete the obsolete MDX endpoint files.

Patterns: mixed navigation (generated plus authored pages); multiple versions as separate tabs each with its own `openapi` path (give each its own `directory`). Keep individual MDX pages for heavy custom content, unique layouts or experiments.

## 21. Gaps in the source

- Playground state persistence beyond the Form/JSON choice, query-string deep links, and proxy request envelope format.
- Generated example selection order when a schema has no example; whether `x-codeSamples` replaces or merges with generated samples.
- Default languages when `api.examples.languages` is unset.
- Ordering of tag groups and operations within a group in whole-spec mode.
- Meaning of `cobo` auth method; `x-mint-enum` value shape; `api.openapi.directory` vs navigation `directory` semantics (settings page says "directory to search", other pages say URL folder).
- Rendering details for deprecated, default, nullable, cookie parameters, and the exact label of the cookie section.
- `ParamField` location attributes beyond `path` and `body`.
- Contradiction: migration guide says `x-hidden` removes endpoints from docs, while the organize guide says `x-hidden` keeps the page and only `x-excluded` removes it; the latter is authoritative.
