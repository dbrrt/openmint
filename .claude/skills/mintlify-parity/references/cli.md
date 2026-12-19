# Mintlify CLI (`mint`) parity spec

Scope: the command surface, flags, exit codes, local preview behaviour, check commands, project scaffolding, and the editor extension of Mintlify's `mint` CLI, as an implementer's reference for an equivalent open-source CLI. Items that only talk to Mintlify's hosted service are marked "(hosted)" and are optional for a self-hosted build.

Sources: /cli/commands, /cli/index, /cli/install, /cli/mdx-extension, /cli/preview, /cli/agent-signup (skim), plus /deploy/export for `mint export`.

Table of contents: 1 Package and runtime; 2 Global flags; 3 Config and credential files; 4 Dev preview; 5 Check commands (validate, broken-links, a11y, score); 6 Content and project commands (new, format, og, migrate, upgrade, export); 7 Account/hosted commands; 8 Telemetry; 9 MDX editor extension; 10 Gaps.

## 1. Package and runtime

| Item | Value |
| - | - |
| npm package | `mint` (legacy package `mintlify` must not be installed alongside; uninstall it if both exist) |
| Binary name | `mint` |
| Install | `npm i -g mint` or `pnpm add -g mint`; also runnable ad hoc as `npx mint <cmd>` |
| Node.js | v22.20.0 or later; Node 25 is unsupported; LTS recommended |
| Auto update | Global installs self-update in the background after a command; local installs and `npx` runs print a reminder to run `mint update`. Disabled by `mint config set autoUpdate false` |
| Local client cache | `~/.mintlify` folder (deleting it is the documented reset for "unknown error"); the preview client is downloaded from `releases.mintlify.com`; `mint version` shows client version `none` if that download is blocked |
| Native dependency | `sharp` (image processing); failure message "Could not load the sharp module" means outdated Node |
| Known fixed bug | Before CLI 4.0.1125, `npx mint` run inside a docs repo could mis-detect itself as a dev build and call localhost instead of production |

CI usage pattern: install globally, then run `mint format` (exit 1 on parse failure; CI then checks `git status --porcelain` for a diff) and `mint validate` (exit 1 on any rule error; warnings do not fail).

## 2. Global flags (all commands)

| Flag | Type | Default | Behaviour |
| - | - | - | - |
| `--telemetry`, `-t` | boolean (`true`/`false`) | enabled | Enable or disable usage telemetry; persisted |
| `--region` | `us` or `eu` | `us` | Region to connect to; saved for later commands. One-shot alternative: env `MINTLIFY_REGION=eu`. In `eu`: `mint deploy`, `mint claim`, `mint analytics` are unavailable and telemetry is always off |
| `--help`, `-h` | flag | - | Help for the command |
| `--version`, `-v` | flag | - | CLI version; alias of `mint version` |

## 3. Config and credential files

| Path / store | Read or written by | Contents |
| - | - | - |
| `~/.config/mintlify/config.json` | `mint config`, `--telemetry`, `--region` | Persistent defaults (keys below) and telemetry preference |
| `~/.config/mintlify/telemetry-session.json` | telemetry | Session id; replaced after 30 minutes of inactivity |
| OS credential store (for example macOS Keychain) | `mint login`, `mint logout`, `mint signup` | Account credentials (hosted) |
| `~/.mintlify/` | all commands needing the client | Cached preview client and state |
| `docs.json` (project root) | dev, validate, export, og, upgrade, add-domain | Site config; generated on the fly by `mint dev` if absent |
| `.mintignore` (project root) | dev, broken-links, format | Ignore patterns (gitignore style); ignored files that are linked to report as broken |
| `.gitignore` | `mint format` | Paths skipped when walking |
| `.mcp.json`, `.codex/config.toml`, `.cursor/mcp.json` (project) or `~/.claude.json`, `~/.codex/config.toml` (or `$CODEX_HOME/config.toml`), `~/.cursor/mcp.json` (global) | `mint agent setup` | MCP server entry named `mintlify` |
| `.github/workflows/mintlify.yml` | `mint deploy --github` | Generated workflow (hosted) |

`mint config <subcommand> <key> [value]`:

| Subcommand | Behaviour |
| - | - |
| `set <key> <value>` | Store value |
| `get <key>` | Print value |
| `clear <key>` | Remove value |

| Key | Meaning | Used by |
| - | - | - |
| `subdomain` | Default docs subdomain; each region keeps its own | dev, analytics, add-domain, score |
| `dateFrom` | Default analytics start date | analytics |
| `dateTo` | Default analytics end date | analytics |
| `autoUpdate` | `false` disables auto update | all |
| `region` | `us` or `eu` (same as `--region`) | all |

Environment variables: `MINTLIFY_REGION`, `MINTLIFY_TELEMETRY_DISABLED=1`, `DO_NOT_TRACK=1`, `CI` (suppresses auto-open in `mint og`), `CLAUDE_CONFIG_DIR` and `CODEX_HOME` (affect `mint agent setup --global`).

## 4. `mint dev` (local preview)

Usage: `mint dev [flags]`. Run in the docs root.

| Flag | Type | Default | Behaviour |
| - | - | - | - |
| `--port` | number | `3000` | Port. If in use, the CLI automatically tries the next available port |
| `--host` | boolean | off | Listen on the network (otherwise localhost only); prints a network URL |
| `--no-open` | boolean | off | Do not open the browser (default is to open it) |
| `--groups` | space-separated list | none | Mock these user groups; implies signed-in reader |
| `--signed-in` | boolean | off | Preview as signed-in reader with no groups. Without `--signed-in` or `--groups`, the preview is the signed-out view |
| `--disable-openapi` | boolean | off | Skip OpenAPI processing for speed |
| `--disable-prefetch` | boolean | off | Disable navigation prefetching (pages then compile only on navigation) |
| `--local-schema` | boolean | off | Allow OpenAPI files served from local HTTP |
| `--classic` | boolean | off | Use the classic client instead of the default one |

Behaviour:
- Serves at `http://localhost:3000`; changes appear live as files are edited (hot reload).
- Runs the component checks (section 5.1) while editing: prints a summary line with the path to a JSON report of current warnings, then new warnings on each save. Warns if `version` (or deprecated `themeVersion`) names a theme version that does not exist; site renders version 1 then.
- No `docs.json`: the CLI generates one from the directory structure. Rules: a group "Introduction" for root-level `.md`/`.mdx`; one group per top-level folder, nested folders become subgroups; `index` and `readme` first in a group, others alphabetical (numeric-aware); group name is the folder name minus a leading number prefix (`01-getting-started` becomes "Getting started"); skips names starting with `.` or `_`, `node_modules`, `snippets`, and `.mintignore` matches. Site name comes from `name` in `package.json` in the directory or its parent, else the directory name.
- Search and the AI assistant in the preview need `mint login` (hosted index); the assistant uses the same index as the deployed site. Not emulated offline.
- Multi-repo non-base source: when signed in and run from a Git clone of a non-base source of a multi-repository project, the preview pulls theme, colors, logo and site-wide custom CSS/JS from the published project, serves the repo's pages at its URL path (for example `/api`), and shows only that repo's navigation. If Mintlify is unreachable it falls back to settings cached from the last preview of that repo. Not signed in or not a non-base source: standard preview.
- Not emulated: authentication flows (only mocked via `--signed-in`/`--groups`), analytics, deployments, domains.

## 5. Check commands

### 5.1 `mint validate`

Usage: `mint validate [flags]`. Runs rules against pages, snippets, navigation and OpenAPI specs, then a strict build. Output is grouped by file with line, column and rule name where available.

| Flag | Type | Default | Behaviour |
| - | - | - | - |
| `--files` | paths or globs (multiple) | whole site | Limits page checks; site-wide checks and the build still cover everything |
| `--disable` | comma list of rules/groups, or `all` | none | Turn rules off; `parse-error` is always reported. `--disable openapi` skips OpenAPI checks |
| `--enable` | comma list | all | Turn rules on; combine with `--disable all` to run only some |
| `--fix` | boolean | off | Apply automatic fixes (up to 5 passes), then re-run every rule once. Lines printed as `fixed <file>:<line> <rule>: "before" -> "after"`. Skips overlapping fixes; leaves a file unchanged if the fixed content would parse worse |
| `--format` | `text` or `json` | `text` | `json` prints one JSON report on stdout and nothing else; other console output goes to stderr |
| `--no-build` | boolean | off | Skip strict build (remote OpenAPI specs are still fetched unless `openapi` rules are disabled) |
| `--groups` | space-separated list | none | Mock user groups |
| `--local-schema` | boolean | off | Allow locally hosted OpenAPI over HTTP |

Strict build runs only when no rule reported an error and at least one selected rule needs the build. Build warnings not attributable to a rule fail as `build-failed` errors.

Exit codes: `0` no rule reported an error (warnings allowed); `1` at least one error; `2` could not run (unknown rule name, `--files` matching nothing, crash). On exit 2 nothing goes to stdout and `Error: <message>` goes to stderr.

JSON report fields: `passed` (bool); `summary` {`errors`, `warnings`, `byRule` (count per rule id)}; `diagnostics[]` {`rule`, `group`, `severity` (`error`|`warning`), `file`, optional `line`, `column`, `message`, optional `fix`}; `build` = `{ran:true, passed:bool}` or `{ran:false, reason}` with reason one of `disabled`, `errors found`, `no build rules`; `fixed[]` (only with `--fix`) {`rule`, `file`, optional `line`, `column`, `before`, `after`}.

Rules (severity: error unless noted; "build" = needs the strict build):

| Rule | Group | What it reports | Fix |
| - | - | - | - |
| `parse-error` | `content` | Files MDX cannot parse; others skip them; always on | - |
| `void-tags` | `content` | Non-self-closed HTML void elements (`<br>`, `<img>`, `<source>`, `<input>`) | self-close |
| `duplicate-h1` (warning) | `content` | First heading is an H1 repeating frontmatter `title`; skipped for `mode: custom`/`frame` | remove heading unless it has `{#id}` or is link-targeted |
| `unknown-component` | `content` | JSX components not built in, imported or exported on the page | add import if `snippets/<Name>.jsx`/`.tsx` exists |
| `undefined-variable` | `content` | `{{name}}` placeholders in pages/snippets not defined in `docs.json` `variables`; skips code | - |
| `missing-snippet` | `content` | `<Snippet file="...">` whose file is missing, after variable substitution in the path | - |
| `katex` (warning) | `content` | Math KaTeX cannot render; ignores currency like `$5` | - |
| `foreign-syntax` (warning) | `content` | Other frameworks' syntax: `:::` admonitions, Liquid tags, Hugo shortcodes, `[[wiki links]]`; runs on unparsable files, skips code; names the replacement | - |
| `missing-file` | `content` | Imported files that do not exist (build) | - |
| `import-error` | `content` | Unresolvable imports in pages/snippets (build) | - |
| `missing-nav-page` | `nav` | Navigation pages with no file (build) | - |
| `package-import` | `config` | Undeclared or conflicting npm package imports (build) | - |
| `url-collision` (warning) | `config` | Generated pages whose names differ only by case (GraphQL setup) (build) | - |
| `build-failed` | `config` | Strict build failure no other rule explains (build) | - |
| `openapi-spec` | `openapi` | OpenAPI specs in `docs.json`/`mint.json` that fail to parse/validate, overlays applied | - |
| `openapi-build` | `openapi` | OpenAPI pages the build could not generate (build) | - |

Component checks (group `content`, all warnings; also run by `mint dev`):

| Rule | Reports | Fix |
| - | - | - |
| `removed-component` | Components that no longer render (e.g. `<Tile>`, `<View>`) | `<Tip>` -> `<Check>`, `<CardGroup>` -> `<Columns>` |
| `deprecated-component` | Still render but have a replacement | rename |
| `pending-component` | Render only content, no own styling | - |
| `removed-prop` | Props components do not read | remove |
| `unknown-prop` | Props a component does not take | - |
| `invalid-value` | Prop values outside allowed set | replace when one replacement exists (e.g. `color="purple"` -> `violet`) |
| `missing-prop` | Missing prop needed to render | - |
| `component-placement` | Component part outside parent (`<Step>` outside `<Steps>`) | - |
| `dropped-child` | Child the parent does not render | - |
| `nested-link` | `<Tooltip>` whose trigger text contains a link (tooltip will not show) | - |
| `removed-page-mode` | Page modes `wide`, `center`, `frame` | - |
| `kbd-shortcut` | Shortcuts split across several `<kbd>` or unreadable | rewrite |

Only rules offering a fix change files under `--fix`: `void-tags`, `duplicate-h1`, `unknown-component`, `removed-component`, `deprecated-component`, `removed-prop`, `invalid-value`, `kbd-shortcut`. Without `--fix`, output ends with a count of issues `--fix` would fix. Standalone `mint openapi-check` is deprecated in favour of `mint validate`.

### 5.2 `mint broken-links`

Usage: `mint broken-links [flags]`. Scans `.mdx` and `.md` (not OpenAPI `.yaml/.yml/.json`), excluding `.mintignore` matches; links to ignored files report as broken.

| Flag | Type | Default | Behaviour |
| - | - | - | - |
| `--files` | paths or globs (multiple) | whole site | Limit scan; with `--check-external`, only external URLs on those pages are fetched |
| `--check-anchors` | boolean | off | Validate `/page#section` anchors against heading slugs; headings inside snippets count on pages rendering them |
| `--check-external` | boolean | off | Also fetch external URLs |
| `--check-redirects` | boolean | off | Verify `docs.json` redirect destinations resolve |
| `--check-snippets` | boolean | off | Verify snippet import paths exist |
| `--links-to` | page path (e.g. `/guides/setup` or `/guides/setup#install`) | - | Instead of checking, list every internal link pointing to that page/section with file and line; matches by resolved target (relative links and links with extension also match); exit code 0 regardless; must be a page path, not a URL or bare anchor; combinable with `--files` |

What is checked: Markdown links and images (including reference style `[text][id]`), `href` of `<a>` and `<Card>`, `src` of `<img>` and `<source>`, as plain strings or fixed braces values such as `href={"/quickstart"}`. Computed values are not checked. Links without leading `/` resolve relative to the containing page's directory (browser semantics). Root-relative links keeping `.mdx` (`/quickstart.mdx`) report as broken (add a redirect or drop the extension); relative `./quickstart.mdx` inline links are fine; reference definitions `[id]: ./quickstart.mdx` keep the extension and report broken. For snippets, relative and `#` links are checked on every page that renders the snippet and reported only if broken on at least one. Exit code on broken links: not stated.

### 5.3 `mint a11y`

Usage: `mint a11y [flags]`. Checks color contrast ratios and missing alt text on images and videos.

| Flag | Behaviour |
| - | - |
| `--skip-contrast` | Skip contrast checks |
| `--skip-alt-text` | Skip alt-text checks |

Exit code: not stated.

### 5.4 `mint score` (hosted/optional)

Usage: `mint score [url] [--format table|plain|json]` (default `table`; `plain` is TSV). Requires `mint login`. With no `url`, scores the configured subdomain. Shows overall weighted score and per-check pass/fail; checks that depend on a failed check automatically fail. Check ids:

| Check id | Verifies |
| - | - |
| `llmsTxtExists` | `llms.txt` reachable at site root |
| `llmsTxtValid` | headings, blockquote summary, Markdown links |
| `llmsTxtSize` | within size threshold |
| `llmsTxtLinksResolve` | links resolve to live pages |
| `llmsTxtLinksMarkdown` | links use Markdown syntax |
| `llmsTxtDirective` | contains usage directives |
| `llmsTxtFullExists` | `llms-full.txt` available (independent of `llmsTxtExists`) |
| `llmsTxtFullSize` | `llms-full.txt` size reasonable |
| `llmsTxtFullValid` | valid content with headings |
| `llmsTxtFullLinksResolve` | its links resolve |
| `skillMd` | `skill.md` reachable |
| `contentNegotiationMarkdown` | Markdown returned on content negotiation |
| `contentNegotiationPlaintext` | plain text returned on content negotiation |
| `mcpServerDiscoverable` | MCP server discoverable |
| `mcpToolCount` | MCP server exposes at least one tool |
| `openApiSpec` | OpenAPI/Swagger spec at a standard path |
| `robotsTxtAllowsAI` | `robots.txt` does not block AI crawlers |
| `sitemapExists` | sitemap exists |
| `structuredData` | homepage has JSON-LD `<script type="application/ld+json">`; reports block count and schema types |
| `responseLatency` | acceptable response time |

Weights and thresholds: not stated.

## 6. Content and project commands

### 6.1 `mint new [directory]`

| Flag | Type | Default | Behaviour |
| - | - | - | - |
| `--name` | string | prompt | Project name |
| `--theme` | string | prompt | Theme (also overrides a template's default theme) |
| `--template` | string | prompt | Template cloned from the `mintlify/templates` GitHub repo (interactive mode lists them) |
| `--force` | boolean | off | Non-interactive only: overwrite a non-empty directory |

No directory argument means the current directory. Non-empty target in interactive mode prompts: new subdirectory or overwrite (overwrite deletes files). Non-interactive (CI/agents) requires `--name` plus `--theme` or `--template`, otherwise prints usage and creates nothing; a non-empty directory creates nothing without `--force`. Output: a project with `docs.json` as entry point.

### 6.2 `mint format`

Rewrites every `.mdx` under the current directory in place to the canonical style, using the same MDX parser/converter as the web editor and the extension's visual mode. Skips `.gitignore` and Mintlify-ignored paths; untouched if already canonical. Prints counts of reformatted files and parse failures. Exit `1` if any file fails to parse (prints path and error); otherwise `0`. Commit or stash first.

### 6.3 `mint og [page]`

Renders the social preview (OG) PNG using `docs.json` `thumbnails` settings and page/section `thumbnail` overrides, same renderer as the live site.

| Arg/Flag | Type | Default | Behaviour |
| - | - | - | - |
| `page` | path | `index` | e.g. `guides/webhooks` |
| `--preset` | enum | from config | Theme v1: `classic`, `headline`, `minimal`. Theme v2: `ruled`, `split`, `sheet`, `frame` |
| `--surface` | `brand`/`neutral` | from config | Override |
| `--appearance` | `light`/`dark` | from config | Override |
| `--output` | path | temp file | PNG destination |
| `--no-open` | boolean | off | Do not open the image (also skipped when `CI` is set) |

Warnings (exit code unchanged): title too long for two lines; no logo or logo fails to load; font fails to load; low contrast on `brand` surface. Exit `1` if `docs.json` invalid or page missing.

### 6.4 `mint migrate`

Prints migration instructions written for coding agents.

| Flag | Values | Behaviour |
| - | - | - |
| `--from` | `confluence`, `custom`, `dita`, `docsify`, `document360`, `docus`, `docusaurus`, `fern`, `freshdesk`, `fumadocs`, `gitbook`, `github-wiki`, `helpscout`, `intercom`, `jekyll`, `mdbook`, `mkdocs`, `nextra`, `notion`, `nuxt`, `pdf`, `readme`, `redocly`, `starlight`, `vitepress`, `vuepress`, `zendesk` | Add platform guide to overview |
| `--topic` | `discovery`, `conversion`, `navigation`, `api`, `changelog`, `verify` | Print one step's detailed instructions instead of overview |
| `--agent` | `claude`, `codex`, `cursor`, `gemini` | Launch that agent's CLI in cwd with a prompt to run `mint migrate`; errors with an install hint if the agent CLI is not found |
| `--claude` | flag | Alias for `--agent claude` |

No flags: overview plus list of topics and platforms.

### 6.5 `mint upgrade [--agent claude|codex|cursor|gemini]`

Upgrades the site to the latest theme version. Applies component-check fixes that have one safe answer, sets `version` in `docs.json`, removes deprecated `themeVersion`, then prints a manual-fix report including custom CSS/JS selectors the latest theme no longer renders. Does not change `theme`. Requires being in the folder with `docs.json`, inside a Git repo with no uncommitted changes; on an already-latest site it only prints the report. `--agent` starts a coding agent afterwards to fix the remainder.

### 6.6 `mint export` (offline static export; Enterprise in Mintlify)

| Flag | Type | Default | Behaviour |
| - | - | - | - |
| `--output` | path | `export.zip` | Zip path |
| `--groups` | space-separated | none | Include restricted pages for these groups; not enforced after export |
| `--disable-openapi` | boolean | off | Skip OpenAPI processing |
| `--base-path` | path | root | Serve under a subpath; letters, digits, hyphen, underscore, segments joined by `/` (`/docs`, `/product/docs`); fails if any page path starts with the base path |
| `--client-version` | version | latest compatible | Download that client from `releases.mintlify.com`; uses cached client if download fails |
| `--classic` | boolean | off | Classic client; archive layout and hosting rules differ |

Archive contents and limits: see deploy.md section "Static export". Only navigation pages are exported (hidden pages excluded). Bundling failures print `could not bundle <url>`.

### 6.7 `mint update`, `mint version`, `mint feedback`

| Command | Behaviour |
| - | - |
| `mint update` | Update CLI and preview client |
| `mint version` | Print CLI and client versions |
| `mint feedback <message> --category <bug\|docs\|idea> --client-id <id>` | Send feedback; both flags required; no sign-in; never include secrets (hosted) |

Placeholder commands that run but are non-functional (record telemetry interest only): `mint ai`, `mint mcp`.

## 7. Account and hosted commands (optional for a self-hosted build)

| Command | Arguments / flags | Behaviour |
| - | - | - |
| `mint login` | - | Browser auth; if browser fails prints a URL and prompts for the authorization code; stores credentials in OS credential store; prompts to choose a default project when more than one (change with `mint config set subdomain`) |
| `mint logout` | - | Remove stored credentials |
| `mint status` | - | Shows CLI version, account email, organization, configured subdomain |
| `mint signup` | - | Interactive browser account creation, then behaves like login. When run by an AI agent or non-interactive, prints the agent signup guide instead of creating an account |
| `mint deploy` | `--subdomain` (required first time, with `--new`, and in GitHub Actions), `--org-name`, `--directory` (default cwd), `--new`, `--email` (print claim link; not with `--github`/`--push`), `--github`, `--force` (with `--github`, overwrite workflow), `--knowledge-base` (replaces deprecated `--base`; not with `--github`), `--push <dir>` (with `--knowledge-base`, rebase clone onto `main` and push) | Account-less site creation. Provisions `https://<subdomain>.mintlify.site`, prints hosted Git URL plus short-lived write token; uploads nothing. Agent clones with the token as `Authorization: Bearer` header, copies docs into repo root, pushes to `main` (push starts a build). Rerun for a fresh token. Unclaimed sites are deleted 24 hours after creation. Rerun after claim prints `This site has been claimed. Manage it in the Mintlify dashboard.` and issues no token. `--github` needs a GitHub `origin` and signed-in `gh`; trusts repo + default branch via GitHub OIDC (workflow needs `id-token: write`), writes `.github/workflows/mintlify.yml`, only works for unclaimed sites; with `--directory` the workflow triggers only on changes in that directory or the workflow file |
| `mint claim` | `--email`, `--code` (old claim links; cannot combine with `--email`), `--directory` | Prints a claim link; owner signs in and clicks Confirm; site moves into a new organization. Does not wait; rerun prints a new link and not status |
| `mint add-domain <domain>` | `--basePath <path>` (starts with `/`), `--setupMethod dns\|reverse-proxy` (default `dns`) | Registers a custom domain; `domain` must be a bare hostname; uses configured subdomain else the first on the account. DNS method waits up to 10 s for records then prints them (see deploy.md for record values). Base path takes effect on next deploy. Cannot change setup method of an existing domain. Errors: `Domain is already in use by another deployment in your organization`, `Domain is already claimed by another organization` |
| `mint analytics <sub>` | shared: `--subdomain`, `--from` (YYYY-MM-DD, default 7 days ago or `dateFrom`), `--to` (default today or `dateTo`), `--format table\|plain\|json\|graph` (default `plain`; `json` when AI/CI detected) | Requires login. Subcommands: `stats` (`--page`; human vs agent traffic reported separately), `search` (`--query`, `--page`), `feedback` (`--type code\|page`, `--page`), `conversation list` (`--page`), `conversation view <id>`, `conversation buckets list`, `conversation buckets view <id>` (`--limit` 1-100, `--cursor`) |
| `mint agent setup` | `--agent`/`-a` list of `claude-code`, `codex`, `cursor` (default: prompt, preselect detected; non-interactive uses detected), `--global`/`-g` (default false) | Installs Mintlify skills and writes MCP server `mintlify` with URL `https://mcp.mintlify.com` (EU: `https://mcp.eu.mintlify.com`) into the agent config files listed in section 3. Requires npm. Skips agents with matching entry; stops on conflicting entry or unparsable file; rerun refreshes skills and overwrites local edits; does not sign in to the MCP. Errors for Codex inline-table `mcp_servers` and for `CLAUDE_CONFIG_DIR` with `--global` |
| `mint instructions [topic] [subtopic]` | - | Fetches agent-oriented guidance from the live docs (needs internet). Topics: `overview`; `new-site`; `write` (`components`); `configure` (`navigation`, `settings`, `customization`); `api-docs` (`sdk`); `publish` (`domain`, `repo`, `analytics`, `assistant`); `access` (`team`); `automate`; `migrate`; `upgrade`; `troubleshoot`. Unknown topic exits with an error |

## 8. Telemetry

Collected: command name, CLI version, OS, arch, Node version, CI flag, interactive flag, first-run flag, signed-in flag, detected agent name, session id, account email when signed in. Not collected: project content or paths. Opt out with `mint --telemetry false`, `MINTLIFY_TELEMETRY_DISABLED=1`, or `DO_NOT_TRACK=1`; preference persists in `config.json`. An open-source build should default to off or ask.

## 9. MDX editor extension (VS Code API, brief)

Extension id `mintlify.mintlify-snippets` (VS Code Marketplace and Open VSX). Needs VS Code 1.85.0+, a `docs.json`, and the CLI for preview. Activates on `.mdx` files or a workspace containing `docs.json`. Docs root = nearest ancestor `docs.json`.

| Feature | Behaviour |
| - | - |
| Autocomplete | `<` lists built-in and imported snippet components; props, enum values, closing tags; `className`, `id`, `style` on all; Tailwind classes inside `className` |
| Diagnostics | Unknown component/prop, duplicate prop, invalid enum value, missing required prop, unclosed/mismatched tags, unresolved snippet imports |
| Hover / go to definition | Docs link per component or prop; snippet preview; Cmd/Ctrl-click on snippet components, import paths, local `href`/`src` |
| Folding | Component/HTML regions, headings, frontmatter, code blocks, JSX comments |
| `docs.json` validation | Against `https://mintlify.com/docs.json` schema |
| Visual mode | Rich editor for `.mdx`; toggle Cmd/Ctrl+Shift+V; writes back via the same converter as `mint format`; unfamiliar components preserved verbatim |
| Snippet forms | Imported snippet components appear as prop forms; fields inferred from the function signature/defaults, or from a JSDoc `@param` comment before the export (`/** */` in jsx/tsx, `{/* */}` in mdx). Types: `string`, `text`/`markdown` (multiline), `boolean`, `number`, `'a' \| 'b'` (dropdown), `image`, `url`, `color`, other = raw expression. `[name]` optional, `[name=value]` default; first comment line is the description; `children` is never a field |
| Docs sidebar | Tree of `docs.json` navigation; add groups/tabs/dropdowns/anchors/languages/products/versions; drag to reorder; saves to `docs.json` |
| In-editor preview | Runs `mint dev --no-open` on port `3939`; toolbar with back/forward/reload/address/Follow editor; find bar; open in browser |
| Surround-with snippets | `AccordionGroup`, `CardGroup`, `CodeGroup`, `Expandable`, `Frame`, `RequestExample`, `ResponseExample`, fenced code |

Settings: `mintlify.diagnostics.enabled` (true), `mintlify.warnAboutConflictingExtensions` (true), `mintlify.preview.command` (`mint dev --no-open`; user-level only so a cloned repo cannot run commands), `mintlify.preview.followEditor` (true), `mintlify.preview.port` (3939; appended as `--port` unless the command already sets one).

Commands: Mintlify: Preview Mintlify; Stop preview server; Open preview in browser; Show detected docs root; Open component docs; Restart language server. Disable other MDX extensions to avoid conflicts. JetBrains alternative: generic MDX plugin plus Prettier.

## 10. Gaps (source silent)

- Exit codes for `broken-links`, `a11y`, `score`, `dev`, `export` on failure.
- Output text format for `broken-links` and `a11y` findings.
- Weights/thresholds for `score` and the exact `llms.txt` size limit.
- Whether `mint dev` reload is HMR or full reload; the hot-reload mechanism is not described.
- `mint config get` output format and validation of values.
- Hosted-only behaviours (login handshake, deploy tokens) are described only at the CLI level, not at the HTTP level (the HTTP flow is in an external `auth.md`).
