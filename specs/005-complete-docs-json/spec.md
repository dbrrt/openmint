# Feature Specification: Complete `docs.json` configuration (A01)

**Feature Branch**: `005-complete-docs-json` (not created; work stays on `main` until the user asks for a branch)

**Created**: 2026-12-21

**Status**: Draft

**Input**: User description: "Parse and validate every docs.json key in the published schema, with the documented defaults, $ref file splitting, mint.json detection, and validation errors that name the key path and the accepted values."

## Parity Scope

**Roadmap entry**: A01 Configuration: complete `docs.json`

**References read**: `references/docs-json.md` (all sections 1-32), `references/navigation.md` section 14 (not re-read in full; navigation internals are A02), `references/theming.md` section 1 (theme names and versions).

**Surface area**: docs.json

**Tier**: required (part of the public authoring surface)

## User Scenarios & Testing

### User Story 1 - A valid Mintlify config loads unchanged (Priority: P1)

An author points OpenMint at an existing Mintlify project. Every key in the published schema is read, typed, and given its documented default. The site builds without edits to `docs.json`.

**Why this priority**: this is the entry condition for everything else. A02, A03, A05 and A06 read their settings from the parsed configuration.

**Independent Test**: load the minimum and the fuller example of `docs-json.md` section 31 and a fixture per top-level key; each loads with no diagnostics and the parsed values and defaults match the contract.

**Acceptance Scenarios**:

1. **Given** the minimum config (`theme`, `name`, `colors.primary`, `navigation`), **When** it is loaded, **Then** there are no diagnostics and every optional key reports its documented default.
2. **Given** the fuller example of section 31, **When** it is loaded, **Then** every key is available in the parsed configuration with the value written in the file.
3. **Given** `appearance` is absent, **When** loaded, **Then** `appearance.default` is `system` and `appearance.strict` is `false`.

---

### User Story 2 - A mistake is reported with its key path and the accepted values (Priority: P1)

An author makes a typo, a wrong type, an out-of-range value, a missing required key or an unknown key. The report names the exact key path (`styling.codeblocks.theme.light`) and says what was accepted.

**Why this priority**: the report is the only feedback authors get before deploying.

**Independent Test**: one invalid fixture per rule family (type, enum, pattern, length, range, required, unknown key, either-or forms); each yields a diagnostic with the path and the accepted values, and the build outcome (error or warning) follows the contract.

**Acceptance Scenarios**:

1. **Given** `"appearance": {"default": "auto"}`, **When** loaded, **Then** an error names `appearance.default` and lists `system`, `light`, `dark`.
2. **Given** `"colors": {"primary": "#12345678"}`, **When** loaded, **Then** an error names `colors.primary` and states the accepted form (`#` plus 3 or 6 hex digits).
3. **Given** a footer with 5 link columns, **When** loaded, **Then** an error names `footer.links` and states the maximum of 4.
4. **Given** several mistakes, **When** loaded, **Then** every mistake is reported in one run, in document order.

---

### User Story 3 - A configuration split across files is assembled (Priority: P2)

An author keeps `navigation` or `appearance` in separate JSON files and references them with `$ref`. The loader assembles one configuration before validating.

**Why this priority**: large projects rely on it; without it their config does not load.

**Independent Test**: fixtures for a nested include, sibling-key override on an object, siblings ignored on an array, an escaping path, a circular reference, and a missing file.

**Acceptance Scenarios**:

1. **Given** `"navigation": {"$ref": "./config/navigation.json"}`, **When** loaded, **Then** the referenced content is used as the `navigation` value.
2. **Given** `"appearance": {"$ref": "./config/appearance.json", "strict": true}`, **When** loaded, **Then** `strict` from the sibling wins over the same key in the file.
3. **Given** a `$ref` whose path leaves the project root, **When** loaded, **Then** an error names the key path of the reference and nothing outside the root is read.
4. **Given** `a.json` refers to `b.json` which refers to `a.json`, **When** loaded, **Then** an error reports the cycle.

---

### User Story 4 - An old `mint.json` project is recognised (Priority: P3)

An author runs OpenMint in a project that still has `mint.json` and no `docs.json`. OpenMint says so and explains how to migrate instead of failing with "no docs.json".

**Why this priority**: it is a common first contact for migrating teams, but the field mapping is not public, so only detection is possible now.

**Independent Test**: a directory with only `mint.json` gives a clear error; a directory with both uses `docs.json` and ignores `mint.json`.

**Acceptance Scenarios**:

1. **Given** only `mint.json`, **When** `openmint build` runs, **Then** it stops with a message that `mint.json` is deprecated, that `docs.json` is required, and how to produce it.
2. **Given** both files, **When** it runs, **Then** `docs.json` is used and no error is produced for `mint.json`.

### Edge Cases

- `docs.json` is not valid JSON or not an object: one error, no further validation.
- `$schema` is present with any URI value: accepted, no effect.
- A key allowed by the docs but absent from the schema (`packages`): accepted (see DV-001).
- `navigation.graphql`, `navigation.mcp`, `navigation.sdk`: always invalid in the schema; reported as errors.
- `version` and `themeVersion` both set: `version` wins, no diagnostic.
- `fonts` with top-level `family` and `heading`/`body`: `heading`/`body` ignored.
- `fonts.source` without `format`: error naming `fonts.source`.
- Bare Shiki theme name as `styling.codeblocks`: error (schema form), with a hint to wrap it as `{"theme": "<name>"}`.
- Empty strings where `minLength` applies, empty arrays where `minItems` applies.
- A language code that is a valid regional variant (`en-GB`, `es-419`, `pt-BR`) is accepted; `cn`/`jp` with a region are not.
- Very large `docs.json` or deep `$ref` chains: bounded depth, error rather than hang.

## Requirements

### Functional Requirements

- **FR-001**: The loader MUST read `docs.json` from the docs root, parse it as JSON (no comments), and report a non-object or invalid JSON as a single error.
- **FR-002**: The loader MUST resolve `$ref` per section 3 before validation: relative `.json` paths only, inside the project root, nested refs relative to the referencing file, cycles are errors, sibling keys shallow-merged over object targets and ignored for non-object targets.
- **FR-003**: The loader MUST validate every key path listed in the Parity Contract for type, enum, pattern, length, range, required and either-or form, using the schema as authority over prose.
- **FR-004**: Every diagnostic MUST carry the key path (dotted, array indices as `[n]`), the problem, and the accepted values or form; messages MUST NOT require reading the source to understand.
- **FR-005**: Validation MUST report all problems in one run, in document order, and MUST NOT stop at the first.
- **FR-006**: Required-key errors: `theme`, `name`, `colors`, `colors.primary`, `navigation` are required; a missing one is an error.
- **FR-007**: Documented defaults MUST be applied when a key is absent (Parity Contract "Default" column), and the parsed configuration MUST make the final value available to later stages.
- **FR-008**: Unknown keys MUST produce a warning naming the key path and the list of accepted sibling keys; the build continues (DV-002).
- **FR-009**: Keys whose schema variant is `not: {}` (`navigation.graphql`, `navigation.mcp`, `navigation.sdk`) MUST be reported as errors.
- **FR-010**: If `docs.json` is missing and `mint.json` exists, the build MUST stop with the mint.json message of User Story 4; if both exist, `docs.json` is used.
- **FR-011**: Navigation internals (container nesting rules, hidden/searchable handling, URL mapping) are NOT validated by this spec; only the top-level shape of `navigation` (exactly one primary container key; allowed siblings `global`, `directory`, and, for `languages`/`versions` entries, the documented extras) is. Full rules are A02.
- **FR-012**: The behaviour of keys that act on rendering (themes, fonts, background, thumbnails, banner, footer, contextual, integrations, api) is NOT delivered here; this spec delivers parsing, validation, defaults and availability to later stages. Each such key's behaviour belongs to the roadmap entry named in the Source column.
- **FR-013**: The existing build behaviour for sites that already load (keys read today) MUST NOT regress: the existing test suite and fixtures pass unchanged.
- **FR-014**: Loading MUST be deterministic and free of network access; URLs inside values (logo, fonts, specs) are stored, not fetched.

### Parity Contract

Common rules: strict objects (unknown key = warning, FR-008); "hex" = `^#([a-fA-F0-9]{6}|[a-fA-F0-9]{3})$`; "icon" = icon value type (PC-040). Sections refer to `references/docs-json.md`.

#### Root and identity

| ID | Identifier or rule | Kind | Type / accepted values | Default | Required behaviour | Source | Verified by |
|----|--------------------|------|------------------------|---------|--------------------|--------|-------------|
| PC-001 | `$schema` | key | string (uri) | `https://mintlify.com/docs.json` | tolerated, no runtime effect | 3 | fixture `root-schema` |
| PC-002 | `theme` | key | `mint` `maple` `palm` `willow` `linden` `almond` `aspen` `luma` `sequoia` | none (required) | missing or other value = error listing the nine | 4 | fixture `theme-enum` |
| PC-003 | `version` | key | integer 1-2 | `1` | out of range = error | 4 | fixture `version-range` |
| PC-004 | `themeVersion` | key | integer 1-2, deprecated alias | `1` | `version` wins when both set | 4 | fixture `version-alias` |
| PC-005 | `name` | key | string, minLength 1 | none (required) | missing = error; empty = error | 4 | fixture `name-required` |
| PC-006 | `description` | key | string | none | stored | 4 | fixture `identity` |
| PC-007 | `public` | key | boolean | not stated | stored; semantics in D11 specs | 4 | fixture `identity` |
| PC-008 | root unknown key | rule | any key outside the 32 root keys and `packages` | n/a | warning with accepted keys | 1 | fixture `unknown-root-key` |
| PC-009 | root property list | rule | `$schema` `api` `appearance` `background` `banner` `colors` `contextual` `description` `errors` `favicon` `fonts` `footer` `icons` `integrations` `interaction` `logo` `markdown` `metadata` `name` `navbar` `navigation` `public` `redirects` `search` `seo` `styling` `theme` `themeVersion` `thumbnails` `variables` `variations` `version` | n/a | all accepted | 1 | `parity_check.py --category docs_json_keys` + fixture per key |

#### Colors, logo, favicon, appearance, fonts, icons, background

| ID | Identifier or rule | Kind | Type / accepted values | Default | Required behaviour | Source | Verified by |
|----|--------------------|------|------------------------|---------|--------------------|--------|-------------|
| PC-010 | `colors` | key | object, required | none | missing = error | 5 | fixture `colors-required` |
| PC-011 | `colors.primary` | key | hex, required | none | invalid or missing = error | 5 | same |
| PC-012 | `colors.light`, `colors.dark` | key | hex | none; if only `primary` given it serves all roles | docs behaviour (not the inverted schema text) | 5 | fixture `colors-roles` |
| PC-013 | `logo` | key | string (minLength 3) or object `{light*, dark*, href}` | none | both forms accepted; object missing `light` or `dark` = error | 6 | fixture `logo-forms` |
| PC-014 | `logo.href` | key | string, absolute URL or `/` path | first page / homepage | stored | 6 | fixture `logo-forms` |
| PC-015 | `favicon` | key | string or object `{light*, dark*}` | none | both forms; no other keys | 6 | fixture `favicon-forms` |
| PC-016 | `appearance.default` | key | `system` `light` `dark` | `system` | enum error lists values | 7 | fixture `appearance` |
| PC-017 | `appearance.strict` | key | boolean | `false` | stored | 7 | fixture `appearance` |
| PC-018 | `fonts` form A | key | `{family*, weight, source, format}` | theme default | `weight` number (fractional ok); `source` min length 1; `format` `woff` `woff2`; `format` required when `source` is set | 8 | fixture `fonts-a` |
| PC-019 | `fonts.heading`, `fonts.body` | key | each a form A object | theme default | split form; top-level `family` present = `heading`/`body` ignored | 8 | fixture `fonts-b` |
| PC-020 | `icons.library` | key | `fontawesome` `lucide` `tabler`; `library` required inside `icons` | `fontawesome` | enum error | 9 | fixture `icons` |
| PC-021 | `background.decoration` | key | `gradient` `grid` `windows` | none | enum error | 10 | fixture `background` |
| PC-022 | `background.color.light`, `.dark` | key | hex | tinted gray when unset | stored | 10 | fixture `background` |
| PC-023 | `background.image` | key | string or `{light*, dark*}` | none | both forms; object missing a side = error | 10 | fixture `background` |

#### Styling, thumbnails

| ID | Identifier or rule | Kind | Type / accepted values | Default | Required behaviour | Source | Verified by |
|----|--------------------|------|------------------------|---------|--------------------|--------|-------------|
| PC-030 | `styling.eyebrows` | key | `section` `breadcrumbs` | `section` | enum error | 11 | fixture `styling` |
| PC-031 | `styling.latex` | key | boolean | unset = auto-detect | tri-state kept (unset/true/false) | 11 | fixture `styling` |
| PC-032 | `styling.codeblocks` | key | `"system"` `"dark"` or object | `"system"` | any other bare string = error with the wrap hint | 11 | fixtures `codeblocks-*` |
| PC-033 | `styling.codeblocks.theme` | key | one of the 59 Shiki names (list in section 11, including `css-variables`) or `{light*, dark*}` of those names | none | unknown name = error listing nearest accepted names | 11 | fixture `codeblocks-theme` |
| PC-034 | `styling.codeblocks.languages.custom` | key | array of strings (paths to TextMate grammar JSON) | none | stored; file existence checked as a warning | 11 | fixture `codeblocks-lang` |
| PC-035 | `thumbnails.preset` | key | `classic` `headline` `minimal` `ruled` `split` `sheet` `frame` | v1 none, v2 `ruled` | enum error | 12 | fixture `thumbnails` |
| PC-036 | `thumbnails.appearance` | key | `light` `dark` | site scheme | enum error | 12 | same |
| PC-037 | `thumbnails.surface` | key | `brand` `neutral` | `brand` | enum error | 12 | same |
| PC-038 | `thumbnails.background` | key | string | none | stored | 12 | same |
| PC-039 | `thumbnails.fonts` | key | `{family*, source, format}`, format `woff` `ttf` `otf` (not `woff2`) | none | `family` required; `format` required with `source` | 12 | same |
| PC-039a | `thumbnails.eyebrow` | key | `source` `group` `tab` `dropdown` `anchor` `language` `product` `version` `item` `none` (default `group`); `style` `plain` `bar` `pill`; `color` hex | per section | enum errors | 12 | same |
| PC-039b | thumbnail override object (page frontmatter and navigation items) | rule | keys `preset` `appearance` `surface` `background` `eyebrow` (string literal); invalid values ignored | none | validated here for shape; applied by A03/A02/A06 | 12 | fixture `thumbnail-override` |
| PC-040 | icon value type | rule | string, or `{name*, style, library}`; `style` one of `brands` `duotone` `light` `regular` `sharp-duotone-solid` `sharp-light` `sharp-regular` `sharp-solid` `sharp-thin` `solid` `thin`; `library` `fontawesome` `lucide` `tabler` | none | shared validator used by every icon field | 9 | fixture `icon-forms` |

#### Navigation top-level shape (internals in A02)

| ID | Identifier or rule | Kind | Type / accepted values | Default | Required behaviour | Source | Verified by |
|----|--------------------|------|------------------------|---------|--------------------|--------|-------------|
| PC-050 | `navigation` root | rule | object with exactly one of `products` `languages` `versions` `tabs` `dropdowns` `anchors` `groups` `pages` | none (required) | zero or several = error naming the keys found | 13 | fixture `nav-root` |
| PC-051 | `navigation.global` | key | object with `tabs` `anchors` `dropdowns` `languages` `versions` `products`, entries per section 13 table (required `href` and name key) | none | shape errors with path | 13 | fixture `nav-global` |
| PC-052 | `navigation.directory` | key | `none` `accordion` `card` | none | enum error | 13 | fixture `nav-root` |
| PC-053 | `navigation.graphql`, `.mcp`, `.sdk` | rule | always invalid | n/a | error | 13 | fixture `nav-not-allowed` |
| PC-054 | language code | rule | enum of section 13 plus regional variants (`xx-YY`, `es-419`, not `cn`/`jp` with region) | n/a | accepted/rejected accordingly | 13 | fixture `language-codes` |
| PC-055 | `navigation.versions[].basePath`, `.tag`, `.default`, `.icon` | key | string, string, boolean, icon | `default`: first entry when none flagged | stored | 13 | fixture `nav-versions` |
| PC-056 | per-language `banner`, `footer`, `navbar` | key | same shapes as PC-070..PC-082 | global values | validated with the language path | 13 | fixture `nav-language-chrome` |
| PC-057 | `directory` (root); group `boost`, `thumbnail`, and item keys `align`, `searchable` | key | enum; number; override object | none | `directory` validated here (`nav-root`). The item keys live inside nested containers and are validated by A02 (FR-011) | 13 | `directory`: fixture `nav-root`; item keys: A02 |

#### Chrome: navbar, footer, banner, interaction, contextual

| ID | Identifier or rule | Kind | Type / accepted values | Default | Required behaviour | Source | Verified by |
|----|--------------------|------|------------------------|---------|--------------------|--------|-------------|
| PC-070 | `navbar.links[]` | key | github `{type, href*, label, icon}`, discord same, standard `{href*, label*, icon, type any string}` | none | variant required keys per section 14 | 14 | fixture `navbar-links` |
| PC-071 | `navbar.primary` | key | `{type: button, label*, href*}` or `{type: github/discord, href*, label}` | none | variant errors | 14 | fixture `navbar-primary` |
| PC-072 | `footer.socials` | key | object; keys only `x` `website` `facebook` `youtube` `discord` `slack` `github` `linkedin` `instagram` `hacker-news` `medium` `telegram` `twitter` `x-twitter` `earth-americas` `bluesky` `threads` `reddit` `podcast`; values URIs | none | other key = error listing allowed | 15 | fixture `footer-socials` |
| PC-073 | `footer.links` | key | array, 1 to 4 columns of `{header (min 1), items*: [{label*, href*}] (min 1)}` | none | counts enforced | 15 | fixture `footer-links` |
| PC-074 | `banner.content` | key | string, min 1, required when `banner` present | none | missing = error | 16 | fixture `banner` |
| PC-075 | `banner.dismissible` | key | boolean | `false` | stored | 16 | same |
| PC-076 | `banner.type` | key | `info` `warning` `critical` | `info` | enum error | 16 | same |
| PC-077 | `banner.color` | key | `{light, dark}` hex; bare string invalid | none | bare hex = error | 16 | same |
| PC-078 | `interaction.drilldown` | key | boolean | theme default | tri-state kept | 17 | fixture `interaction` |
| PC-079 | `contextual.options` | key | array of `copy` `view` `assistant` `download-pdf` `download-spec` `chatgpt` `claude` `perplexity` `grok` `aistudio` `devin` `windsurf` `mcp` `add-mcp` `cursor` `vscode` `devin-mcp` or custom object; required when `contextual` present | none | unknown value = error listing accepted | 18 | fixture `contextual` |
| PC-080 | custom contextual option | rule | `{title*, description*, icon, href*}` where `href` is string or `{base*, query: [{key*, value*}]}` | none | shape; placeholders `$page` `$path` `$mcp` kept verbatim | 18 | same |
| PC-081 | `contextual.display` | key | `header` `toc` | `toc` on `willow` with `version` 2, else `header` | default computed from theme and version | 18 | same |

#### Redirects, errors, variables, variations, packages

| ID | Identifier or rule | Kind | Type / accepted values | Default | Required behaviour | Source | Verified by |
|----|--------------------|------|------------------------|---------|--------------------|--------|-------------|
| PC-090 | `redirects[]` | key | `{source*, destination*, permanent}` | `permanent: true` | missing source/destination = error; matching in A03 | 19 | fixture `redirects` |
| PC-091 | `errors` | key | requires `404` when present | none | missing `404` = error | 20 | fixture `errors` |
| PC-092 | `errors.404.redirect`, `.title`, `.description` | key | boolean, string, string (MDX allowed) | `redirect: true` when `errors.404` set | default applied | 20 | same |
| PC-093 | `variables` | key | object, all values strings | none | non-string value = error with path; name charset: accept letters, digits, `-`, `_`, `.` | 21 | fixture `variables` |
| PC-094 | `variations` | key | `{options*: [{id*, label*}]}` min 1 item | none | first option is default | 22 | fixture `variations` |
| PC-095 | `packages` | key | `{css: [string], provider: string, registries: {scope: url}, ssr: boolean}` | `ssr: true` | accepted though not in the schema (DV-001) | 23 | fixture `packages` |

#### Metadata, markdown, SEO, search

| ID | Identifier or rule | Kind | Type / accepted values | Default | Required behaviour | Source | Verified by |
|----|--------------------|------|------------------------|---------|--------------------|--------|-------------|
| PC-100 | `metadata.timestamp` | key | boolean | `false` | stored | 24 | fixture `metadata` |
| PC-101 | `markdown.schema` | key | boolean | `true` | stored | 25 | fixture `markdown` |
| PC-102 | `markdown.instructions` | key | string or array of strings | none | both forms; arrays kept as lines | 25 | same |
| PC-103 | `seo.indexing` | key | `navigable` `all` | `navigable` | enum error | 26 | fixture `seo` |
| PC-104 | `seo.metatags` | key | object, non-empty string values | none | empty value = error | 26 | same |
| PC-105 | `seo.paths[]` | key | `{path*, metatags*}`, path min 1, no leading or trailing `/`, unique per entry | none | duplicate or slash error | 26 | same |
| PC-106 | `seo.organization` | key | `{id (uri), name, legalName, url (uri), logo (uri), sameAs [uri]}` | derived | shape | 26 | same |
| PC-107 | `seo.trailingSlash` | key | boolean | `false` | stored | 26 | same |
| PC-108 | `search.prompt` | key | string | none | stored | 27 | fixture `search` |

#### API

| ID | Identifier or rule | Kind | Type / accepted values | Default | Required behaviour | Source | Verified by |
|----|--------------------|------|------------------------|---------|--------------------|--------|-------------|
| PC-110 | `api.openapi` | key | string, array of string or object, or object `{source*, directory, slug (summary/operationId), overlays [string]}` | none | all forms; `directory` with leading `/` = error | 28 | fixture `api-openapi` |
| PC-111 | `api.asyncapi` | key | string, array of string, or `{source*, directory}` | none | forms | 28 | same |
| PC-112 | `api.playground.display` | key | `interactive` `simple` `none` `auth` | `interactive` | enum | 28 | fixture `api-playground` |
| PC-113 | `api.playground.proxy`, `.credentials` | key | booleans | `true`, `false` | stored | 28 | same |
| PC-114 | `api.params.expanded` | key | `all` `closed` | `closed` | enum | 28 | fixture `api-params` |
| PC-115 | `api.params.post` | key | array of string | none | stored | 28 | same |
| PC-116 | `api.optional` | key | `collapsed` `expanded` `static` | `collapsed` | enum | 28 | same |
| PC-117 | `api.url` | key | `full` | none | enum | 28 | same |
| PC-118 | `api.examples.languages`, `.defaults`, `.prefill`, `.autogenerate` | key | array of string; `required` `all`; boolean; boolean | none; `all`; `false`; `true` | defaults applied | 28 | fixture `api-examples` |
| PC-119 | `api.mdx.auth.method`, `.name`, `api.mdx.server` | key | `bearer` `basic` `key` `cobo`; string; uri or array of uri | none | enum, forms | 28 | fixture `api-mdx` |

#### Integrations

| ID | Identifier or rule | Kind | Type / accepted values | Default | Required behaviour | Source | Verified by |
|----|--------------------|------|------------------------|---------|--------------------|--------|-------------|
| PC-120 | `integrations.adobe` `.amplitude` `.clarity` `.fathom` `.heap` `.logrocket` `.pirsch` `.clearbit` `.koala` | key | required fields `launchUrl`(uri) `apiKey` `projectId` `siteId` `appId` `appId` `id` `publicApiKey` `publicApiKey`(min 2) | none | missing required field = error with path | 29 | fixture `integrations-simple` |
| PC-121 | `integrations.ga4.measurementId`, `.gtm.tagId` | key | string, pattern `^G` | none | pattern error | 29 | fixture `integrations-ids` |
| PC-122 | `integrations.hightouch`, `.hotjar`, `.mixpanel`, `.plausible`, `.posthog`, `.segment` | key | `{writeKey*, apiHost}`; `{hjid*, hjsv*}`; `{projectToken*, region us/eu/in (default us), options object}`; `{domain*, server}`; `{apiKey* (^phc_), apiHost (uri), sessionRecording (default true), cookieless always/on_reject}`; `{key*, cdnUrl (default https://cdn.segment.com)}` | per column | shape and defaults | 29 | fixture `integrations-complex` |
| PC-123 | `integrations.frontchat.snippetId`, `.intercom.appId` | key | string, minLength 6 | none | length error | 29 | fixture `integrations-chat` |
| PC-124 | `integrations.onetrust` | key | `{domainScript* (min 1), categoryId (min 1, default C0002), scriptSource (uri, default https://cdn.cookielaw.org/scripttemplates/otSDKStub.js)}` | per column | defaults | 29 | fixture `integrations-privacy` |
| PC-125 | `integrations.transcend` | key | `{bundleId* (^[a-zA-Z0-9_-]+$), analyticsPurpose (1-100, default Analytics)}` | per column | pattern, defaults | 29 | same |
| PC-126 | `integrations.telemetry.enabled`, `.cookies.key`, `.cookies.value` | key | boolean, strings | `telemetry.enabled` not stated | stored; telemetry is never sent (DV-003) | 29 | fixture `integrations-platform` |
| PC-127 | unknown integration key | rule | any other child of `integrations` | n/a | warning with accepted list | 29 | fixture `integrations-unknown` |

#### Loader

| ID | Identifier or rule | Kind | Type / accepted values | Default | Required behaviour | Source | Verified by |
|----|--------------------|------|------------------------|---------|--------------------|--------|-------------|
| PC-130 | `$ref` in any object | rule | relative `.json` path inside project root | n/a | replaced before validation | 3 | fixture `ref-basic` |
| PC-131 | `$ref` siblings | rule | object target: shallow merge, siblings win; non-object target: siblings ignored | n/a | per section 3 | 3 | fixtures `ref-siblings-object`, `ref-siblings-array` |
| PC-132 | `$ref` nested | rule | relative to the referencing file | n/a | per section 3 | 3 | fixture `ref-nested` |
| PC-133 | `$ref` cycle, escape, missing, invalid JSON | rule | n/a | n/a | error naming the key path and file | 3 | fixtures `ref-cycle`, `ref-escape`, `ref-missing`, `ref-invalid` |
| PC-134 | `mint.json` detection | rule | file present, `docs.json` absent | n/a | error with migration text (DV-004) | 3 | fixture `mint-only` |
| PC-135 | diagnostics format | rule | path, problem, accepted values | n/a | FR-004 | 1 | all invalid fixtures |

### Deviations from Mintlify

| ID | What differs | Mintlify behaviour | OpenMint behaviour | Reason |
|----|--------------|--------------------|--------------------|--------|
| DV-001 | `packages` key | rejected by a strict schema validator; documented in prose | accepted and validated by its documented shape | upstream ambiguity: docs and schema disagree; the docs describe the feature |
| DV-002 | unknown keys | schema `additionalProperties: false` rejects | warning with key path and accepted keys; build continues | upstream ambiguity: reference recommends warn; avoids blocking migration on a new upstream key |
| DV-003 | `integrations.telemetry` | toggles the vendor's telemetry and feedback | stored only; OpenMint sends no telemetry (constitution III) | self-hosting |
| DV-004 | `mint.json` | CLI converts it to `docs.json` | detected, build stops with instructions; no conversion | upstream ambiguity: field mapping is not public; deferred (a later spec may add a converter) |
| DV-005 | `navbar.links` `github`/`discord` live counts, `contextual` hosted options (`assistant`, MCP ones, `download-pdf`) | fetched or hosted | accepted and stored; counts and hosted actions are not provided | self-hosting; behaviour in A06 and A10 |

| DV-006 | the renderer's theme version when `version` is unset | theme version 1 | still treated as 2 until A06 implements the version 1 look; `Config.get("version")` returns the documented default `1` | deferred (A06) |
| DV-007 | required keys missing in an existing project | n/a | `theme`, `name`, `colors.primary` and `navigation` were tolerated with defaults before this spec; they are now errors, as in Mintlify | parity (FR-006) |

### Key Entities

- **Configuration**: the assembled, validated, defaulted view of `docs.json` after `$ref` resolution. Consumed by every later stage.
- **Diagnostic**: severity (error or warning), key path, problem, accepted values.
- **Include graph**: the set of files that contributed to the configuration, used for rebuild-on-change and for reporting cycle paths.

## Success Criteria

### Measurable Outcomes

- **SC-001**: Every key path printed by `scripts/schema_keys.py .openmint/upstream/docs.schema.json --paths` is either read or rejected on purpose; the check reports zero unaccounted paths.
- **SC-002**: The minimum and fuller examples of section 31 load with zero diagnostics.
- **SC-003**: Each invalid fixture produces a diagnostic whose message contains the key path and the accepted values; 100% of the fixtures pass.
- **SC-004**: `parity_check.py --category docs_json_keys` rises from 84/139 and total required coverage does not decrease. The keys that live only inside nested navigation items (`align`, `boost`, `searchable`, `thumbnail`) are counted when A02 lands, so the target here is 135 of 139.
- **SC-005**: A project with a 3-file `$ref` split builds byte-identically to the same configuration in one file.
- **SC-006**: All existing tests and fixture sites still build unchanged (FR-013).

## Assumptions

- The published schema (`.openmint/upstream/docs.schema.json`, fetched by `scripts/fetch_upstream.sh`) is available to developers for verification; the shipped binary embeds its own rules and does not fetch anything.
- Behaviour of a key (what the banner looks like, what a redirect does) is delivered by the roadmap entry in the Source column, not by A01; A01 guarantees the value is parsed, validated and defaulted.
- Where docs and schema disagree (reference sections 32.1 to 32.17) the schema is authority for validation and the docs for behaviour, with the choice recorded in the Parity Contract.
- Error versus warning: type, enum, pattern, range, required and either-or violations are errors; unknown keys and missing referenced files for optional assets are warnings.
- Variable names accept the wider character set (letters, digits, `-`, `_`, `.`).
- Implementation status (2026-12-22): delivered on `main` in `src/docs_ref.zig` (`$ref`), `src/docs_schema.zig` (rules, defaults, `get`), `src/config.zig` (`parseValue`, `Config.get`) and `src/pipeline.zig` (loader, `mint.json`). Not yet delivered: the fixture directory (tests are table-driven inline in `docs_schema.zig` and `docs_ref.zig`).
- Dependencies: none beyond the existing build pipeline; A02, A03, A05, A06 depend on this spec.
