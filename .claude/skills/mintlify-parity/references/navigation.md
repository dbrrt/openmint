# Navigation model (docs.json `navigation`)

Scope: the shape, nesting rules and runtime behaviour of the `navigation` object, plus the navigation-adjacent keys (`navbar`, `footer`, `banner`, `interaction`, `styling.eyebrows`, per-language chrome). Page files and frontmatter are in `pages.md`; OpenAPI page generation is covered elsewhere.
Sources: /organize/navigation, /organize/settings-structure, /organize/hidden-pages, /organize/pages, /organize/related-pages, /guides/internationalization, /guides/custom-layouts.

Notation: "not stated" means the source gives no value or rule; an implementer must choose and document it.

## Contents
1. Big picture
2. Page entries
3. Element reference (groups, tabs, menus, anchors, dropdowns, products, versions, languages, global)
4. Nesting rules and matrix
5. Common fields (icon, tag, hidden, href, directory, openapi, sdk)
6. Path to URL to file mapping
7. Active-element resolution
8. Defaults: first/default, expanded, drilldown
9. Hidden elements and search interaction
10. Version link stability (`basePath`)
11. Languages: codes, routing, per-language chrome
12. Breadcrumbs, prev/next, sidebar titles
13. Navbar, footer, banner
14. Validation rules to enforce
15. Gaps

## 1. Big picture

`docs.json` has a required top-level `navigation` object. It holds exactly one **primary division** array at its root (one of `groups`, `pages`, `tabs`, `anchors`, `dropdowns`, `products`, `versions`, `languages`) and may additionally hold `global` and `directory`. Other divisions are nested inside the primary one. Each element can contain only ONE kind of child collection at a given level (a tab may hold `anchors` or `groups`, never both side by side). Mixing fails schema validation (`mint validate` catches it).

Rendering model:
- Sidebar: tree of groups and pages for the currently selected tab/anchor/dropdown/product/version/language.
- Top navbar row: tabs (horizontal), plus navbar links/primary button.
- Sidebar top: anchors (persistent links) and dropdowns (expandable switcher).
- Products render as a product switcher; versions and languages render as selector dropdowns.

## 2. Page entries

A `pages` array holds entries, each either:
- a string: path to a page file without extension (example `"guides/setup"`); the source also shows entries that include an extension (`"guides/hidden-page.mdx"`), so accept both;
- an object: a nested group (has `group` + `pages`);
- an OpenAPI/AsyncAPI endpoint string such as `"GET /users"` when an `openapi` spec is in scope (see section 5);
- not stated: whether an external URL string is allowed directly; external links are done via a page whose frontmatter has `url` (see `pages.md`) or via `href` on tab/anchor/dropdown/product/menu item.

Order in the array is sidebar order. A page file not listed anywhere is "hidden by omission" (reachable by URL, excluded from nav, search, sitemap, llms.txt; see section 9).

## 3. Element reference

Every element below is an object in an array. The first key (bold) is the required label key.

### 3.1 group (in `groups`, or inline in any `pages` array)

| key | type | default | behaviour |
|---|---|---|---|
| `group` | string | required | Sidebar section title. |
| `pages` | array | required | Page strings and nested group objects. |
| `icon` | string or object | none | Icon beside the title. |
| `tag` | string | none | Badge text beside the group title (example "NEW"). |
| `root` | string (page path) | none | Page opened when the group title is clicked. Works on top-level and nested groups. The breadcrumb entry for the group links to it; groups without `root` render as plain text in breadcrumbs. |
| `expanded` | boolean | collapsed (false) | Default state of a nested group. See section 8. |
| `hidden` | boolean | not stated (treated false) | Removes group from rendered nav; pages beneath leave search/sitemap/AI context unless `searchable: true` or `seo.indexing: "all"`. |
| `searchable` | boolean | not stated | On a hidden group/tab: keeps descendants in search, sitemap, AI context, MCP search, and omits the noindex meta tag. |
| `directory` | `"none" \| "accordion" \| "card"` | `"none"` | Auto listing of children on the group's `root` page. Inherited. |
| `openapi` | string or array | inherit | Default spec for endpoint entries beneath. |

### 3.2 tab (in `tabs`)

| key | type | default | behaviour |
|---|---|---|---|
| `tab` | string (min length 1) | required | Label in the horizontal top bar. |
| `icon` | string or object | none | |
| `hidden` | boolean | not stated | Hide the tab from the bar. |
| `href` | string (uri/path) | none | External or internal destination; makes the tab a link rather than a section. (In the `global` schema `href` is marked required; for a normal tab it is optional when child content exists.) |
| `menu` | array of menu items | none | Dropdown items inside the tab (3.3). |
| `groups` / `pages` / `anchors` / `dropdowns` / `products` / `versions` / `languages` | arrays | none | Exactly one child collection (see matrix). |
| `sdk` | object | none | SDK reference generation: `format` (`typedoc`, `docfx`, `javadoc`, `sphinx`, `phpdoc`, `go`), `source` (path or HTTPS URL to the artifact), optional `directory` (URL prefix for generated pages). Generates groups and pages for every class, interface, module and function. |
| `openapi`, `directory`, `searchable` | | | as for groups. |

Each tab has its own URL path prefix (tabs "create separate URL paths"); the exact prefix derivation is not stated beyond page paths themselves.

### 3.3 menu item (in a tab's or product's `menu`)

A menu renders as a dropdown/multi-column flyout from that tab (or product-switcher entry).

| key | type | default | behaviour |
|---|---|---|---|
| `item` | string | required | Label. |
| `icon` | string or object | none | |
| `description` | string | none | Secondary text under the label. |
| `href` | string | none | External link item. |
| `pages` / `groups` / `tabs` / `anchors` / `dropdowns` / `products` / `languages` / `versions` | arrays | none | One child collection; "any navigation division" is allowed so the column renders the same nested navigation. |

### 3.4 anchor (in `anchors`)

Persistent items at the top of the sidebar.

| key | type | default | behaviour |
|---|---|---|---|
| `anchor` | string (min 1) | required | Label. |
| `icon` | string or object | none | |
| `color` | object `{light, dark}` | none | Hex strings starting with `#`; colours the anchor icon per theme. |
| `hidden` | boolean | not stated | |
| `href` | string | none | External URL or internal path; an anchor with only `href` is a pure link. |
| children | one of groups/pages/... | none | Anchor owning its own sidebar tree. |

### 3.5 global anchors / global navigation (`navigation.global`)

`navigation.global` is an object whose collections (`tabs`, `anchors`, `dropdowns`, `languages`, `versions`, `products`, same item shapes with required `href`) appear on EVERY page and locale regardless of the active section. Global anchors accept external URLs and relative internal paths (example `"href": "/changelog"`). `global.*` item schema: label key + `icon` + `hidden` + `href` (required); anchors add `color`; languages add `default`; products add `description`.

### 3.6 dropdown (in `dropdowns`)

Expandable switcher at the top of the sidebar; each item routes to a section.

| key | type | default | behaviour |
|---|---|---|---|
| `dropdown` | string (min 1) | required | Label. |
| `icon` | string or object | none | |
| `hidden` | boolean | not stated | |
| `href` | string | none | External link entry. |
| children | one collection | none | |

### 3.7 product (in `products`)

Each product is a "full site" under one project, selected via a product switcher.

| key | type | default | behaviour |
|---|---|---|---|
| `product` | string | required | Label. |
| `description` | string | none | Shown in the switcher entry. |
| `icon` | string or object | none | |
| `href` | string | none | External product site link. |
| `menu` | array of menu items | none | Renders the switcher entry as a multi-column dropdown. |
| `hidden` | boolean | not stated | |
| children | one collection (tabs, groups, pages, versions...) | none | |

### 3.8 version (in `versions`)

| key | type | default | behaviour |
|---|---|---|---|
| `version` | string (min 1) | required | Label in selector (examples: `"1.0.0"`, `"v2"`, `"2026_03"`). |
| `default` | boolean | first entry is default | Marks default; explicit `default: true` overrides array order. |
| `tag` | string | none | Badge in the selector ("Latest", "Recommended", "Beta", "Deprecated"). |
| `icon` | string or object | none | Icon beside version name. |
| `basePath` | string | not stated | Folder that holds this version's pages; `""` means site root. See section 10. |
| `hidden` | boolean | not stated | Excludes the version and every page under it from nav, search, sitemap, indexing and AI context. Versions do NOT support `searchable: true`. Hiding the only/all-pages version empties search. |
| `href` | string | none | (global schema) link to an external version. |
| children | any navigation fields | none | |

### 3.9 language (in `languages`)

| key | type | default | behaviour |
|---|---|---|---|
| `language` | locale code enum | required | See section 11. |
| `default` | boolean | first entry | Overrides array order. |
| `hidden` | boolean | not stated | Hide from the switcher. |
| `banner` | object | inherit global | Same shape as top-level `banner`. |
| `footer` | object | inherit global | Same shape as top-level `footer`. |
| `navbar` | object | inherit global | Same shape as top-level `navbar`. |
| `href` | string | none | (global schema) external language version. |
| children | any navigation fields | none | Full nav tree for the language. |

## 4. Nesting rules and matrix

Rules:
1. One root primary division. Any division may be root.
2. At each level one element holds one child collection type.
3. `pages` entries can be page strings, endpoint strings, or group objects; groups nest to unbounded depth (depth limit not stated).
4. `global` is a sibling of the primary division and is independent of it.

Matrix: "Y" means the row element may directly contain the column collection (shown by source examples or the text "any other navigation fields"/"any navigation division"). "?" means plausible but not demonstrated.

| container \ child | pages | groups | tabs | anchors | dropdowns | products | versions | languages | menu |
|---|---|---|---|---|---|---|---|---|---|
| root `navigation` | Y | Y | Y | Y | Y | Y | Y | Y | - |
| group | Y (pages incl. nested groups) | via `pages` | - | - | - | - | - | - | - |
| tab | Y | Y | - | Y | ? | ? | ? | ? | Y |
| anchor | Y | Y | ? | - | ? | ? | ? | ? | ? |
| dropdown | Y | Y | ? | ? | - | ? | ? | ? | ? |
| product | Y | Y | Y | ? | ? | - | Y | ? | Y |
| version | Y | Y | Y | Y | ? | ? | - | ? | ? |
| language | Y | Y | Y | Y | Y | Y | Y | - | ? |
| menu item | Y | Y | Y | Y | Y | Y | Y | Y | - |

Demonstrated nestings: tabs>anchors>groups; tabs>menu>(groups|pages); products>tabs>(menu|groups|pages); products>versions>pages; versions>tabs>(groups|pages); languages>(groups|banner|footer|navbar); products>menu. The source says language and version entries "can contain any other navigation fields". Recommended implementation: a recursive schema where each container accepts exactly one child collection from the set of all divisions except itself and its ancestors, and reject duplicates in an ancestor chain.

## 5. Common fields

- `icon`: string (icon name from the library in `icons.library`: Font Awesome, Lucide or Tabler; single emoji; external URL; or project file path) or object `{name (required), style, library}`. `style` enum: `regular`, `solid`, `light`, `thin`, `sharp-solid`, `sharp-regular`, `sharp-light`, `sharp-thin`, `sharp-duotone-solid`, `duotone`, `brands`. `library` enum: `fontawesome`, `lucide`, `tabler`. Page frontmatter uses a separate `iconType` (see pages.md).
- `tag`: free text badge. Allowed on groups and versions (and pages via frontmatter).
- `hidden`: boolean on group, tab, anchor, dropdown, version, language, product.
- `href`: string; absolute URL or root-relative path. External links are plain `href` entries on tab/anchor/dropdown/product/menu item. External links should open in a new tab (stated for related-page links; not stated for nav).
- `directory`: settable on `navigation` itself and any element (tab, anchor, dropdown, product, version, language, group). Inherits to descendants; any descendant overrides. Only groups that have a `root` page render a listing, below the root page body. `accordion`: child pages in a collapsible list grouped by section. `card`: horizontal card layout.
- `openapi`: string path (or URL) to a spec, settable on any element; children inherit unless they set their own. With `openapi` and NO `pages`, pages for ALL endpoints are generated automatically; list endpoints explicitly in `pages` to restrict. Endpoint entries use the form `"METHOD /path"` (examples `GET /users`, `POST /products`). A nested group may switch to a different spec with its own `openapi`. (AsyncAPI keys are not named in these pages; see API pages reference.) Pages can also bind to endpoints via frontmatter `openapi` / `api`.
- `sdk`: tab-only, see 3.2.

## 6. Path to URL to file mapping

- A `pages` string is a path relative to the docs root, no leading slash, extension optional. File on disk: `<path>.mdx` (`.md` also supported). Example: `"guides/setup"` is `guides/setup.mdx`.
- URL: `/<path>` on the site domain (example `guides/hidden-page` is `docs.yoursite.com/guides/hidden-page`). The path mirrors the file path, so renaming a file changes its URL (redirects exist for this; see pages.md). A sidebar title change does not alter the URL in this model although the redirects page hints otherwise; treat URL as derived from file path.
- `index` is the site/section home page (examples use `"index"` as first page). Whether `foo/index` maps to `/foo` is not stated.
- Site may be served on a custom subpath; the OAuth callback docs confirm subpath awareness. Subpath config key is not in these pages.
- With languages, each language's files live in a locale directory (`es/index`) and its URL is `/es/index`-style; paths must be unique across languages.
- Group `root`, related-page paths, redirect sources/destinations and `href` all use leading-slash root-relative URLs, while `pages` entries do not.
- Files excluded by `.mintignore` cannot be navigated to even if listed (links appear broken).
- Navigation entries that point to non-existent files: behaviour not stated (`mint validate` / `mint broken-links` are the tooling).

## 7. Active-element resolution

The source does not give an algorithm. Inferred contract an implementer should follow:
1. Match the request path against the page set of the whole tree (locale directory prefix included) to find the page node.
2. The active language, version, product, tab, anchor, dropdown, menu item and group are the ancestors of that node.
3. If the page node is in no navigation (hidden by omission, or under a hidden element), no ancestors can be derived: sidebars, dropdowns and tabs "may appear empty or shift layout" (stated), so render a neutral layout.
4. A visitor who explicitly picks a language gets that choice remembered and auto-routing stops (stated).
5. A link to another version's content (see section 10) is rewritten to the reader's current version.
6. Duplicate page paths in several branches make resolution ambiguous; the source calls duplicated paths across languages "undefined behavior", so reject duplicates at validation time.

## 8. Defaults

- Default version: first in `versions`, unless one has `default: true`.
- Default language: first in `languages`, unless one has `default: true`.
- Expanded: `expanded: true` expands a nested group by default; `false`/omitted collapses it. Theme v1: `expanded` affects only nested groups; top-level groups are always expanded. Theme v2: readers can collapse top-level groups; they start expanded. (Theme versions are specified in the theming reference.)
- `interaction.drilldown` (boolean, unset by default):
  - `true`: selecting a group always navigates to its first page.
  - `false`: only expands/collapses.
  - unset: expanding a group navigates to its first page, except in the small-screen navigation menu where groups only navigate when `drilldown` is `true`.
  - A group with `root` navigates to the root page on title click.
- `styling.eyebrows` (in `styling`, not `navigation`): `"breadcrumbs"` shows the full navigation path above the title; `"section"` shows only the parent section; default depends on theme (some themes on, others off).

## 9. Hidden elements and search interaction

| Mechanism | Sidebar | Search | Sitemap | Engine indexing | AI context | llms.txt |
|---|---|---|---|---|---|---|
| page `hidden: true` | hidden | no | no | no (noindex meta) | no | no |
| page not in navigation | hidden | no | no | still indexable if crawler finds it (only sitemap excluded) | no | no |
| page `noindex: true` | visible | no | no | no | no | no |
| page `searchable: false` | visible | no | yes | yes | no | yes |
| `searchable: true` on hidden tab/group | hidden | yes | yes | yes | yes | yes |
| `seo.indexing: "all"` | hidden | yes | yes | yes | yes | yes |

- Hidden element (`hidden: true` on tab/group/version/anchor/dropdown/language/product): removed from navigation; descendants behave like hidden pages. A page's own `hidden: true` always wins over an ancestor's `searchable: true`.
- Hidden is not access control; anyone with the URL can read it.
- `seo.indexing: "all"` (docs.json) includes every hidden page globally.

## 10. Version link stability (`basePath`)

Purpose: authors write links to the default version; the platform rewrites them to the same relative path inside the reader's current version when that page exists there.
- Set `basePath` on the default version and every archive (use `""` when the default lives at the site root). Keep full paths in `pages`.
- Matching across products uses the same `version` label (example: both Guides and API have `v1`).
- Rewrite happens when the target path (as a default-version path) exists at the same relative path under the reader's version basePath; otherwise the link keeps its original destination.
- Applies to root-relative Markdown links and component `href`s (e.g. Card). Query strings and anchors are preserved. Full URLs, links explicitly to an archive, and links inside shared snippets are NOT rewritten.
- Worked outcome pattern: from `/guides/v1/start`, link `/api/setup` becomes `/api/v1/setup`; `/api/events` stays if v1 lacks it.

## 11. Languages

Navigation page language table (code: name): am Amharic; ar Arabic; bn Bengali; bho Bhojpuri; bg Bulgarian; ca Catalan; cn Chinese; zh-Hant Chinese (Traditional); hr Croatian; cs Czech; da Danish; nl Dutch; en English; et Estonian; fil Filipino; fi Finnish; fr French; de German; el Greek; gu Gujarati; ha Hausa; he Hebrew; hi Hindi; hu Hungarian; is Icelandic; id Indonesian; ga Irish; it Italian; jp Japanese; kn Kannada; ko Korean; lv Latvian; lt Lithuanian; lb Luxembourgish; ml Malayalam; mt Maltese; mr Marathi; no Norwegian; nb Norwegian Bokmal; pl Polish; pt-BR Portuguese (Brazil); ro Romanian; ru Russian; sr Serbian; sk Slovak; sl Slovenian; es Spanish; sw Swahili; sv Swedish; ta Tamil; te Telugu; th Thai; tr Turkish; uk Ukrainian; uz Uzbek; vi Vietnamese.

Schema enum for `language` (superset, authoritative for validation): `am ar bg bho bn ca cn cs da de el en es et fi fil fr fr-CA ga gu ha he hi hr hu id is it ja ja-JP jp kn ko lb lt lv ml mr mt nb nl no pl pt pt-BR ro ru sk sl sr sv sw ta te th tr uk uz vi zh zh-CN zh-Hans zh-Hant zh-TW`.

Aliases from the i18n guide: `zh` = `zh-Hans` = `zh-CN` (Simplified); `zh-Hant` = `zh-TW` (Traditional); `ja` = `ja-JP`; `pt` = `pt-BR`. (`cn` and `jp` appear in the enum and navigation table; whether they alias `zh` and `ja` is not stated, treat as aliases.)

Regional variants: any supported code plus an ISO 3166-1 alpha-2 region, e.g. `en-GB`, `es-MX`, `de-CH`; `es-419` for Latin American Spanish. Region case is not significant. Directory names are the lower-cased code (`en-gb`, `es-mx`). Switcher label = native language name + region code. UI strings (search, nav labels) use the base language; Traditional-Chinese regions such as `zh-HK` use the Traditional UI. Existing `fr-CA`, `pt-BR`, `zh-TW` behave the same way.

File layout: default-language files at root; each other language in `<code>/` mirroring the same structure; navigation paths include the prefix (`es/quickstart`). The default language may also be prefixed (`en/overview` in the per-language chrome example), so the prefix is by convention, not enforced. A page path may appear in only one language's navigation.

Single language: omit `languages`; no switcher rendered.

Auto-routing (dashboard setting "Auto-route by language", not in docs.json; implement as config of your own):
- Off: never redirect.
- Homepage only: redirect requests to the site root using `Accept-Language`.
- Pages without a language: also redirect URLs lacking a locale code (`/quickstart`) to the translated page; URLs with a code never redirect; if no translation exists, stay put. Unavailable with authentication.
- Manual switcher choice is remembered and stops auto-routing. No matching language serves the default.
- Match order: exact browser language (`es-MX` to `es-MX` pages), then the nearest variant of the same language; Latin American variants (`es-AR`) go to `es-419` when their country variant is absent. Country (geo-IP) only breaks ties between equally good variant matches; never routes alone. Example: with `en-US` and `en-GB` but no `en`, browser `en` goes to `en-GB` from the UK and `en-US` from the US.

Per-language chrome: `banner`, `footer`, `navbar` on a language entry override the global ones for that language; absent keys inherit global.

## 12. Breadcrumbs, previous/next, sidebar titles

- Breadcrumbs: controlled by `styling.eyebrows` (`breadcrumbs` or `section`). A group crumb is a link only when the group has `root`.
- Previous/next links: bottom-of-page links following sidebar order (the exact traversal across groups/tabs is not stated). Per-page `hideFooterPagination: true` hides them (see pages.md). `groups` and `hidden` pages are excluded from the sequence by implication (not stated).
- Sidebar title: page frontmatter `sidebarTitle`, falling back to `title`; if no `title` the label is derived from the path (last segment, `-` and `_` become spaces, first letter capitalised, e.g. `guides/getting-started` gives "Getting started").
- Related topics: a bottom-of-page block (see pages.md).
- Sidebar badges: page `tag`, `deprecated` label, HTTP method marker for API pages (`hideApiMarker` hides it).

## 13. Navbar, footer, banner (top-level keys)

`navbar`:
| key | type | behaviour |
|---|---|---|
| `links[]` | array | Items. |
| `links[].type` | `"github" \| "discord"` | Omit for text link. github shows star count; discord shows online count. |
| `links[].label` | string | Required unless `type` set; else generated from API data. |
| `links[].href` | uri | Absolute URL or root-relative path; GitHub repo URL for github; Discord invite for discord. Required. |
| `links[].icon` | string or object | Icon. |
| `primary` | object | CTA button. |
| `primary.type` | `"button" \| "github" \| "discord"` | Required. |
| `primary.label` | string | Required for `button`. |
| `primary.href` | uri | Required. |

`footer`: `socials` object (keys: `x`, `website`, `facebook`, `youtube`, `discord`, `slack`, `github`, `linkedin`, `instagram`, `hacker-news`, `medium`, `telegram`, `twitter`, `x-twitter`, `earth-americas`, `bluesky`, `threads`, `reddit`, `podcast`; value = URL); `links[]` columns max 4, each `header` (string, min 1) and `items[]` (`label` min 1, `href` uri), `items` required.

`banner`: `content` (string, required; basic MDX inline formatting only, no custom components), `dismissible` (boolean, default false), `type` (`"info" | "warning" | "critical"`, default `info`; info uses primary colour, warning amber, critical red), `color` (`{light, dark}` hex; overrides type; text is white).

`contextual` (page action menu, relevant because nav-adjacent): `options` (required array, first is default action) with built-ins `add-mcp`, `aistudio`, `assistant`, `copy`, `chatgpt`, `claude`, `cursor`, `devin`, `devin-mcp`, `download-pdf`, `download-spec`, `grok`, `mcp`, `perplexity`, `view`, `vscode`, `windsurf`; custom option objects `{title, description, icon?, href}` where href is a string or `{base, query?}` with placeholders `$page`, `$path`, `$mcp`; `display` is `"header" | "toc"` (default `toc` on theme Willow v2, else `header`). Page frontmatter `contextual` overrides it.

## 14. Validation rules to enforce

- Exactly one child collection per element; required label key per element; `tab`, `anchor`, `dropdown`, `version` min length 1.
- `footer.links` max 4 columns.
- `language` must be in the enum; no duplicated page paths across languages; at most one `default` per collection (not stated, sensible).
- `directory` in `none|accordion|card`.
- `sdk.format` in the six values.
- Warn when `hidden: true` is on the only version.
- Warn on `expanded` used on top-level groups under theme v1 (no effect).
- Missing page file for a nav entry: fail or warn (not stated).

## 15. Gaps (source silent)

- Exact URL prefix for tabs/products/versions (whether labels become URL segments).
- Algorithm for choosing the active tab when a page appears in several trees.
- Previous/next ordering across sections and whether they cross tabs.
- Depth limit for group nesting; behaviour for external-URL strings inside `pages`.
- Anchor/dropdown/tab `default` selection when the URL matches nothing.
- Whether `jp`/`cn` directories use those codes or `ja`/`zh`.
