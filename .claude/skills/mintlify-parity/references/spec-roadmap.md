# Spec roadmap

Scope: the order in which to specify and build OpenMint so it reaches parity with Mintlify's public surface, one Spec Kit feature at a time. Each entry gives the references that define the behaviour, a seed to paste after `/speckit-specify`, the checks that prove parity, and where the repository stood on 2026-12-19.

How to use an entry:

1. Read the listed reference sections first. They are the requirements; the seed is only a starting sentence.
2. Run `/speckit-specify <seed>`. The spec template in this repository adds a Parity Contract section: fill it from the references, one row per identifier or rule.
3. Continue with `/speckit-clarify`, `/speckit-plan`, `/speckit-tasks`, `/speckit-implement`.
4. Before calling the feature done, run the checks in the entry and `scripts/parity_check.py --category <name> --missing`.

"Baseline" figures come from `scripts/parity_check.py` on 2026-12-19. They count identifiers the source mentions, which is a floor for missing work and not proof that the mentioned ones behave correctly. Re-run the script for current numbers.

## Contents

- Track A: the static site generator (A01 to A16)
- Track D: the self-hosted dashboard and server (D01 to D13)
- Dependencies
- What is deliberately out of scope

---

## Track A: static site generator

Everything here must work from `openmint build` alone, with no server.

### A01 Configuration: complete `docs.json`

- References: `docs-json.md` (all), `navigation.md` section 14, `theming.md` section 1.
- Seed: `Parse and validate every docs.json key in the published schema, with the documented defaults, $ref file splitting, mint.json detection, and validation errors that name the key path and the accepted values.`
- Checks: every path printed by `scripts/schema_keys.py .openmint/upstream/docs.schema.json --paths` is either read or rejected on purpose; the fixtures in `docs-json.md` section 31 load; unknown keys and wrong types give an error with the key path; `parity_check.py --category docs_json_keys`.
- Baseline: done on `main` (specs/005-complete-docs-json): 135 of 139 key names mentioned, all validated with defaults and key-path errors, `$ref` and `mint.json` detection. Left for A02: the nested navigation item keys `align`, `boost`, `searchable`, `thumbnail`.

### A02 Navigation structure and URL mapping

- References: `navigation.md` (all), `docs-json.md` section 13.
- Seed: `Support every navigation container (groups, pages, tabs, anchors, dropdowns, products, versions, languages, menu, global) with the documented nesting rules, defaults, hidden and searchable handling, path to URL mapping, active-element resolution, breadcrumbs and previous/next links.`
- Checks: one fixture per row of the nesting matrix in section 4; a forbidden nesting is a validation error; a page listed in two places resolves as section 7 describes; switching version or language keeps the equivalent page when it exists.
- Baseline: tabs, anchors, dropdowns, versions, languages, products, groups, `menu`, `expanded` and `root` are read by the config parser; divisions nest (`languages` > `products` > `versions` > `tabs` > `dropdowns` or `menu`) and the active one is resolved at each level (`src/switchers.zig`). Only `global.anchors` is read from `global`; `directory`, `basePath` and `align` are not used, nor are the `banner`, `footer` and `navbar` of a language. A product `menu` is listed in the sidebar. Previous/next links cross divisions.

### A03 Pages and frontmatter

- References: `pages.md` (all).
- Seed: `Implement every page frontmatter key, the page modes, hidden/noindex/searchable visibility rules, .mintignore, snippets and imports, global variables, static files, redirects with wildcards, the custom 404 page and last-modified timestamps.`
- Checks: one fixture page per frontmatter key in section 2; `parity_check.py --category frontmatter_keys`; redirect fixtures for exact, wildcard and loop cases.
- Baseline: 27 of 27 keys (specs/007 and 009). The visibility table is tested on whole sites in `src/visibility_test.zig`.

### A04 Markdown and code blocks

- References: `markdown-and-code.md` (all), `docs-json.md` section 11.
- Seed: `Render the full content syntax: heading anchors and custom ids, GFM tables and task lists, links, images with zoom and dark/light variants, video and iframes, LaTeX, and fenced code with every meta option (title, icon, lines, highlight, focus, expandable, wrap, nocopy, inline, diff markers) plus the configurable highlighter themes.`
- Checks: slug rules of section 1 on a table of headings; each fence option alone and combined; copying a diff block omits removed lines; `parity_check.py --category code_fence_options`.
- Baseline: 12 of 12 fence options are read, with tests. Math (KaTeX from a CDN, only on pages that use it), `<mark>`, image zoom and actions, video, silent loops and click-to-load embeds work. Deviations: `twoslash` is accepted but shows no type information; `<video>` keeps the browser's own controls. Missing: configurable highlighter themes, image optimisation and intrinsic dimensions.

### A05 Components

- References: `components.md` (all), `markdown-and-code.md` sections 4, 7, 8, 14.
- Seed: `Implement the complete built-in component set with every documented prop, default and interaction (tab and code-group sync, accordion deep links, step anchors, tooltips, tree, update, visibility, color, table, list, quote), emitting the public data-component-item hooks.`
- Checks: one fixture per component covering each prop row; keyboard operation of tabs, accordions and tree; `parity_check.py --category components --category component_items`.
- Baseline: 47 of 47 components with their `data-component-item` hooks, measured against the aspen v2 demo; `docs/components.mdx` and `docs/api/fields.mdx` are the visual fixtures. Missing hooks: `command-link-item` and `command-item-description` in search. `parity_check.py` also reports `changelog-*`, `docs-table-row-header` and `command-item`, which are emitted but not in the form it searches for. The version 1 names are handled too: `SnippetGroup` and `Param` are aliases, `GitHub` keeps its children, `ApiPlayground` and `Popup*` render nothing (all three warn).
- Icons: Font Awesome Free, Lucide and Tabler are packed by `tools/icons.py` into `src/icons/` and embedded. `icons.library`, `iconType` (props and frontmatter) and the object form in `docs.json` work. Deviations: paid Font Awesome styles are drawn in the closest free one; a name the library lacks (paid icons) comes from another library; the default Font Awesome style is `solid`, while the demo sites load `regular`, which is mostly paid; an unknown name prints a warning.
- Deviations (version 2, chosen for legibility): each typed callout has its own icon, `Note` is neutral and `Tip` violet, and only the title is tinted. `data-variant` values are unchanged. Box-drawing characters in code are drawn by the stylesheet, and an untitled block that contains them has its copy button beside the code instead of an empty header.
- Left: titles of typed callouts are English only; custom React components are not run.
- Split if large: content components, API field components (`ParamField`, `ResponseField`, `Expandable`), layout components (`Panel`, `Columns`, `Frame`).

### A06 Theme engine and the public DOM contract

- References: `theming.md` sections 3 to 20 and 21.1.
- Seed: `Build the theme engine: one page DOM carrying every data-layout-item hook and the html root state attributes, the colour model with generated gray scale and RGB-triplet variables, appearance modes, fonts, background, styling options, logo and favicon variants, and user custom CSS and JS loading.`
- Checks: a golden test asserts each `data-layout-item` value appears where section 16 says; root attributes change with page state (TOC present, tabs present, banner dismissed); a user stylesheet written against Mintlify's selectors restyles the same regions; `parity_check.py --category layout_items --category html_root_state --category css_variables`.
- Baseline: 67 of 91 layout hooks, 10 of 10 root attributes, 21 of 21 variables on version 2 (`src/document.zig`, `src/switchers.zig`, `src/extra_pages.zig`, tested in `src/pipeline.zig`). Colour variables are RGB triplets and the grays are computed from `colors.primary`. `background.color` and `background.image` work; `background.decoration` does not. Custom `.js` files load on every page (`src/api_test.zig`) with `window.mintlify.navigate`; pages are full loads, so `mintlify:navigate` never fires, and `setServerVariables` only warns.
- Not emitted: the 18 `assistant*` hooks and `text-selection` (hosted assistant), `narration-player` (paid narration), `login` and `logout` (need authentication), `page-feedback` and `feedback-form` (need a server to store votes). OpenMint leaves them out until an operator can configure the service behind them.
- Deviations: `/search` is always built and the search dialog links to it when there are more than six results (upstream it is a dashboard switch, off by default); the search filters are always on; the 404 suggestions match words in titles, paths and descriptions, not meaning.
- Left: user JS loading, `background.decoration`, the hooks on version 1 pages.

### A07 The nine themes

- References: `theming.md` sections 2 and 21.2, `docs-json.md` section 30.
- Depends on: A06.
- Seed: `Provide the nine themes (mint, maple, palm, willow, linden, almond, aspen, sequoia, luma) as token presets and layout switches over the shared DOM, matching the measured header height, tab placement, search placement, sidebar style, content width and corner radius of each.`
- Checks: per theme, measure the rendered values in the section 21.2 table (header height, sidebar width, content column) within 2px at the 1376px viewport width they were measured at, in light and dark; switching `theme` changes no markup except root attributes.
- Baseline: all nine follow the measured anatomy on theme version 2. `src/themes.zig` holds the placement of tabs, search, links, CTA, theme button, logo and switchers plus the default fonts; `src/site/themes/<name>.css` holds sizes and colours and is appended to `v2.css`, so a site ships only its own theme. Header height, sidebar width and content column were compared with the public demos at 1376px and are within 2px. On version 1 only `almond` follows its measured layout (`examples/almond`).
- Deviations: switching `theme` also moves parts of the markup between the navbar, tab row and sidebar (the demos do the same), so the "root attributes only" check does not hold; the hooks stay the same. Dark `sequoia` and `luma` are derived from the other themes, because their demos stay light. Tabs on `mint` (row under the navbar) and `almond` (pills in the header) are our choice, as neither demo has any. Geist Mono replaces Paper Mono, which is not on Google Fonts. Not done: the breadcrumb bar of `linden` on tablets, the full-width footer of `sequoia`, the sidebar toggle of `almond`.

### A08 API reference and playground

- References: `api-reference.md` (all), `docs-json.md` section 28, `components.md` sections 13 to 16.
- Seed: `Generate API reference pages from OpenAPI 3.x (and AsyncAPI) with the documented selection, grouping, ordering and URL rules, schema rendering, generated code examples, the x- extensions, and an interactive playground with auth, parameter and body inputs and a configurable proxy.`
- Checks: fixture specs covering `oneOf`/`anyOf`/`allOf`, enums, nullable, examples, multiple servers, each security scheme; each extension in section 13; the playground sends the request it displays; `parity_check.py --category openapi_extensions`.
- Baseline: done for OpenAPI 3 and Swagger 2.0 in JSON and YAML, from files and `https` addresses (specs/009, `src/yaml.zig`, `src/openapi.zig`, tested in `src/api_test.zig`): both selection modes, webhooks, address rules, `openapi` and `api` frontmatter, 8 of 10 extensions, samples in seven languages, `api.playground`, `api.examples` and `api.params.post`.
- Left: specs at a web address, overlays, AsyncAPI, GraphQL, SDK pages, `openapi-schema`, `x-mint.groups`, the 3.2 tag fields `parent` and `kind`, `api.mdx` settings, the playground proxy.
- Split: page generation, schema rendering, playground, AsyncAPI.

### A09 Search

- References: `ai-search-seo.md` section 4, `pages.md` section 4, `navigation.md` section 9.
- Seed: `Provide site search: a build-time index honouring noindex, searchable, boost, keywords and hidden rules, a keyboard-driven search dialog with the documented hooks and filters, a /search results page, and per-language scoping.`
- Checks: a page with `searchable: false` is absent from results and present in the sitemap; `boost` reorders results; dialog opens on the documented shortcut and is fully keyboard operable.
- Baseline: done (specs/007): `src/search_index.zig` writes title, headings, keywords and text; matches rank by where they are, then by boost; dialog, `/search` page with filters. Left: per-language scoping of results is by the page's language only, no meaning-based search.

### A10 Outputs for AI tools

- References: `ai-search-seo.md` sections 1 and 3, `docs-json.md` sections 18 and 25.
- Seed: `Emit llms.txt and llms-full.txt in the documented format, a Markdown version of every page at its .md URL, the .well-known aliases, skill.md, and the contextual menu with every built-in option and custom options.`
- Checks: `llms.txt` structure matches section 1 line by line for a fixture site; `<page>.md` returns the source with components resolved as documented; `parity_check.py --category served_paths --category contextual_options`.
- Baseline: 10 of 16 served paths, 6 of 17 contextual options work. Components and HTML in the `.md` pages are converted as section 1.7 describes (`src/export.zig`), and links to navigation pages point at their `.md` address, root-relative as upstream does for self-hosted sites.
- Deviations: `Tree.Folder` and `Tree.File` become a nested list instead of a flat run of bold names, so the hierarchy survives; `iframe`, `video` and `audio` become a link.
- Done in specs/007 and 009: `llms-full.txt`, `.well-known` aliases, the author's `skill.md`, `markdown.instructions`, the spec at the end of API pages.
- Left: a generated `skill.md`, the split of long lists under `/_llms/`, the attribution line, MCP.

### A11 SEO and social previews

- References: `ai-search-seo.md` section 5, `docs-json.md` sections 12 and 26, `theming.md` section 11.
- Seed: `Generate sitemap.xml, robots.txt, canonical and hreflang links, default and per-page meta tags, structured data, and build-time social preview images from the thumbnails settings.`
- Checks: the meta tag defaults table in section 5; `seo.indexing` modes; a hidden page is excluded from the sitemap; preview images render for each `thumbnails.preset`.
- Baseline: done in specs/007 except images: `src/seo.zig` and `src/discovery.zig` write meta tags, canonical and hreflang links, JSON-LD, `sitemap.xml` and `robots.txt`. Left: generated preview images, `structuredData`.

### A12 Changelog

- References: `pages.md` section 11, `components.md` section 27.
- Seed: `Support changelog pages: Update entries with labels, tags and anchors, tag filters with any/all matching, pagination, and an RSS feed at the page URL plus /rss.xml.`
- Checks: feed validates as RSS 2.0; filter and pagination behaviour of section 11.
- Baseline: labels in the table of contents, month grouping, the toolbar (search, tag, version, month, jump list), `?tags=` and `?month=`, `updatesPerPage`, `filterTagMatch`, the feed (`src/feed.zig`), the `rss` prop and the `rss: true` button work.
- Deviations: an entry is dated by `rss.date`, then by its label, and has no `pubDate` otherwise (upstream reads Git history). Feed links are absolute only when `seo.metatags.canonical` is set. Paging needs JavaScript; without it every update shows.
- Left: labels with month names in other languages.

### A13 Localisation

- References: `navigation.md` section 11, `docs-json.md` section 13.
- Seed: `Support multi-language sites: language switcher, per-language navigation, banner, navbar and footer, translated interface strings for the accepted locale codes, hreflang output and right-to-left layout where applicable.`
- Checks: every code in the `locales` category is accepted; the alias pairs noted in the reference resolve to the same strings.

### A14 CLI parity

- References: `cli.md` sections 1 to 6.
- Seed: `Bring the CLI to parity for local work: dev with live reload and the documented flags, build, validate, broken-links, a11y, openapi-check, new, format, migrate from mint.json, export, and version, with the documented exit codes and output.`
- Checks: flag tables in sections 4 to 6; exit codes; `parity_check.py --category cli_commands`.
- Baseline: 10 of 13, in the `omint` binary (spec 006). Missing: `format`, `og`, `migrate`, `upgrade`, and the flags and rules in the spec's Deviations.

### A15 Integrations (optional)

- References: `docs-json.md` section 29.
- Seed: `Add the analytics, chat and consent integrations configured under integrations, each loading its vendor snippet only when configured, with no third-party request otherwise.`
- Build per vendor when someone needs it. Not part of the required coverage figure.

### A16 Theme version 1 compatibility (optional)

- References: `theming.md` sections 3, 19 and 21.3.
- Seed: `Accept themeVersion 1 sites: emit the version 1 ids and classes alongside the version 2 hooks and keep the components that version 2 removed.`
- Decide once whether OpenMint supports version 1 at all; many existing sites still use it (the Coinbase reference site does).

---

## Track D: self-hosted dashboard and server

`dashboard-ui.md` holds the layout, architecture and data model; `dashboard.md` and `deploy.md` hold the behaviour. Everything here is additive: the static output of Track A must not come to depend on it.

### D01 Instance bootstrap and sign-in

- References: `dashboard-ui.md` sections 1, 5, 6; `dashboard.md` sections 1 and 2.
- Seed: `Add openmint serve: a single self-hosted process with a data directory, first-run creation of the owner account, sign-in and sessions, and the dashboard shell (icon rail, section sidebar, header with breadcrumb) with empty areas.`
- Checks: fresh data directory leads to first-run setup; a second visit requires sign-in; the shell matches the zones and sizes in `dashboard-ui.md` section 1.
- Baseline: `openmint serve` claims an instance, signs in with a local account, and renders the twelve dashboard routes with the rail, sidebar and breadcrumb. Projects, publishes and settings contents arrive in later specs.

### D02 Projects and site serving

- References: `dashboard-ui.md` sections 4 to 7; `deploy.md` sections 1, 3, 4.
- Seed: `Let a signed-in user create a project from a local path or Git URL, build it with the existing pipeline into a versioned artifact, and serve the live artifact at the project's address with redirects, the 404 page and Markdown variants.`
- Checks: build output served equals `openmint build` output byte for byte; a failed build leaves the previous one live.
- Baseline: a signed-in user can create a project from a local path or Git URL, the server builds it with the existing pipeline, and `/sites/<slug>/` serves that artifact. Markdown files are served when the artifact contains them; generating those files remains A10. The Publishes overview layout remains D03.

### D03 Publishes overview

- References: `dashboard-ui.md` section 2; `dashboard.md` section 3.
- Seed: `Build the Publishes overview: project card with preview thumbnail, status badge, site address and repository link; the publishes table with update, changes, status and time columns and pagination; a manual update button; and a deployment detail view with commit, failed pages, pages skipped from search and the build log.`
- Checks: the screen matches the observed layout; statuses follow the table in `dashboard-ui.md` section 7; the log streams while a build runs.
- Baseline: `/publishes` shows the project card, the `Update` / `Changes` / `Status` / `Time` table, **Manual update**, and a deployment detail with the build log. Invite, custom domain, rollback, and the search badge stay in later specs.

### D04 Git push to deploy

- References: `deploy.md` sections 2 to 4; `dashboard.md` section 6 (Git settings).
- Seed: `Deploy on push: per-project webhook endpoint with secret verification, deployment branch and content directory settings, deploy key or token credentials, and the rule that one build runs per project and branch while later triggers queue.`
- Baseline: Git settings stores the repository, deployment branch, content directory, token, webhook URL, and secret. A signed push to the deployment branch starts or queues a build, also across a restart. Builds run beside requests, and secrets are encrypted at rest. Provider apps, preview builds, and status checks stay in later specs.

### D05 Members and roles

- References: `dashboard.md` sections 1 and 6.
- Seed: `Add organization members: invitations by email or link, the built-in roles with their documented permissions, and permission checks on every dashboard action and API call.`

### D06 Preview deployments

- References: `deploy.md` section 5; `dashboard.md` section 3.
- Seed: `Build per-branch preview deployments with stable URLs, automatic creation from pushes to non-deployment branches, manual creation, the documented visibility modes, and a Previews page listing them.`

### D07 Custom domains

- References: `deploy.md` sections 8 to 10.
- Seed: `Support custom domains and subpath hosting: hostname records with DNS verification state, host-based routing to the right project, and documented reverse-proxy and CSP guidance for the operator.`

### D08 REST API and API keys

- References: `dashboard.md` section 7.
- Seed: `Expose the platform REST API under the instance origin with the same paths and payloads for triggering an update, reading its status and triggering a preview, authenticated by organization API keys with scopes, expiry and the documented rate limits.`
- Checks: `parity_check.py --category rest_endpoints`; a CI script written for the hosted API works after changing only the base URL and key.

### D09 Rollback and promote

- References: `deploy.md` section 6; `dashboard.md` section 3.
- Seed: `Allow rolling the live site back to an earlier successful deployment, undoing a rollback and promoting a deployment, as pointer swaps that need no rebuild, with the documented effect on later automatic deploys.`

### D10 Analytics and feedback

- References: `dashboard.md` section 5; `ai-search-seo.md` sections 6 and 8.
- Seed: `Record page views, searches and reader feedback locally with human versus AI traffic classification, and show the Analytics area with the documented reports, date ranges, filters and CSV export, plus the analytics API endpoints.`

### D11 Private documentation

- References: `deploy.md` section 11; `pages.md` sections 4 and 10.
- Seed: `Protect sites and pages: password, OIDC/OAuth and JWT handshakes, partial authentication with public pages, and group-based page visibility and personalisation.`

### D12 Web editor

- References: `dashboard.md` section 4.
- Seed (first slice): `Add the web editor's first slice: file tree, Markdown editing of pages with live preview, navigation and settings editing through forms that write docs.json, and publishing as a commit to the deployment branch.`
- Later slices, one spec each: visual editing of components, branches and pull requests, comments and suggestions, review requests, media management.

### D13 Docs MCP server and assistant (optional)

- References: `ai-search-seo.md` sections 2 and 7; `dashboard.md` section 8.
- Seed: `Serve a Model Context Protocol endpoint at /mcp per site with search and page-read tools and the .well-known discovery documents, and an optional reader assistant that uses an operator-supplied model key.`

---

## Dependencies

| Spec | Needs first |
| - | - |
| A02, A03 | A01 |
| A05 | A04 |
| A06 | A01 |
| A07 | A06 |
| A08 | A05, A06 |
| A09, A10, A11 | A02, A03 |
| A13 | A02 |
| D02 | D01 |
| D03, D04 | D02 |
| D06, D08, D09 | D03 |
| D10 | D02, A09 |
| D11 | D02, D05 |
| D12 | D04, D05 |
| D13 | D02, A09, A10 |

Suggested first five: A01, A06, A05, A02, A03. They close the largest measured gaps and everything else builds on them. Track D can start at D01 in parallel, since it only needs the existing build pipeline.

## What is deliberately out of scope

- Billing, plans, trials, credits and usage metering.
- The vendor's hosted agent products as such; D13 and later specs may offer equivalents that use an operator-supplied model.
- Mintlify's own visual assets: logos, illustrations, fonts they license, their stylesheet text. Layout measurements and public identifiers are reproduced; assets are not.
- Compliance programmes and managed-hosting features (static IPs, regional hosting, support tiers).
