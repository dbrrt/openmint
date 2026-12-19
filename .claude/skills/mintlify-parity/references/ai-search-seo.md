# Agent-ready output, search, SEO, feedback, assistant, traffic classification

Scope: everything a Mintlify-compatible docs site serves or records beyond the HTML page itself: machine-readable
files, per-page Markdown, the docs MCP server, the page "contextual menu", in-product search, SEO metadata, feedback,
the optional AI assistant, bot/agent traffic classification and analytics events, and PDF export.
Identifiers (paths, headers, keys, ids, enum values, event names) are the compatibility surface and are exact.
Prose is a clean-room restatement. "not stated" means the public docs do not say.

Sources: /ai-native, /ai/agent-ready-content, /ai/llmstxt, /ai/markdown-export, /ai/model-context-protocol,
/ai/skillmd, /ai/contextual-menu, /ai/mintlify-mcp (skim), /ai/bring-your-own-model (skim), /optimize/feedback,
/optimize/pdf-exports, /optimize/search, /optimize/seo, /organize/settings-seo, /guides/geo (skim),
/assistant/{configure,customize,embed,index,skills,sources,support-routing,use,narration},
/api/assistant/{create-assistant-message,get-page-content,search}, /analytics/traffic-classification,
/integrations/analytics/overview. (All under https://www.mintlify.com/docs/. Refresh from `llms-full.txt`.)

## Contents

1. [Machine-readable outputs](#1-machine-readable-outputs)
   - 1.1 URL map
   - 1.2 llms.txt
   - 1.3 llms-full.txt
   - 1.4 Custom file overrides
   - 1.5 Discovery response headers
   - 1.6 Per-page Markdown export
   - 1.7 Component and HTML to Markdown conversion
   - 1.8 skill.md and skills discovery
   - 1.9 Agent card
   - 1.10 robots.txt and sitemap.xml
2. [Docs MCP server](#2-docs-mcp-server)
3. [Contextual menu](#3-contextual-menu)
4. [Search](#4-search)
5. [SEO](#5-seo)
6. [Feedback](#6-feedback)
7. [AI assistant (optional layer)](#7-ai-assistant-optional-layer)
8. [Traffic classification and analytics events](#8-traffic-classification-and-analytics-events)
9. [PDF export](#9-pdf-export)
10. [Gaps and ambiguities](#10-gaps-and-ambiguities)

Legend: **(paid)** = gated behind a paid/enterprise plan in Mintlify; treat as optional in an open-source build.

---

## 1. Machine-readable outputs

### 1.1 URL map

All paths are relative to the site's base path (a site may be mounted under a prefix such as `/docs`; every advertised
path then carries the prefix).

| Path | Content-Type | Purpose |
| - | - | - |
| `/llms.txt` and `/.well-known/llms.txt` | text/plain (Markdown body) | Page index |
| `/llms-full.txt` and `/.well-known/llms-full.txt` | text/plain (Markdown body) | All pages, full text |
| `/_llms/<group-path>.txt` | text/plain | Generated child index (split `llms.txt`); also served as `.md` with text/markdown |
| `<page-url>.md` | text/markdown | Per-page Markdown |
| `/skill.md` | text/markdown | Capability summary for agents |
| `/.well-known/skills/index.json`, `/.well-known/skills/{name}/skill.md` | JSON / Markdown | Original skills discovery |
| `/.well-known/agent-skills/index.json`, `/.well-known/agent-skills/{name}/SKILL.md` | JSON / Markdown | agent-skills 0.2.0 discovery |
| `/.well-known/agent-card.json` | JSON | A2A agent card |
| `/.well-known/mcp`, `/.well-known/mcp.json` | JSON | MCP discovery document |
| `/.well-known/mcp/server-card.json`, `/.well-known/mcp/server-cards.json` | JSON | MCP server card(s) |
| `/.well-known/api-catalog` | not stated | API catalog; advertised only when OpenAPI `download-spec` is enabled |
| `/mcp`, `/authed/mcp` | MCP over HTTP | Docs MCP server (see section 2) |
| `/sitemap.xml` (`/sitemap.xml?page=N`) | XML | Sitemap / sitemap index |
| `/robots.txt` | text | Crawler rules |
| `/search`, `/{language}/search` | HTML | Optional full-page search results |
| `/_mintlify/og/<page-path>.png` | image/png | Local-preview OG image (`index.png` for home) |

Reserved: `/mcp` and `/authed/mcp` cannot be used by navigation pages. `/search` is reserved when full-page search is on.
Reverse proxies must forward `/llms.txt`, `/_llms/*`, `/skill.md`, `/.well-known/*`, `/mcp`.

### 1.2 llms.txt

Behaviour:

- Plain Markdown following the llmstxt.org shape. Always generated, no config; regenerated on each deploy.
- Ordered parts:
  1. H1: site title.
  2. Blockquote: site description (docs.json `description`).
  3. Optional `Agent Instructions` block if `markdown.instructions` is set (see 1.6).
  4. Section(s) of page links, in `docs.json` navigation order. Each entry: `- [Title](<absolute-url>.md): description`.
  5. `## OpenAPI Specs` / `## AsyncAPI Specs` lists of spec URLs (only specs referenced by at least one non-hidden,
     indexable page).
  6. `## Optional` section listing absolute external URLs found in navigation.
  7. Final attribution line (omitted when branding is removed).
- Pages not in navigation but admitted by `seo.indexing: "all"` come last, alphabetical.
- Link URLs end in `.md`.
- Description = frontmatter `description`, first paragraph only, truncated to 300 characters. No description -> entry has
  no `: ...` part.
- Scope: default language and default version only.
- Excluded: hidden pages and `noindex: true` pages, unless `seo.indexing: "all"`.
- Size cap for auto-generated index: 100,000 characters. Over the cap, `llms.txt` becomes a directory:
  - Contains an `Indexes` section preceded by a note telling the reader to follow `/_llms/` indexes recursively.
  - Each entry: `- [<breadcrumb> (<N> pages)](<abs-url>/_llms/<group>.txt): <description>`.
  - Child indexes may themselves split (`/_llms/api-reference/admin.txt`). Page links are never dropped; descriptions may
    be shortened to fit.
  - `/_llms/*.txt` served as text/plain; the same index at `.md` served as text/markdown (back-compat).
  - Route uses the same base path as the site.
- Auth: fully authenticated site -> `llms.txt` requires auth. Partially authenticated -> public, lists public pages only.
- "Don't index project" setting (project-wide noindex) -> `/llms.txt` and `/.well-known/llms.txt` return 404.

Short example of the shape:

```md
# Acme Docs

> Developer docs for Acme Payments.

## Docs

- [Quickstart](https://docs.acme.test/quickstart.md): Send your first payment
- [Webhooks](https://docs.acme.test/webhooks.md)

## OpenAPI Specs

- [openapi](https://docs.acme.test/openapi.json)

## Optional

- [Community](https://acme.test/community)
```

### 1.3 llms-full.txt

- One file with every indexable page, each as: title, source URL, description, full Markdown body. Page bodies follow
  the same audience rules as the `.md` export: `<Visibility for="agents">` content included, `for="humans"` excluded.
- Same page selection rules as `llms.txt` (default language/version; hidden and `noindex` excluded unless
  `seo.indexing: "all"`).
- Contains `Agent Instructions` block when configured.
- If output exceeds 100 KB, a note under the title warns it may be truncated and points to `llms.txt`. The 100,000
  character split limit does NOT apply to this file.
- Fully authenticated sites: not generated at all (use `llms.txt` plus `.md` links). Partially authenticated: public,
  public pages only.
- Project-wide "don't index" does not gate this file; it stays available.

### 1.4 Custom file overrides

| File at project root | Overrides |
| - | - |
| `llms.txt` | generated `llms.txt` |
| `llms-full.txt` | generated `llms-full.txt` |
| `skill.md` | generated `skill.md` |
| `.mintlify/skills/<name>/SKILL.md` | adds entries to skills discovery (can combine with root `skill.md`) |
| `sitemap.xml` | generated sitemap |
| `robots.txt` | generated robots (served unchanged, no default Content-Signal) |

Rules: a custom `llms*.txt` must start with an H1 title; everything else optional. Deleting the custom file restores the
generated one. On authenticated sites a custom file that links to any non-public page is served only to authenticated
users; anonymous users get the generated public version instead.

### 1.5 Discovery response headers

Sent on every response, including Markdown responses and 404s.

| Header | Value shape |
| - | - |
| `Link` | comma-separated RFC 8288 entries (below) |
| `X-Llms-Txt` | `/llms.txt` |
| `X-Robots-Tag` | `noindex` only on `.md`-suffix responses (see 1.6) |

`Link` relations advertised (path prefixed with base path if any):

```
</llms.txt>; rel="llms-txt"
</llms-full.txt>; rel="llms-full-txt"
</.well-known/api-catalog>; rel="api-catalog"            (only when download-spec enabled)
</.well-known/mcp/server-card.json>; rel="mcp-server-card"
</.well-known/agent-card.json>; rel="agent-card"
</.well-known/agent-skills/index.json>; rel="agent-skills"
</<page>.md>; rel="alternate"; type="text/markdown"      (HTML page responses only; not on the search results page)
<...>; rel="oauth-protected-resource"                    (authenticated sites)
```

### 1.6 Per-page Markdown export

Selection (the edge decides before rendering; also in section 8). A request gets Markdown when any holds:

1. Path ends in `.md`.
2. `Accept` prefers Markdown: parse media types by q-value; take first Markdown type (`text/markdown`,
   `text/x-markdown`, `text/plain`) and first HTML type (`text/html`, `application/xhtml+xml`). Markdown wins if present
   and either no HTML type exists or Markdown ranks higher.
3. `User-Agent` contains (case-insensitive substring) a known AI-agent token and `Accept` does not rank HTML above
   Markdown. Tokens: `Claude-User`, `Claude-SearchBot`, `claude-code/`, `Claude-Web`, `ChatGPT-User`, `OAI-SearchBot`,
   `codex_cli_rs/`, `codex-cli`, `PerplexityBot`, `Perplexity-User`, `Google-Agent`, `Google-GeminiNotebook`,
   `Google-NotebookLM`, `Kimi-User`, `Kimi-SearchBot`, `xAI-SearchBot`, `Grok-DeepSearch`, `GrokBot`, `MistralAI-User`,
   `DuckAssistBot`, `Amzn-User`, `Meta-ExternalFetcher`, `Qwen-User`, `WarpBot`, `cohere-ai`.
   Googlebot, Bingbot and other crawlers get HTML.

Never negotiated (always as-is): static assets, `llms.txt`, `skill.md`, RSS, PDF exports, MCP endpoints, login pages,
`/_mintlify/*`. Cache HTML and Markdown as separate variants keyed on `Accept` and `User-Agent`.

Response details:

| Aspect | Behaviour |
| - | - |
| `.md` URL | `X-Robots-Tag: noindex` added (avoid duplicate indexing) |
| Markdown via `Accept` or agent UA at the normal URL | no `X-Robots-Tag` |
| Link rewriting | links to navigation pages become absolute `.md` URLs (`/quickstart#install` -> `https://host/base/quickstart.md#install`); root-relative links and images become absolute; links to pages outside navigation keep path without `.md`; external URLs and code-block contents untouched |
| Relative-link exception | in preview deployments, self-hosted sites, and sites on a subpath without custom domain, links stay root-relative |
| Footer | attribution line at end (omitted when branding removed) |
| Missing page | status 404 with Markdown body: blockquote "Documentation Index" pointing to `/llms.txt`, plus `/llms-full.txt` note, then `# Page Not Found`, then up to 3 "Related topics" links derived from the same search used by the custom 404 page. Authenticated sites omit related topics |
| Keyboard shortcut (web UI) | Cmd+C / Ctrl+C copies the page as Markdown |

Auth: unauthenticated site -> all `.md` public. Partial -> public pages' `.md` public, protected need auth and group
checks. Full -> all `.md` need auth.

`docs.json` key `markdown`:

| Key | Type | Meaning |
| - | - | - |
| `markdown.instructions` | string or string[] (array joined by line breaks) | Rendered as a blockquote headed `## Agent Instructions` on every page's Markdown, in `llms.txt` (after title/description) and in `llms-full.txt` |
| `markdown.schema` | boolean (default true: not stated explicitly, implied) | When `false`, API-page Markdown omits the embedded spec and ends with a link to `llms.txt` |

API reference pages: by default the Markdown ends with the relevant slice of the OpenAPI/AsyncAPI spec.
- OpenAPI: the page's operation, transitively referenced schemas/parameters/components, plus spec `info`, `servers`,
  `security`, `tags`, and the security schemes the operation uses.
- AsyncAPI: the page's channel.
- GraphQL pages: always include schema details (operation signature, arguments, return type and its fields; queries and
  mutations also get an `Examples` section; type pages list kind, fields, enum values, interfaces or possible types).
  `markdown.schema` does not affect GraphQL.

Audience component `<Visibility for="humans">` / `<Visibility for="agents">`: humans-only content is dropped from
Markdown; agents-only content appears only in Markdown (hidden on the web page). Applies inside snippets and custom
components too. (Full props of `Visibility` live in the components reference; `for` values are `humans`, `agents`.)

### 1.7 Component and HTML to Markdown conversion

Conversion is a build/serve-time transform; the web page is unchanged.

| Component | Markdown output |
| - | - |
| `Note`, `Info` | `> [!NOTE]` alert |
| `Tip`, `Check` | `> [!TIP]` alert |
| `Warning` | `> [!WARNING]` alert |
| `Danger` | `> [!CAUTION]` alert |
| `Card` with `title` | blockquote starting `[card]` + title; title is a link if `href` |
| `Card` without `title` | blockquote starting `[card]` then body; if `href` set, append `[Open](href)` at the end |
| `Accordion` | blockquote starting `[accordion]` + title, then description and content |
| `Tab` | one blockquote per tab starting `[tab]` + title |
| `Steps`/`Step` | wrapper removed; each step `**N. Title**`; `stepNumber` picks N; `titleSize` of `h2`/`h3`/`h4` makes it a heading of that level |
| `ParamField`, `ResponseField` | name bold, type in code, plus `required`, `deprecated`, `default` when set |
| `Tooltip` | text followed by tip in parentheses |
| `Frame` | content then `caption` on its own line |
| `Update` | `label` bold, then description and content |
| `Tile` | `title` bold (link if `href`), then description/content; no title -> `aria-label` used |
| `Prompt` | description then prompt text |
| `Color.Item` | `name` bold + `value` in code; light/dark pairs shown marked `(light)` / `(dark)` |
| `View` | `title` bold then content; all views emitted sequentially |
| `Variation` | labels (bold, comma-separated; falls back to the variation id) then content |
| any other component | keep text; `title` becomes bold or a link if `href`; description and children follow |

JSX-valued props are flattened (e.g. a `tip` prop holding JSX becomes its text with inline code retained).

HTML: unwrap `div`/`span`; convert headings, links, images, bold/italic/code; strip `class`, `className`, `style`,
`data-*`; keep `id`, `href`, `src`, `alt`, ARIA attributes. Light/dark image pairs: if a light-only image
(`dark:hidden`) sits beside a dark-only one (`hidden` plus one of `dark:block|inline|inline-block|flex|grid`), drop the
dark copy; a lone dark-only image stays. A link wrapped around a heading moves onto the heading; a link around several
blocks keeps the blocks and appends a link whose text is `aria-label`, else `title`, else `Open`.

Snippets: replaced by the imported file's rendered content (docs.json variables substituted); if the file is missing,
the tag is left. Custom React components: source never emitted. Static-output components render as their output;
interactive ones (state/browser-API driven) keep only children plus `title`, `description`, `alt`, `href` props (omitted
if none); imported data props are not emitted. Authors use `Visibility for="agents"` to give agents a static form.

### 1.8 skill.md and skills discovery

- `/skill.md` is a capability summary (agentskills.io spec), distinct from `llms.txt` (a directory). Auto-generated by an
  LLM agent loop over the docs; may take up to 24 h to refresh. Generated only for public sites.
- Generated content sections: metadata (name, description, version), capabilities, skills by category, workflows,
  integration, context.
- Multiple skills: `.mintlify/skills/<slug>/SKILL.md` (symlinks resolved at deploy). When more than one skill exists,
  `/skill.md` redirects to `/.well-known/skills/index.json`.

Frontmatter of a custom skill file:

| Key | Type | Notes |
| - | - | - |
| `name` | string | slugified (URL-safe) for discovery URLs |
| `description` | string | truncated to 1024 chars in agent-skills index |
| `license` | string | e.g. `MIT` |
| `compatibility` | string | runtime requirements |
| `metadata` | object of string key/values | e.g. `author`, `version` |
| `allowed-tools` | string | space-delimited, experimental |
| `groups` | array | restrict to authenticated user groups; non-matching visitors get 404 for that skill |
| `public` | boolean | on authenticated sites, expose to anonymous visitors and public `/mcp` |

Discovery formats:

`GET /.well-known/agent-skills/index.json`:

```json
{ "$schema": "https://schemas.agentskills.io/discovery/0.2.0/schema.json",
  "skills": [ { "name": "acme", "type": "skill-md", "description": "...",
                "url": "/.well-known/agent-skills/acme/SKILL.md", "digest": "sha256:<hex>" } ] }
```

`type` is always `skill-md`; `digest` is `sha256:` of the file content.
`GET /.well-known/skills/index.json` -> `{ "skills": [ { "name", "description", "files": ["SKILL.md"] } ] }`.
Individual: `/.well-known/agent-skills/{name}/SKILL.md` and `/.well-known/skills/{name}/skill.md`.
Install hint shown to users: `npx skills add https://<docs-domain>`.
Group/public filtering applies to `/skill.md`, both discovery indexes, and MCP resources (section 2).

### 1.9 Agent card

`GET /.well-known/agent-card.json` (A2A agent card, schema 0.3):

| Field | Value |
| - | - |
| `protocolVersion` | `"0.3"` |
| `preferredTransport` | `"HTTP+JSON"` |
| `supportedInterfaces` | array of `{ url, protocolBinding, protocolVersion }` |
| `provider` | `{ url, organization }` (organization = site title) |
| `defaultInputModes` / `defaultOutputModes` | `["text/plain"]` |
| `capabilities` | `{ streaming: false, pushNotifications: false }` |
| `skills` | one entry per skill from agent-skills discovery |
| `url`, `documentationUrl` | use the configured custom domain, not an internal host |

Also needs `name`/`description` (from site title/description; exact mapping not stated).

### 1.10 robots.txt and sitemap.xml

sitemap.xml:
- Auto-generated. Only navigable pages by default; hidden pages (not in nav, under a hidden tab/group, or frontmatter
  `hidden: true`) excluded from sitemap, search, assistant context and MCP search unless `seo.indexing: "all"`.
  `searchable: true` on a hidden tab/group re-admits only that subtree.
- More than 50,000 URLs -> `/sitemap.xml` is an index linking `/sitemap.xml?page=1`, `?page=2`, ... (50,000 URLs each).
- `seo.trailingSlash: true` makes sitemap URLs (and canonical, `og:url`, internal links) end in `/`.
- Frontmatter `robots` does not remove a page from sitemap/search/assistant; `noindex: true` does.
- Fully authenticated site: sitemap and robots redirect to login, sitemap is empty. Partial: public, public pages only.
- Project-wide "Don't index project": empty sitemap.

robots.txt default (all user agents):

```txt
User-agent: *
Content-Signal: ai-train=yes, search=yes, ai-input=yes
```

plus a `Sitemap:` reference (implied by "sitemap reference"; exact line not stated). A custom `robots.txt` is served
as-is, with no Content-Signal added. Project-wide "Don't index project" replaces it with:

```txt
User-agent: *
Content-Signal: ai-train=no, search=no, ai-input=no
Disallow: /
```

(unless a custom `robots.txt` exists, which wins). Guidance: do not block `GPTBot`, `OAI-SearchBot`, `ChatGPT-User`,
`ClaudeBot`, `Claude-User`, `PerplexityBot`, `Google-Extended` if citations are wanted. A lint check named
`robotsTxtAllowsAI` (CLI `mint score`) passes when no AI user agents are blocked.

---

## 2. Docs MCP server

A generated, read-mostly MCP server per docs site. (Distinct from Mintlify's hosted write-access "Mintlify MCP" at
`https://mcp.mintlify.com`, which edits content and is out of scope for an open-source docs renderer.)

### 2.1 Endpoints and transport

| Item | Value |
| - | - |
| Public URL | `<site-url>/mcp` |
| Authenticated URL | `<site-url>/authed/mcp` (exists when site uses auth) |
| Transport | streamable HTTP (`"transport": "http"`); JSON-RPC 2.0; clients send `Accept: application/json, text/event-stream` |
| Example protocol version in docs | `2025-03-26` (initialize) |
| Content | all indexed public pages; with partial auth `/mcp` = public only, `/authed/mcp` = per-user group scope; fully authed -> sign-in required |

### 2.2 Tools

Three tools. Tool names for search and filesystem are site-specific in the server card (e.g. `search_<site>`), so
clients must read the names from discovery rather than hardcode; the only name the source fixes is `submit_feedback`.

| Tool | Purpose | Inputs | Output |
| - | - | - | - |
| Search (site-specific name) | search content | `query` (string, required); optional `version` (string, e.g. `v0.7`, only when site has versions; returns that version plus version-agnostic content); optional `language` (code like `en`, `zh`, `es`, only when multilingual; returns that language plus language-agnostic content) | snippets with titles and links |
| Query docs filesystem (site-specific name) | shell-style commands over a virtual filesystem of pages; browse, read, extract sections, batch-read several pages in one call | command string (exact param name not stated) | text of command result |
| `submit_feedback` | report incorrect/outdated/confusing page | page path (required), problem description (required) (exact param names not stated) | success, or error if no page matches |

`submit_feedback` path matching: accepts relative path or full URL; ignores query string, fragment, `.md`/`.mdx`
extension and base path; also matches the source path of a redirect. No match -> error and nothing recorded. An accepted
submission is stored as "unhelpful" feedback for that page, tagged agent-sourced (API filter `source=agent`; response
fields `comment` and `path`).

Annotations: search and filesystem tools `readOnlyHint: true`, `destructiveHint: false`, `idempotentHint: true`,
`openWorldHint: false`. `submit_feedback`: `readOnlyHint: false`, `destructiveHint: false`, `idempotentHint: false`,
`openWorldHint: true`.

### 2.3 Resources

skill.md files exposed as MCP resources (group-gated skills only to matching signed-in users; M2M clients and anonymous
users see ungrouped skills; anonymous users of public `/mcp` on an authed site see only `public: true`).

### 2.4 Indexing rules for MCP search

- Files matched by `.mintignore` are not processed, so never searchable.
- Navigable pages only by default; `seo.indexing: "all"` adds hidden pages; `noindex: true` on a page removes it.
- (Frontmatter `searchable: false` also removes a page from site search and assistant, per section 4.)

### 2.5 WebMCP (paid)

Browser-side registration through `navigator.modelContext`, no setup. Tools: `search_docs` (snippets with absolute
URLs), `read_page` (page Markdown), `get_site_overview` (returns `llms.txt`), `read_skill` (a skill.md),
`navigate_page` (navigate current tab).

### 2.6 Discovery documents

`GET /.well-known/mcp` (also `/.well-known/mcp.json`):

```json
{ "version": "1.0.0", "transport": "http", "url": "https://docs.acme.test/mcp",
  "servers": [
    { "name": "public", "url": ".../mcp", "transport": "http", "authentication": "none" },
    { "name": "authenticated", "url": ".../authed/mcp", "transport": "http", "authentication": "oauth2" } ] }
```

`authenticated` entry appears only when the site uses auth.
`GET /.well-known/mcp/server-card.json`: `name`, `version`, `url`, `transport`, `description`,
`capabilities: { tools: true, resources: true }`, `authentication`, `tools[]` with `name`, `title?`, `description`,
`inputSchema` (JSON Schema), `annotations?`. `/.well-known/mcp/server-cards.json` returns `{ "servers": [ ...cards ] }`:
always a public card, plus an authenticated card on authed sites.

### 2.7 Auth

- Public `/mcp`: none.
- `/authed/mcp`: OAuth 2 with its own flow under `/authed/mcp/oauth/*`. Known clients (Claude, ChatGPT, Cursor, Devin)
  always allowed. Other web clients need their redirect domain on an allow-list (default scheme `https://`; custom
  schemes such as `myapp://callback` can be added; `javascript:`, `data:`, `file:` always blocked; `localhost` and
  `127.0.0.1` always trusted). The allow-list also applies to Mintlify's write MCP.
- Client credentials (machine-to-machine), only on sites with auth: dashboard generates `client_id` + `client_secret`
  (secret shown once), optional `groups` (set at creation, not editable; rotate by create-new then delete-old).
  Token endpoint `POST /authed/mcp/oauth/token`, form-encoded, `grant_type=client_credentials` with credentials in the
  body or HTTP Basic. Response: `access_token`, `token_type: "Bearer"`, `expires_in` (example 1209600 = 14 days),
  `refresh_token`, `scope: "mcp:search"`. Use `Authorization: Bearer <token>` on `/authed/mcp`. Unlabelled-group
  credentials see public pages plus pages not restricted to groups. Not interchangeable with REST API keys.

### 2.8 Rate limits

| Scope | Limit (rolling hour) |
| - | - |
| Per IP (MCP config queries) | 5,000 |
| Search per site | 10,000 |
| Query-docs-filesystem per site | 10,000 |
| Authenticated search per site | 5,000 |
| Authenticated query-docs-filesystem per site | 5,000 |

Exceeded -> HTTP `429 Too Many Requests`. A self-hosted build can pick its own numbers.

### 2.9 Client connection recipes (what a site should tell users)

| Client | Recipe |
| - | - |
| Claude (web) | Settings > Connectors > Add custom connector, name + URL |
| Claude Code | `claude mcp add --transport http <name> <url>` |
| Codex CLI | `~/.codex/config.toml`: `[mcp_servers.<name>]` with `url = "<url>"` |
| Cursor | `mcp.json`: `{"mcpServers": {"<name>": {"url": "<url>"}}}`; deep link `cursor://anysphere.cursor-deeplink/mcp/install?name=<n>&config=<base64 of {"url": ...}>` |
| VS Code | `.vscode/mcp.json`: `{"servers": {"<name>": {"type": "http", "url": "<url>"}}}`; link `https://vscode.dev/redirect/mcp/install?name=<n>&config=<urlencoded {"type":"http","url":...}>` |
| Any (CLI) | `npx add-mcp <url>` (the contextual-menu `add-mcp` option copies this command) |

---

## 3. Contextual menu

A dropdown on every docs page with copy/open/connect actions.

### 3.1 Config

`docs.json`:

```json
{ "contextual": { "options": ["copy", "view", "chatgpt"], "display": "header" } }
```

| Key | Type | Notes |
| - | - | - |
| `contextual.options` | array of option id strings and/or custom option objects | menu order = array order; empty array disables |
| `contextual.display` | `"header"` \| `"toc"` | default `header`, except default `toc` on theme Willow with `version: 2` |

On version-2 themes with `display: "toc"`: when the TOC sidebar is not shown (narrow screens; API pages with request
examples), the menu falls back to the page header.

Page-level override: frontmatter `contextual` object (same fields/validation) replaces the global one for that page;
omit to inherit; `options: []` hides the menu on that page; invalid override -> fall back to global.

### 3.2 Built-in option ids

| Id | Label | Action |
| - | - | - |
| `copy` | Copy page | copies the page Markdown to clipboard |
| `view` | View as Markdown | opens the page's `.md` view |
| `assistant` | Ask Assistant | opens the AI assistant with the current page as context |
| `download-pdf` | Download PDF | downloads current page as PDF **(paid: enterprise)** |
| `chatgpt` | Open in ChatGPT | starts a ChatGPT conversation with the page as context |
| `claude` | Open in Claude | starts a Claude conversation with page context |
| `perplexity` | Open in Perplexity | starts a Perplexity conversation |
| `grok` | Open in Grok | starts a Grok conversation |
| `aistudio` | Open in Google AI Studio | starts an AI Studio conversation |
| `devin` | Open in Devin Cloud | creates a Devin session with page context |
| `windsurf` | Open in Devin Desktop | opens Devin Desktop (must be installed) with page context |
| `mcp` | Copy MCP Server | copies the docs MCP URL |
| `add-mcp` | Copy MCP install command | copies `npx add-mcp ...` |
| `cursor` | Connect to Cursor | installs docs MCP in Cursor (deep link) |
| `vscode` | Connect to VS Code | installs docs MCP in VS Code (deep link) |
| `devin-mcp` | Connect to Devin | installs docs MCP in Devin |
| `download-spec` | Download API spec | downloads OpenAPI spec (zip if several); only on API reference pages |

The exact target URLs for the third-party "Open in ..." services are not stated; an implementation chooses them
(typically a prompt that references the page's `.md` URL).

### 3.3 Custom options

Object in `options`:

| Key | Type | Required | Notes |
| - | - | - | - |
| `title` | string | yes | |
| `description` | string | yes | shown under title when menu is expanded |
| `icon` | string or object | no | defaults to an info icon. String forms: icon name from the library in `icons.library` (Font Awesome, Lucide, Tabler), single emoji, URL, or project file path. Object: `{ name (required), style?, library? }`; `style` in `regular`, `solid`, `light`, `thin`, `sharp-solid`, `sharp-regular`, `sharp-light`, `sharp-thin`, `sharp-duotone-solid`, `duotone`, `brands`; `library` in `fontawesome`, `lucide`, `tabler` |
| `href` | string or object | yes | string = plain link; object = `{ base: string (required), query?: [{ key: string, value: string }] }` |

Placeholders substituted in query `value`: `$page` (current page Markdown), `$path` (current page path), `$mcp` (docs MCP
server URL).

### 3.4 Where displayed

Page header (default) or TOC sidebar (`display: "toc"`). Analytics events on use are in section 8.

---

## 4. Search

### 4.1 Configuration

| Key / setting | Where | Type, default |
| - | - | - |
| `search.prompt` | docs.json | string; placeholder text of the empty search input; default not stated |
| `boost` | page frontmatter | positive number; default `1` (= none); recommended range 0.1 to 10 |
| `boost` | navigation group object in docs.json | positive number; applies to every page beneath |
| `searchable` | page frontmatter | boolean, default `true`; `false` removes page from site search and assistant context only |
| `keywords` | page frontmatter | string[]; raises relevance in site search and assistant (not counted as a title match) |
| `noindex` | page frontmatter | boolean; removes from search engines and also from sitemap, `llms*.txt`, MCP search |
| results per query | dashboard setting | integer 1 to 100, default `6` |
| result snippets | dashboard toggle | default off |
| full-page search results | dashboard toggle | default off |
| search filters | dashboard toggle **(paid)** | default not stated |

(Dashboard settings need an equivalent config key in a self-hosted build; Mintlify does not expose them in docs.json.)

### 4.2 What is indexed

- Navigable pages (default language and every language/version for search with filters), chunked by section; ranking
  works per chunk.
- Excluded: hidden pages (unless `seo.indexing: "all"`), `noindex: true`, `searchable: false`, anything matched by
  `.mintignore`.
- Search is described as semantic plus keyword (full-text). A 404 page uses the same search to suggest related pages.
- Fully authenticated content is restricted by user group.

### 4.3 Ranking

1. Group by match quality: title matches highest; then section-heading matches and exact-phrase text matches; partial
   matches lowest.
2. Within a group, order by relevance score multiplied by boost.
Consequences: boost never lifts a result into a higher group; to win a query make the term appear in `title`.
Boost inheritance: nearest ancestor group that sets `boost`; child page or nested group overrides; frontmatter `boost`
wins over inherited.

### 4.4 UI

- Search button at the bottom of the sidebar/navbar opens a modal; shows `search.prompt` placeholder.
- The global search shortcut itself is not stated in these pages (the dashboard editor uses Cmd/Ctrl+K; the docs-site
  shortcut is not given here). In the search modal, Option+Enter (macOS) / Alt+Enter (Windows) sends the query to the AI
  assistant.
- With full-page results on, the modal shows a `Search for "<query>"` row that opens `/search?q=<query>`; results page
  shows up to 50 results, 10 per page; non-default languages use `/{language}/search`; page is `noindex`.
- Result snippet (optional): single line, centered on first query match with highlighted terms; falls back to the start
  of the page if no match or empty query.
- Filters (paid): dropdowns Product (if more than one product in navigation), Version (if versions), Section (if tabs;
  lists tabs containing pages in selected product+version; hidden tabs only when results include their pages;
  external-link-only tabs omitted). Results page URL query: `q`, `product`, `version`, `tab` (e.g.
  `/search?q=auth&product=api&version=v2&tab=Guides`). Changing Product clears Version and Section; changing Version
  clears Section if that tab does not exist in the new version.
- Result rows: title, breadcrumbs, optional snippet.

### 4.5 REST search endpoint (assistant API family, optional)

| Item | Value |
| - | - |
| Search | `POST /v1/search/{domain}` on Mintlify's discovery API (`https://api.mintlify.com/discovery/...`) |
| Page content | `POST /v1/page/{domain}`: full text of a page by path; use after a search |
| Auth | assistant API key; neither call consumes credits |
| Rate limit | 10,000 requests per organization per hour |
| Request/response schemas | **not stated** (the public pages only link to an OpenAPI file). Described capabilities: semantic plus keyword, configurable filtering, pagination |

A self-hosted implementation should define: `{ query, filter?, pageSize?, page? }` -> `{ results: [{ path, title,
snippet }] }`; this shape is an implementer choice, not Mintlify's.

---

## 5. SEO

### 5.1 docs.json `seo` and related keys

| Key | Type | Default | Notes |
| - | - | - | - |
| `description` | string | not stated | site description; SEO and AI; used in `llms.txt` blockquote |
| `seo.indexing` | `"navigable"` \| `"all"` | `navigable` | `all` indexes pages outside navigation too (sitemap, search, assistant, MCP, `llms.txt`) |
| `seo.metatags` | object (name -> string) | none | injected into every page |
| `seo.paths` | array of `{ path, metatags }` | none | folder-scoped tags |
| `seo.organization` | object | derived | JSON-LD publisher; keys below |
| `seo.trailingSlash` | boolean | `false` | trailing-slash canonical, `og:url`, sitemap, generated internal links; no route change |
| `metadata.timestamp` | boolean | `false` | show last-modified date on every page; frontmatter `timestamp` overrides |
| `thumbnails.background` | string (path) | none | background for generated OG image |
| `thumbnail` | object in page frontmatter or navigation section | none | per-page/section OG override (field list lives in appearance settings, not these pages) |

`seo.paths` rules: `path` is a folder relative to docs root, no leading/trailing slash, each path unique; `metatags`
values must be non-empty strings. Precedence low to high: `seo.metatags` < matching `seo.paths` entries (longer path
beats shorter) < page frontmatter. Matching is on URL path, so translated folders need their own entries (`guides/v1`
does not cover `es/guides/v1`). A `canonical` key inside `seo.paths` is ignored.

`seo.organization` keys (all optional): `id` (default `<site origin>/#organization`), `name` (default site name),
`legalName`, `url`, `logo` (default docs logo), `sameAs` (string[] of profile URLs).

### 5.2 Default tags generated on every page

| Tag | Value |
| - | - |
| `charset` | `utf-8` |
| `og:type` | `website` |
| `og:site_name` | site name |
| `twitter:card` | `summary_large_image` |
| title | `"<Page Title> - <Site Name>"` |
| `og:title` | page title |
| `twitter:title` | `og:title`, else page title |
| `description` | page description |
| `og:description` | page description |
| `twitter:description` | `og:description`, else page description |
| `canonical` | built from page URL (with base canonical + path if `seo.metatags.canonical` set) |
| `og:url` | canonical URL |
| `robots`, `noindex`, `keywords` | from page metadata |
| `og:image` + `og:image:width`=1200 + `og:image:height`=630 | generated image |
| `twitter:image` + width 1200 + height 630 | generated image |
| `applicationName` | site name |
| `generator` | `Mintlify` (for compatibility; an implementation may set its own) |
| `apple-mobile-web-app-title`, `msapplication-TileColor` | from config |
| favicons/icons | from config |
| sitemap reference link | yes |

### 5.3 Frontmatter keys that act as meta tags

`title`, `description`, `canonical`, `keywords` (YAML array), `og:title`, `og:description`, `og:image`, `og:url`,
`og:type`, `og:image:width`, `og:image:height`, `twitter:title`, `twitter:description`, `twitter:image`, `twitter:card`
(`summary`, `summary_large_image`), `twitter:site`, `twitter:image:width`, `twitter:image:height`, `noindex`, `robots`.
Keys with colons must be quoted in YAML. Twitter tags inherit from Open Graph equivalents. Frontmatter can also override a
custom tag already declared in `seo.metatags`/`seo.paths` (non-empty string); it cannot introduce undeclared custom tags;
non-string values ignored. Other frontmatter flags tied to SEO: `hidden: true` (treated as `noindex: true` and excluded
from sitemap, search, assistant, MCP), `structuredData`, `boost`, `searchable`, `timestamp`.

### 5.4 Accepted `seo.metatags` keys (reference list)

General: `robots`, `charset`, `viewport`, `description`, `keywords`, `author`, `googlebot`, `google`,
`google-site-verification`, `generator`, `theme-color`, `color-scheme`, `canonical`, `format-detection`, `referrer`,
`refresh`, `rating`, `revisit-after`, `language`, `copyright`, `reply-to`, `distribution`, `coverage`, `category`,
`target`, `HandheldFriendly`, `MobileOptimized`.
Apple/Microsoft: `apple-mobile-web-app-capable`, `apple-mobile-web-app-status-bar-style`, `apple-mobile-web-app-title`,
`application-name`, `msapplication-TileColor`, `msapplication-TileImage`, `msapplication-config`.
Open Graph: `og:title`, `og:type`, `og:url`, `og:image`, `og:description`, `og:site_name`, `og:locale`, `og:video`,
`og:audio`.
Twitter: `twitter:card`, `twitter:site`, `twitter:creator`, `twitter:title`, `twitter:description`, `twitter:image`,
`twitter:image:alt`, `twitter:player`, `twitter:player:width`, `twitter:player:height`, `twitter:app:name:iphone`,
`twitter:app:id:iphone`, `twitter:app:url:iphone`.
Article: `article:published_time`, `article:modified_time`, `article:expiration_time`, `article:author`,
`article:section`, `article:tag`.
Book: `book:author`, `book:isbn`, `book:release_date`, `book:tag`.
Profile: `profile:first_name`, `profile:last_name`, `profile:username`, `profile:gender`.
Music: `music:duration`, `music:album`, `music:album:disc`, `music:album:track`, `music:musician`, `music:song`,
`music:song:disc`, `music:song:track`.
Video: `video:actor`, `video:actor:role`, `video:director`, `video:writer`, `video:duration`, `video:release_date`,
`video:tag`, `video:series`.
Behaviourally the object is an open string map; any key is emitted as a meta tag.

### 5.5 Structured data (JSON-LD)

One `<script type="application/ld+json">` per indexable page with a connected `@graph` and stable `@id`s:
`Organization` (from `seo.organization` or derived), `WebSite`, `WebPage` (description, modification dates),
`BreadcrumbList` (from navigation hierarchy), and a main entity: `TechArticle` for docs pages, `APIReference` for pages
with `api`, `openapi` or `asyncapi` frontmatter. Fields without values are omitted. Pages with `noindex: true` emit no
structured data.
Frontmatter `structuredData`: a single entity, a list, or a full JSON-LD document with top-level `@graph`; each entity
needs `@type` (entities without it are dropped); `@context` may be omitted; appended after generated entities.

### 5.6 Open Graph image generation

- Every page gets a generated 1200x630 PNG showing: site logo (`logo`), page `title`, page `description`, using the site
  primary color (`colors`). Optional `thumbnails.background` image behind the overlay.
- Authenticated sites: generated only for public pages; private pages have no auto `og:image`.
- Setting `og:image` (global in `seo.metatags` or per page in frontmatter) replaces the generated image with the static
  URL entirely (no overlay).
- Local preview route: `/_mintlify/og/<page-path>.png` (`index.png` for home), regenerated per request; the CLI
  command `mint og` previews it.
- Navigation section or page `thumbnail` object overrides generation settings (keys not stated here).

### 5.7 Canonical URLs

- Global: `seo.metatags.canonical` = base origin; each page's path is appended.
- Per page: frontmatter `canonical` wins over global and auto value.
- No canonical via `seo.paths`.
- Default (no config): built from the page's public URL.
- Local builds may show an artifact path segment; only deployed output is authoritative.

### 5.8 Noindex and indexing controls (summary)

| Control | Effect |
| - | - |
| frontmatter `noindex: true` | robots noindex meta; removed from sitemap, search, assistant, MCP, `llms*.txt`; no JSON-LD |
| frontmatter `hidden: true` | same as `noindex: true` |
| frontmatter `robots: "<value>"` / `seo.metatags.robots` | robots meta only; page stays in sitemap, search, assistant |
| frontmatter `searchable: false` | removed from search and assistant only; stays crawlable and in sitemap |
| `seo.indexing: "all"` | include hidden/non-navigation pages everywhere |
| project-wide "Don't index project" (dashboard) | `noindex, nofollow` on all pages; empty sitemap; disallow-all `robots.txt` with `Content-Signal: ai-train=no, search=no, ai-input=no`; `llms.txt` 404; search/assistant/MCP still work; `llms-full.txt` still served; takes precedence over per-page settings; custom `robots.txt` still served unchanged; toggling redeploys |
| `.md` URL responses | `X-Robots-Tag: noindex` |
| search results page | `noindex` |

### 5.9 Broken links and 404

- Unknown HTML URL: custom 404 page with related-page suggestions from search. Unknown `.md` URL: Markdown 404 (see 1.6).
- Redirects: `redirects` config exists (referenced for feedback matching) but is specified elsewhere.
- Link checker behaviour (`mint broken-links`) is not covered in these pages; internal link-check traffic
  (`Mintlify-LinkChecker` UA) is excluded from analytics.

---

## 6. Feedback

All feedback features are toggled in the dashboard (Site > Reader features), not in docs.json. If analytics telemetry
is disabled (`integrations.telemetry.enabled: false`), feedback cannot be enabled. Plan: thumbs rating requires
Pro/Enterprise; contextual, section and code-snippet feedback require Enterprise **(paid)**.

| Feature | UI | Recorded |
| - | - | - |
| Thumbs rating | up/down on each page | page path, vote, timestamp |
| Contextual feedback | free-text comment about the page; optional email field if email collection enabled | comment text, sentiment, page, date, optional email |
| Section feedback | "Was this section helpful?" at the end of every section that begins with an `##` heading, except pages in `center`, `custom`, `frame` mode; optional comment after voting | page path plus section anchor (e.g. `/quickstart#install-the-cli`), vote, comment, date |
| Code snippet feedback | feedback on a code block | type `Code blocks`, comment, page |
| Edit suggestions ("edit this page") | link/flow letting users propose an edit; public repositories only | opens a change against the source file |
| Raise issues | create an issue from the site; public repositories only | issue in the repo |
| Agent feedback (beta) | via MCP `submit_feedback` tool | `path`, `comment`; stored as unhelpful; source `agent` |

Dashboard views (optional for open-source): "Page ratings" card (pages and sections, sort Most negative/Most positive,
filter All/Pages/Sections; section details list each vote with date and comment) and "Detailed feedback" card (only
entries with written content; filters Sentiment positive/negative and Type Comments/Sections/Agent feedback/Code
blocks). Dismiss action removes a feedback from Detailed feedback (not allowed for section comments). Export: CSV.
Assistant response thumbs are tracked separately and do not count toward feedback totals. Retrieval API: analytics
feedback endpoint with `source=agent` filter (path/shape otherwise not stated).
Config key names for "edit this page"/"raise issue" in docs.json are not given on these pages.

---

## 7. AI assistant (optional layer)

> OPTIONAL. Everything in this section requires an LLM, retrieval over the docs and a hosted backend; a first
> compatible release can ship without it. Requires Pro/Enterprise in Mintlify **(paid)**.

### 7.1 Behaviour

- Chat on the docs site that answers only from published docs and OpenAPI specs plus configured external sources; says
  so instead of guessing when nothing relevant is found. Cites pages with links. Can write code examples from docs,
  explain screenshots/diagrams, answer API questions from specs.
- Indexes on publish (new/updated/deleted content immediately); never indexes draft branches or previews.
- Content scope: hidden pages excluded unless `seo.indexing: "all"`; `searchable: false` and `noindex` pages excluded;
  `<Visibility for="agents">` content is visible to it; group-gated pages/sections respected per signed-in user.
- Secret redaction: each message, attachment text and context is scanned for credential-like values (API keys, tokens,
  passwords in URLs, JWTs, private keys); matches replaced by `[REDACTED_SECRET]` before the model sees them or storage.
  Images are not scanned.
- Bot protection: optional invisible CAPTCHA (hCaptcha); CSP must allow `hcaptcha.com` and `*.hcaptcha.com`; assistant
  API host is `leaves.mintlify.com`.
- Unanswered conversations list in analytics (dashboard feature).

### 7.2 Entry points and UX

| Entry point | Detail |
| - | - |
| Navbar button | next to search; icons only on phones/tablets; selector `[data-layout-item="assistant-entry"]` |
| Assistant bar | bottom of docs pages on theme version 2 only; hidden on custom-mode pages and while the chat panel is open; selector `[data-layout-item="assistant-bar"]`. Answers open in a card above the bar (under 640px width, the chat panel instead). Card actions: Open in side panel, Minimize (or Esc); minimized bar shows question + stop button, then "Answer ready" + View |
| Keyboard | Cmd+I (macOS) / Ctrl+I (Windows) opens the chat panel; Option+Enter / Alt+Enter in search modal sends the query |
| URL deep link | `?assistant` opens the panel; `?assistant=<url-encoded message>` also submits it |
| Contextual menu | `assistant` option |
| Text selection | "Add to assistant" button on highlighted text |
| Code blocks | "Ask Assistant" button; adds block as context |
| Contact form | selector `[data-layout-item="assistant-contact-form"]` |

Context added by the user: highlighted text, code blocks (multiple allowed), file attachments (max 5 MB each, max 10 per
message; images JPEG/PNG/GIF/WebP/SVG, PDF, and many code/text types e.g. JS/TS, Python, HTML, CSS, Markdown, MDX, JSON,
YAML, XML, SQL, CSV, text, shell, GraphQL, TOML, Go, Rust, Ruby, Java, Kotlin, Swift, C/C++, C#, PHP, Lua, R, Scala).
The assistant also knows the current page.
Rename/restyle by CSS on the data-layout selectors; chat panel, code-block button, tooltip and screen-reader labels stay
"Assistant".

### 7.3 Configuration

Dashboard: enable/disable; "Require login to use the assistant" (needs auth, paid); up to 3 starter questions
(persistent, or generated per current page); bot protection; external sources **(paid)**; routing. Files in repo:

| File | Role |
| - | - |
| `.mintlify/Assistant.md` (also accepted: `ASSISTANT.md`) | custom system instructions appended to (not replacing) defaults; must live under `.mintlify/` or be `.mintignore`d, else it is publicly served at `/assistant.md` |
| `.mintlify/assistant/skills/<slug>/skill.md` | topic guides loaded on demand; frontmatter `name`, `description`; body truncated near 6,000 tokens; slug = lowercase letters, digits, hyphens, unique (duplicates: only one published, warning logged); redeploy needed; up to 3 skills loaded per response; assistant sees name/slug/description list in its prompt; earlier loaded skill content removed from history on follow-ups; skills on by default if any exist |

External sources filter syntax: `example.com`, `docs.example.com`, `*.example.com`, and path form
`docs.example.com/api`; multiple entries allowed; must be public, non-JS-rendered.

Local preview: sign in (`mint login`), then `mint dev` serves the assistant against the same indexed content.
Bring-your-own-model (enterprise): providers OpenRouter, Anthropic, OpenAI, Amazon Bedrock, Microsoft Foundry; per project.

### 7.4 Support and sales routing (hand-off)

| Option | User sees | Destination |
| - | - | - |
| Email | in-chat contact form (first name, last name, company, company email, message) | support email |
| Link | card linking to support URL (http/https, no credentials) with `threadId` query param appended | help center/portal |
| Direct support ticketing **(paid)** | same contact form | ticket in Plain or Zendesk (contact details, message, first 3 assistant messages; link to full conversation if longer) |
| Contact form off | plain-text support email instead of form | |

Sales: triggered by pricing/plans/upgrades/quotes/demos; options Email (sales email + form) or Link (sales URL included
in the answer).
Plain API key scopes: `customer:create`, `customer:edit`, `customer:read`, `thread:create`, `thread:read`.

### 7.5 Message endpoint

| Item | Value |
| - | - |
| URL | `POST https://api.mintlify.com/discovery/v2/assistant/{domain}/message` (v1 `/discovery/v1/assistant/{domain}/message` returns `410 Gone`) |
| Auth | assistant API key, server-side only (never from the browser; use a proxy route) |
| Compatibility | Vercel AI SDK v5+ (`useChat` with `DefaultChatTransport`) |
| Rate limit | 10,000 requests per organization per hour |

Request body fields:

| Field | Type / meaning | Required |
| - | - | - |
| `messages` | AI SDK UI messages: `{ id, role, parts: [...] }`; text part `{ "type": "text", "text": "..." }`; attachments are `{ "type": "file", "filename", "mediaType", "url" (data URL) }`; `content` string and `data` role no longer accepted | yes |
| `fp` | fingerprint string; `"anonymous"` or a unique user id | yes |
| `retrievalPageSize` | number of search results to use (recommended 5) | yes |
| `context` | array of `{ type: "code" \| "textSelection", value: string, path?: string, elementId?: string }` | no |
| `currentPath` | current page path, max 200 characters | no |
| `threadId`, `threadKey`, `regenerate`, `filter` | listed as unchanged v1 fields; types and semantics not stated | no |

Response: server-sent events in the AI SDK UI message stream format: each event `data: {json}`; text arrives as
`text-delta` events; stream ends with `data: [DONE]`. Headers on the response: `X-Thread-Id`, `X-Thread-Key`,
`X-Message-Id` (thread continuity; pass back as `threadId`/`threadKey`).
Citations are carried in the message stream (exact part type not stated).

Companion endpoints: `POST /v1/search/{domain}`, `POST /v1/page/{domain}` (section 4.5).
A conversation-transcript fetch (`Get assistant conversation thread`) exists in the analytics API for support tools
(`threadId`); its path is not stated here.

### 7.6 Narration (optional, paid)

"Listen to this page" player at top of narratable pages (very short or non-prose pages excluded; not for authenticated
projects). Audio generated on demand from the published page and streamed; reads title, description, body; spoken cues for
steps/tabs/callouts/accordions; skips code blocks, tables, media, API fields. Highlights and scrolls to current sentence;
speed 0.8x to 2x; navigating away stops it. Dashboard toggle "Page narration".

---

## 8. Traffic classification and analytics events

### 8.1 Human vs agent vs crawler

Two kinds of recorded view:

| View | Recorded by | When |
| - | - | - |
| HTML page view | browser JS on the site | after render; non-JS clients never emit it |
| Markdown view | server/edge | page served as Markdown (by rule in 1.6), or `llms.txt`, `llms-full.txt`, `skill.md` fetched, or a known AI-agent UA requests an HTML page |

Each view stores path, referrer, IP, user agent, UTC timestamp. Internal traffic (`mintlify-revalidation`,
`Mintlify-LinkChecker` UA substrings) is dropped before counting.

Classification uses only the UA string; case-insensitive substring; four ordered lists, first match wins, no match =
`human`.

| Order | Category | Export column | Meaning |
| - | - | - | - |
| 1 | AI answers | `aiViews` | assistant fetching live for a person |
| 2 | Search index | `searchIndexViews` | search/AI-search indexers |
| 3 | Training | `trainingViews` | model-training crawlers |
| 4 | Other AI | `otherAiViews` | SEO tools, headless browsers, misc bots |
| 5 | Human | `humanViews` | no match |

Dashboard totals: **Humans** = HTML views in category human. **Agents** = all views in AI answers + Markdown views in
category human (appear in "Browser" and "HTTP clients" buckets). Search index, training and other AI appear only in
exports.

UA token lists (copy exactly):

- AI answers: `ChatGPT-User`, `chatgpt`, `Claude-User`, `claude-code`, `Cursor`, `Opencode`, `WarpBot`,
  `Perplexity-User`, `Google-Agent`, `GoogleAgent`, `Google-NotebookLM`, `Google-Read-Aloud`, `MistralAI-User`,
  `Copilot`, `Amzn-User`, `DuckAssistBot`, `xAI-SearchBot`, `Grok-DeepSearch`, `Meta-ExternalFetcher`, `Kimi-User`,
  `Qwen-User`, `Amazon-Bedrock-AgentCore-Browser`, `Shap-User`.
- Search index: `OAI-SearchBot`, `Claude-SearchBot`, `PerplexityBot`, `Google-InspectionTool`, `Googlebot`,
  `MistralAI-Index`, `Bingbot`, `msnbot`, `Amzn-SearchBot`, `meta-webindexer`, `Kimi-SearchBot`, `TikTokSpider`,
  `Baiduspider`, `YouBot`, `Petalbot`, `YisouSpider`, `Sogou web spider`, `Coveobot`, `amazon-kendra`,
  `Algolia Crawler`, `ref-tools-crawler`, `ShapBot`, `AteveSearchSourceUrlDiscovery`, `YandexBot`, `YandexMobileBot`,
  `YandexAccessibilityBot`, `YandexRenderResourcesBot`, `YandexImages`, `YandexNews`, `YandexWebmaster`, `Yeti/`,
  `360Spider`, `SeznamBot`, `Exabot`.
- Training: `GPTBot`, `ClaudeBot`, `GoogleOther`, `Google-Extended`, `Google-CloudVertexBot`, `Applebot-Extended`,
  `Applebot`, `Amazonbot`, `Meta-ExternalAgent`, `KimiBot`, `Bytespider`, `ERNIEBot`, `QwenBot`, `ChatGLM-Spider`,
  `DeepSeekBot`, `Deepseek`, `cohere-ai`, `cohere-training-data-crawler`, `AI2Bot`, `AI2Bot-Dolma`, `CCBot`,
  `PanguBot`, `ClueWeb-Crawler`.
- Other AI: `OAI-AdsBot`, `GrokBot`, `xAI-Bot`, `xAI-Grok`, `xAI-Web-Crawler`, `Grok`, `meta-externalads`,
  `facebookexternalhit`, `FacebookBot`, `Facebookbot`, `Doubaobot`, `YiyanBot`, `TongyiBot`, `AliyunBot`, `diffbot`,
  `FirecrawlAgent`, `SemrushBot-OCOB`, `SERankingBacklinksBot`, `Omgili`, `Omgilibot`, `webzio-extended`,
  `ImagesiftBot`, `VelenPublicWebCrawler`, `TurnitinBot`, `Timpibot`, `ICC-Crawler`, `DataForSeoBot`, `AwarioBot`,
  `AwarioSmartBot`, `AwarioRssBot`, `Kangaroo Bot`, `Sentibot`, `img2dataset`, `Meltwater`, `Seekr`, `peer39_crawler`,
  `Scrapy`, `Cotoyogi`, `aiHitBot`, `Factset_spyderbot`, `Barkrowler`, `HubSpot Crawler`, `AhrefsBot`, `SemrushBot`,
  `SiteAuditBot`, `AdsBot-Google`, `YaDirectFetcher`, `Google-Adwords`, `Screaming Frog`, `DotBot`, `MJ12bot`,
  `BLEXBot`, `serpstatbot`, `SEOkicks`, `trendictionbot`, `archive.org_bot`, `Decimal Bot`, `WebThreeCrawler`,
  `scopy-docs-crawler`, `quigon-manifest-fetcher`, `HeadlessChrome`, `PhantomJS`.

Caveat: UA is trusted as sent; a browser-UA client that fetches HTML counts as human; a person opening a `.md` URL counts
as an agent view.

### 8.2 Third-party analytics integrations

Configured under `docs.json` `integrations`. Only public keys; never private keys. Any number of providers.

| Key | Fields (required unless noted) |
| - | - |
| `adobe` | `launchUrl` |
| `amplitude` | `apiKey` |
| `clarity` | `projectId` |
| `clearbit` | `publicApiKey` |
| `cookies` | `key` (optional), `value` (optional) |
| `fathom` | `siteId` |
| `ga4` | `measurementId` |
| `gtm` | `tagId` |
| `heap` | `appId` |
| `hightouch` | `writeKey`; `apiHost` (optional) |
| `hotjar` | `hjid`, `hjsv` |
| `koala` | `publicApiKey` |
| `logrocket` | `appId` |
| `mixpanel` | `projectToken`; `region` (optional); `options` (optional) |
| `pirsch` | `id` |
| `plausible` | `domain` |
| `posthog` | `apiKey`; `apiHost` (optional) |
| `segment` | `key`; `cdnUrl` (optional) |
| `telemetry` | `enabled` (boolean) |

Events flow as soon as a provider is configured. All names use the `docs.` prefix.

| Group | Event | Fires when |
| - | - | - |
| Navigation | `docs.content.view` | page viewed (only sent to providers that do not auto-track page views) |
| | `docs.content.md.view` | Markdown version viewed |
| | `docs.navitem.click` | header nav item clicked |
| | `docs.navitem.cta_click` | header CTA button clicked |
| | `docs.footer.powered_by_mintlify_click` | "Powered by" link clicked |
| Search | `docs.search.query` | search query run |
| | `docs.search.close` | search bar closed |
| | `docs.search.result_click` | result opened; property `inputMethod` is `keyboard` (Enter on highlighted) or `mouse` |
| Code/API | `docs.code_block.copy` | code copied |
| | `docs.code_block.ask_ai` | "ask assistant" on code block |
| | `docs.api_playground.request` | playground request sent |
| Components | `docs.accordion.open`, `docs.accordion.close` | accordion toggled |
| | `docs.expandable.open`, `docs.expandable.close` | expandable toggled |
| Assistant | `docs.assistant.enter` | assistant opened |
| | `docs.assistant.completed` | chat session completes |
| | `docs.assistant.source_click` | citation clicked |
| | `docs.assistant.suggestion_click` | suggested question clicked |
| | `docs.assistant.ask_ai_on_text_selection` | text selected then "Ask AI" |
| | `docs.assistant.shared` | conversation shared |
| | `docs.assistant.thumbs_up`, `docs.assistant.thumbs_down` | rating on a response |
| | `docs.assistant.spam_detected` | spam in user message |
| Agent (Mintlify-specific) | `docs.autopilot.suggestion.created`, `docs.autopilot.suggestion.no_suggestion` | doc-maintenance agent outcomes |
| Contextual menu | `docs.context_menu.copy_page` | Copy page |
| | `docs.context_menu.copy_mcp_link` | Copy MCP Server |
| | `docs.context_menu.copy_add_mcp_command` | Copy MCP install command |
| | `docs.context_menu.ai_provider_click` | "Open in <provider>" |
| | `docs.context_menu.install_mcp_server` | Connect to Cursor/VS Code/Devin |

Event payload property names beyond `inputMethod` are not stated.

---

## 9. PDF export

**(paid: enterprise)** Two surfaces:

1. Whole-site/selected-pages export from the dashboard: scope `All content` or `Selected pages`; options Page format
   (page size), Languages (when multilingual), Scale, Include footer (page number and title at the bottom of each page).
   Output is a single PDF with images, links and a navigable table of contents; includes pages from every user group
   (so restricted content is readable by anyone holding the file). One export at a time. Statuses: `Queued`, `Exporting`,
   `Ready`, `Failed`, `Canceled`. User is emailed a download link; history supports Download, Cancel, Delete.
2. Per-page PDF: contextual-menu option `download-pdf` (section 3). Narration and PDF export routes are never
   content-negotiated to Markdown.

For an open-source build, a print stylesheet plus a headless-browser "print to PDF" route is the natural equivalent.

---

## 10. Gaps and ambiguities

- Search REST endpoints (`/v1/search/{domain}`, `/v1/page/{domain}`) and assistant `threadId`/`threadKey`/`regenerate`/
  `filter` semantics: request and response schemas are not in the public pages.
- Docs-site search keyboard shortcut and modal key bindings (other than Option/Alt+Enter) are not stated in these pages.
- Exact URL templates for "Open in ChatGPT/Claude/Perplexity/Grok/AI Studio/Devin" and the Devin/Devin-Desktop install
  links are not stated.
- Edit-suggestion and raise-issue config keys, and the `thumbnail` object's fields, are specified outside these pages.
- Default of `markdown.schema` is implied true, not stated as a default; names of the MCP search/filesystem tools and
  their parameter names are site-specific/not stated.
- Whether `Link` header also lists `sitemap`/`oauth` relations beyond those shown, and the exact robots.txt `Sitemap:`
  line, are not stated.
- The 100 KB (llms-full warning) vs 100,000 characters (llms.txt split) thresholds are stated in different units; treat
  both as approximate.
- Tool for freshness: skill.md generation by LLM "up to 24 hours" has no specified algorithm.
