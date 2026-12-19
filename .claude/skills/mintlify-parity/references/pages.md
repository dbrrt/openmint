# Pages, snippets, static files, redirects, personalization, changelogs

Scope: everything about a page file and the content-level features around it: file types, frontmatter, page modes, custom layouts, snippets and variables, hidden/ignored content, static assets, redirects, personalization, changelog pages, related topics, the 404 page and multi-project organisation. Navigation tree semantics live in `navigation.md`.
Sources: /organize/pages, /organize/hidden-pages, /organize/mintignore, /organize/related-pages, /organize/projects, /organize/settings-structure, /create/redirects, /create/reusable-snippets, /create/files, /create/personalization, /create/changelogs, /customize/custom-404-page, /guides/custom-layouts, /guides/internationalization.

"not stated" means the source gives no value; the implementer must choose.

## Contents
1. Page files
2. Frontmatter reference
3. Page modes and custom layouts
4. Visibility: hidden, noindex, searchable
5. `.mintignore`
6. Snippets and imports
7. Global variables
8. Static files
9. Redirects
10. Personalization
11. Changelog pages
12. Related topics
13. Custom 404 page
14. Projects (multi-project organisation)
15. Gaps

## 1. Page files

- Supported page types: `.mdx` (preferred; Markdown plus JSX components) and `.md` (plain Markdown; easier migration, fewer features).
- A page is addressed by its path relative to the docs root without extension; it is only part of the sidebar if listed in `docs.json` navigation (see navigation.md section 6).
- Frontmatter: YAML block delimited by `---` at the top. The whole block is optional; every key is optional.
- Without `title`, the title is derived from the path: take the last segment, replace `-` and `_` with spaces, capitalise the first letter (`guides/getting-started.md` becomes "Getting started").
- Files under `/snippets/` are never pages. Imported snippet files never render standalone.
- Default-ignored files (README.md, LICENSE.md, CHANGELOG.md, CONTRIBUTING.md and dot-directories) are not pages (section 5).
- Markdown export: a "Markdown page view" exists; there a `<Snippet>` tag is replaced by the snippet content with docs.json variables substituted, converted to Markdown.

## 2. Frontmatter reference

| key | type | default | behaviour |
|---|---|---|---|
| `title` | string | derived from path | Page heading, nav label, browser tab title. |
| `description` | string | none | Rendered under the title; used for SEO description. |
| `sidebarTitle` | string | `title` | Short label in the sidebar. |
| `icon` | string | none | Font Awesome, Lucide or Tabler name, a single emoji, external icon URL, or project file path. |
| `iconType` | string | not stated | Font Awesome only. One of `regular`, `solid`, `light`, `thin`, `sharp-solid`, `duotone`, `brands`. |
| `tag` | string | none | Badge beside the title in the sidebar. |
| `mode` | string | `default` | Layout: `default`, `custom`, `assistant` (section 3). |
| `hidden` | boolean | unset | `true` removes the page from sidebar and implies `noindex`. Do not write `false`: the source calls it undefined behaviour (remove the key instead). |
| `noindex` | boolean | false | Exclude from site search, sitemap, engine indexing and AI context; page stays in nav. `hidden: true` sets this automatically. `robots: "noindex"` only emits the robots meta tag and does not exclude from search/sitemap/AI. |
| `searchable` | boolean | true | `false` removes the page from in-product search and AI assistant context only; stays in sitemap, indexable, in nav, in llms.txt. Only `false` has effect at page level. |
| `boost` | number | 1 (implied) | Multiplies in-product search ranking: above 1 promotes, 0..1 demotes. No effect if `searchable: false`. |
| `deprecated` | boolean | false | Shows a "deprecated" label next to the title. |
| `hideFooterPagination` | boolean | false | Hides previous/next links at page bottom. |
| `related` | array or `false` | none | Curated Related-topics list; `false` hides the section (section 12). |
| `hideApiMarker` | boolean | false | Hides the HTTP-method badge in the sidebar for API pages. |
| `contextual` | object | inherits docs.json | `options` array and `display` (`header` or `toc`) overriding the site-wide contextual menu; `options: []` disables it on the page. |
| `groups` | string[] | none | Restrict (authenticated sites) or filter (personalization) the page by user group; user needs at least one listed group. |
| `url` | string | none | External link: the page entry becomes a link to this URL in nav (example title plus `url` for an npm page). |
| `api` / `openapi` | string | none | Binds the page to an API operation, e.g. `openapi: "GET /endpoint"`; creates the API playground page. Details in the API reference doc. |
| `keywords` | string[] | none | Extra search terms for in-site search and the assistant; invisible in content; also emitted as `keywords` meta tag and structured data. |
| `timestamp` | boolean | follows `metadata.timestamp` | `true` always shows a "Last modified" stamp; `false` always hides it. |
| `lastUpdatedDate` | string | none | Date-only or ISO 8601 value that replaces the Git date. |
| `rss` | boolean | false | Changelog pages: show an RSS icon button (section 11). |
| `updatesPerPage` | positive integer | 50 | Changelog pagination size. |
| `filterTagMatch` | `any` or `all` | `any` | Changelog multi-tag filter semantics. |
| SEO meta keys | string | auto | Any meta tag (e.g. `"twitter:image"`); keys containing a colon must be quoted. Full list is in the SEO reference. |
| `<custom>` | any YAML | none | Arbitrary keys are accepted (e.g. `product`, `version`). |

Last-modified date resolution order: `lastUpdatedDate` frontmatter; else date of last Git commit touching the file (Git-backed projects); else latest deployment time. Global switch: docs.json `metadata.timestamp` (boolean, default false).

Variables (`{{name}}`) are NOT substituted in frontmatter (section 7).

## 3. Page modes and custom layouts

| mode | sidebar | table of contents | footer | other |
|---|---|---|---|---|
| `default` (or omitted) | yes | yes | yes | Standard docs layout with top navbar. |
| `custom` | no | no | no | Only the top navbar remains; blank canvas; no default typography. |
| `assistant` | not stated | not stated | not stated | Full-screen chat UI replaces the content. Needs the assistant feature enabled; otherwise a disabled search field shows. |

Custom layout guidance (behaviour an implementer must support):
- In `custom` mode native tags (`<h1>`, `<p>`) get browser-default styling; authors style with Tailwind utility classes via `className`. Tailwind classes used on pages must be generated at build; dark variants via `dark:` classes (e.g. light/dark image swap with `block dark:hidden` and `hidden dark:block`).
- Layout components used inside: `Columns` (prop `cols`), `Card` (props `title`, `icon`, `href`) and plain HTML.
- Pages may define inline React components with `export const Name = (...) => (...)`. Arrow functions only; the `function` keyword is unsupported in snippets.
- The inline `style` prop works but can cause layout shift on load; prefer Tailwind or a global CSS file.
- Global CSS: any CSS file in the repo is applied site-wide, so class names are usable from any MDX file (full selector contract is in the custom-scripts reference).
- Components accept `className` for per-instance overrides.
- Mode is set per page, so a landing page can be `custom` while the rest stay `default`.
- A live preview that does not generate page-specific Tailwind CSS can show unstyled output; an implementer's dev server should build Tailwind from MDX content.

## 4. Visibility: hidden, noindex, searchable

Behaviour matrix for pages (also see navigation.md section 9):

| setting | nav | search | sitemap | engine index | AI context | llms.txt and llms-full.txt |
|---|---|---|---|---|---|---|
| `hidden: true` | hidden | excluded | excluded | excluded (noindex meta tag added) | excluded | excluded |
| not listed in navigation | hidden | excluded | excluded | not excluded by meta; only left out of sitemap | excluded | excluded |
| `noindex: true` | visible | excluded | excluded | excluded | excluded | excluded |
| `searchable: false` | visible | excluded | included | included | excluded | included |
| under hidden tab/group with `searchable: true` | hidden | included | included | included (no noindex meta) | included | included |
| docs.json `seo.indexing: "all"` | hidden | included | included | included | included | included |

Rules:
- Hidden is not private; the URL works for anyone. For real access control use authentication plus `groups`.
- A hidden page inside a hidden group/tab stays out of nav; writing `hidden: false` there re-adds it to search/sitemap/AI.
- Page-level `searchable` never overrides page `hidden: true`.
- A page's own `hidden: true` beats `searchable: true` on an ancestor group.
- Hidden or unlisted pages may render with empty or shifted sidebar/tab chrome.
- Hidden groups, tabs, versions, anchors, dropdowns, languages and products: `hidden: true` in docs.json (see navigation.md).

## 5. `.mintignore`

- Location: root of the docs directory. Syntax: same as `.gitignore` (comments with `#`, directory patterns ending `/`, globs, `**`, `!` negation).
- In multi-repository projects each repository source has its own `.mintignore`, scoped to that source.
- Matching files: not published, not indexed, not accessible by URL (stronger than hidden), their outgoing links are not checked by `mint broken-links`, and links pointing at them from other pages are reported as broken.
- Patterns shown: `drafts/`, `*.draft.mdx`, `private-notes.md`, `**/internal/**`, `!important.mdx`.
- Default ignores (no config needed): `.git`, `.github`, `.claude`, `.agents`, `.idea`, `.vscode`, `.cursor`, `.mintlify` (except skills and JSON/YAML configuration files inside it), `node_modules`, `README.md`, `LICENSE.md`, `CHANGELOG.md`, `CONTRIBUTING.md`.
- Whether defaults match at any depth or only at the root is not stated; match `README.md` and the three others at any depth to be safe.

## 6. Snippets and imports

What counts: `.mdx`, `.md`, `.jsx`, `.tsx` files imported into another file; location is free. Anything in `/snippets/` is always a snippet (never a page) even if unimported. A snippet renders only where imported.

Import syntax and resolution:
- `import Name from "<path>"` (default import of an MDX/MD snippet) or `import { name } from "<path>"` (named import of exported values/components).
- Absolute path: starts with `/`, resolved from the project root. Relative path: starts `./` or `../`, resolved from the importing file.
- Component usage: JSX tag whose name starts with an uppercase letter (`<MySnippet />`). Lowercase tags are treated as HTML/custom elements and do not resolve to imports.
- Each file resolves its own imports. Imports on a page do NOT apply to snippets it imports; a nested snippet relying on a page-level import may render empty. A parent snippet declares the import for its child; the page imports only the parent.
- Circular imports do not resolve (dev preview hangs); detect cycles at build.

Props and variables:
- Pass props as JSX attributes (`<MySnippet word="bananas" />`); the snippet reads `{word}` in its body.
- Props also interpolate inside fenced code blocks of the snippet. For that, the snippet file declares a placeholder export with the destructured props, e.g. `export const InstallSnippet = ({ packageName }) => <></>;`, then uses `{packageName}` in the body and in code fences.
- Exported values: `export const myName = "Ronan";` and objects in an MDX snippet can be imported by name and used as `{myName}`, `{myObject.fruit}`.
- Expression values (`{...}`) evaluate in the browser, so they are absent from initial HTML, offline exports and no-JS crawlers or LLM consumers. Write facts that must be crawlable as plain text.

React/JSX snippets:
- `.jsx`/`.tsx` file exports components with arrow functions (`export const X = () => {...}`); import by name.
- Data snippets: a `.jsx` file exporting plain objects/arrays; a second `.jsx` renders them (`rows.map(...)` with `key`); pages pass data as props and may filter/sort (`{rows.filter(...)}`).
- `.js`, `.json`, `.yaml` files cannot be imported directly. Generate a `.jsx` snippet and pages from JSON/YAML with a script run in CI; generator must be idempotent. The source example also rewrites a navigation group's `pages` in `docs.json` by group name.

Tooling expectations (editor/CLI): "View usages" lists importing pages and snippets, including via nested snippets; the editor `/snippet` command inserts an absolute import and lists `snippets/` files, any `.jsx`/`.tsx`, and files already imported as snippets. Optional for an open-source build.

## 7. Global variables

- Defined in docs.json `variables`: object of name to string. Names: alphanumerics and hyphens, case-sensitive.
- Used as `{{name}}` in pages and snippets, including inside code blocks. Replaced at build time.
- Not substituted in frontmatter (`title`, `description`...).
- Undefined placeholder: build succeeds; literal `{{name}}` is shown (validator warns).
- Values are sanitised against XSS.
- One value per site. For per-page differences use snippet props; for white-label sites use separate sites/configs.
- Recommend camelCase names: `mint broken-links` parses before substituting and errors on hyphenated names such as `{{app-name}}` (despite hyphens being allowed).
- `variables` may be externalised: `"variables": { "$ref": "./config/variables.json" }` (general `$ref` splitting of docs.json is described in the settings reference).
- Substitution is textual and happens before MDX expressions `{x}` are evaluated; the two syntaxes are distinct (`{{x}}` vs `{x}`).

## 8. Static files

- Everything in the repo that has a supported type is served at the same path from the domain root (`/images/logo.png` in repo is `https://<domain>/images/logo.png`).
- Size limit: 20 MB per file (larger needs Git LFS, enterprise; LFS files must still be a supported type; unchanged LFS files are not re-downloaded; a failed LFS download keeps the previous file live and logs a warning; only GitHub.com repos; without LFS support the pointer file is served).
- Static files are not served on sites with authentication enabled.
- Types, all plans: images `.png .jpg .jpeg .gif .webp .svg .ico`; video `.mp4 .webm`; audio `.mp3 .wav`; data `.json .yaml`; stylesheet `.css`; script `.js`; fonts `.woff .woff2 .ttf .eot`.
- Enterprise-only types: `.pdf .txt .xml .csv .zip` (an open-source build can serve all of them).
- Redirect precedence: a file existing at the requested path is served instead of any redirect; redirects for static paths only apply via explicit/wildcard rules; missing file with no rule is 404.
- Folder layout is free; URL equals repo path.

## 9. Redirects

Config: docs.json top-level `redirects` array.

| key | type | default | behaviour |
|---|---|---|---|
| `source` | string | required | Path to match, e.g. `/old-page`. Anchors (`#x`) and query strings are NOT allowed in sources. |
| `destination` | string | required | Target path; may include an anchor (`/dest#section`). |
| `permanent` | boolean | true | true gives HTTP 308; false gives 307. Both preserve the request method. |

Matching:
- Evaluated at request time (go live on deploy; preview deployments too; `mint dev` applies them locally).
- Priority when several match: 1) exact `source`; 2) partial wildcard; 3) other wildcard. Inside a tier the first entry in array order wins (put specific before broad).
- Named wildcard: `:slug*` in source, reused as `:slug*` in destination (`/beta/:slug*` to `/v2/:slug*`); matches multiple segments.
- Partial wildcard: `prefix-*` matches within ONE path segment only (`/old/article-*` matches `/old/article-123`, not `/old/article-123/details`). Destination may include `*` to substitute the captured text, or be fixed.
- Only one wildcard per source; sources with more than one (e.g. `/:version*/guides/:slug*`) are skipped. No regular expressions; `*` is the only wildcard; other characters literal.
- Sources may end in a file extension (`.js .css .json .png`) to move static files, e.g. `/images/legacy/:slug*` to `/images/:slug*`.
- No hard cap on entries; thousands slow deploys, so prefer wildcards.
- Avoid cycles (`/docs/:slug*` to `/help/:slug*` and back); no loop detection behaviour is stated, so add one.
- Use 308 for permanent moves (search engines transfer ranking, browsers cache) and 307 for temporary reroutes.
- `mint broken-links` is the CLI check for broken links.
- Cross-feature: the 404 page `redirect` option (section 13) is separate.

## 10. Personalization (Enterprise in Mintlify; optional for an open-source build)

Goal: tailor content for identified visitors while pages stay public. Distinct from authentication; with JWT/OAuth authentication the same user-data fields are returned from the auth system and personalization settings are not needed.

Methods (dashboard settings on a public site; cannot be enabled with full authentication):
| Method | Identification |
|---|---|
| Shared session | Browser `GET` to the configured Info API URL with credentials included (session cookies). Optional Login URL shown when the API returns no user data. |
| OAuth 2.0 | Authorization Code flow with PKCE, no client secret. Settings: authorization URL, client ID, scopes, token URL, Info API URL, optional extras. Redirect path `/mintlify-oauth-callback` (prefixed with the subpath on a custom subpath). Info API receives `GET` with `Authorization: Bearer <access_token>`. |

Info API contract:
- Returns JSON user data; non-success status (e.g. 401) leaves the visitor unidentified and public content visible.
- Fields: `expiresAt` (number, Unix seconds; limits how long personalization persists), `content` (object of arbitrary custom values), `apiPlaygroundInputs` (object keyed by parameter location, e.g. `header`, `server`, with name/value maps), `groups` (string array).
- CORS: cross-origin Info API must allow credentialed requests from the exact docs origin (no wildcard with credentials); OAuth variant must also allow the `Authorization` header. Respond with `Cache-Control: private, no-store`.
- `apiPlaygroundInputs` values reach the browser; use scoped short-lived credentials.

Content features:
- `user` variable in MDX: `{user.firstName}`; usable in JSX expressions for conditionals. `user` is an empty object when signed out, so use optional chaining (`user.org?.plan`).
- Client JS: `window.mintlify.user` and a `mintlify:user` event.
- API key prefilling: keys in `apiPlaygroundInputs` must match names in the OpenAPI spec; only values matching the endpoint's security scheme are applied.
- Page visibility: frontmatter `groups: ["admin"]` filters navigation by group. Under personalization this is visibility only, not access control (direct URL still opens the page).
- OpenAPI filtering with extensions: `x-mint.groups` (string array) on an operation, on `paths` (whole path set), on schema properties, on `oneOf` variants; `x-mint-enum` (top-level on the schema, sibling of `enum`) maps restricted enum values to allowed groups; unlisted values are visible to all. Properties without `x-mint.groups` are visible to everyone. Under standalone personalization direct URLs still open filtered endpoints.
- Logout: client-side. OAuth shows Log Out, which clears stored browser session data; shared session shows no Log Out (visitor logs out of the host application).

## 11. Changelog pages

Mechanism: an ordinary page (`changelog.mdx`, `updates.mdx`) listed in navigation, containing `<Update>` components.

`Update` props named in the source: `label` (string; heading and table-of-contents entry), `description` (string; e.g. version), `tags` (array of strings), `rss` (alternative text for feeds, see below). Other props (e.g. `id`) are not stated here.

```mdx
<Update label="March 2026" description="v1.2.0" tags={["Core"]}>
  Added the Acme export command.
</Update>
```

Behaviour:
- Each `label` becomes a table-of-contents entry (right sidebar).
- A changelog is a run of adjacent `Update` components separated only by blank lines. If all labels are dates, updates group by month with per-month counts. Date label formats recognised: `2026-10-21`, `2026-10`, `October 2026`, `Oct 2026`, `October 21, 2026`; trailing text after a separator is allowed (`October 21, 2026 · 10:00`); dates written in the page's language count (`28 de octubre de 2026`). If any label is not a date, no month grouping.
- Toolbar (sticky): search, filter by tag, version, month (month stored in URL as `?month=YYYY-MM`); only the first changelog on a page gets it. Ungrouped changelogs get a jump-to-update picker instead of a month filter.
- Pagination: 50 updates per page; frontmatter `updatesPerPage` (positive integer) overrides.
- Tag filters: `tags` on `Update`; multi-select semantics from frontmatter `filterTagMatch`: `any` (default; at least one selected tag, plus untagged updates stay visible) or `all` (every selected tag; untagged hidden while filtering). URL param `?tags=A,B` (comma separated) activates filters on load and is kept in sync.
- RSS: available only on public docs. Feed URL = page URL + `/rss.xml` (e.g. `/changelog/rss.xml`). Items are produced when an `Update` is added or when headings inside existing `Update`s change. Item fields seen: `title` (the label), `link` (`<page>#<slugified-label>`), `guid` (same link, `isPermaLink="true"`), `pubDate`; channel has `title`, `description`, `link`, `generator`, `lastBuildDate`, `atom:link rel="self"`, `copyright`, `docs`. Entries carry pure Markdown only: components, code and HTML are dropped; the `rss` prop on `Update` supplies alternative text. Frontmatter `rss: true` shows an RSS icon button linking to the feed.

## 12. Related topics

- Enabled in dashboard (Show related topics); options: mode `Automatic` or `Manual`, and a limit (default 5, max 10). Page-level `related` works in both modes and needs the feature enabled.
- Automatic: query the search index with the current page title; filter by the page's language and version; exclude the current page. Frontmatter overrides win. With authenticated sites, suggestions load after sign-in using the reader's permissions.
- Manual: only pages listed in `related` appear; no `related` field means no section.
- `related` value: `false` (hide section) or an array whose items are a root-relative path (`/api/overview`), an absolute URL, or a single-key map `Title: link`. Titles and icons are inferred for internal paths when not given. External links open in a new tab.

```yaml
related:
  - /guides/setup
  - Acme status: https://status.acme.example
```

## 13. Custom 404 page

Config in docs.json `errors.404`:
| key | type | default | behaviour |
|---|---|---|---|
| `redirect` | boolean | true if `errors.404` is set; with no `errors.404` the 404 page shows (no redirect) | true redirects to home; false shows the 404 page. |
| `title` | string | "Page not found" | Replaces the heading. |
| `description` | string | built-in text | Supports MDX inline (links, bold, italic, inline code; components also allowed per the settings page). |

Default 404 content: up to three suggested pages (semantic match of the requested path to docs), a link to the site's first page, and a button that searches the site for the words of the URL.

## 14. Projects (multi-project organisation)

- An organisation contains projects; each is a `site` (public or authenticated docs at its own URL; edit on a branch then publish) or a `knowledge base` (internal, dashboard and connected AI tools only; edits to shared pages auto-commit). Both are stored in a Git repository and use the same editor.
- Convert: publish a site for a knowledge base; turn the site off to revert.
- Project creation: choose type, site address for sites, and update method (web editor, local development, MCP; initial choice only).
- Pages can be copied between projects ("Copy to a project"); copies are independent.
- Multi-repo projects: several repository sources, each with its own `.mintignore`.
- Relevance for an open-source build: one `docs.json` per project root, optional multi-project hosting; hosting dashboard concepts are optional.

## 15. Gaps

- Update component: full prop list and any `id` handling not in these pages.
- Behaviour of `mode: assistant` regarding sidebar/TOC.
- Whether `hidden: false` should hard-fail in validation.
- Default-ignore match depth for `.mintignore`.
- Loop handling for redirects, URL canonicalisation (trailing slash, case) and `index` mapping.
- Behaviour when frontmatter `url` is combined with page content.
