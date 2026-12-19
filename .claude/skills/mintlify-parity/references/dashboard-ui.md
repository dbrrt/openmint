# Dashboard UI and self-hosted design

Scope: what the dashboard looks like and how to rebuild it as a self-hosted application. `dashboard.md` is the feature specification taken from the public docs (entities, roles, editor, analytics, settings, REST API). This file adds the screen layout and a design for running it yourself.

Evidence levels used below, because they differ in reliability:

- **Observed**: read off a screenshot of the Publishes overview of a brand-new trial project, supplied by the project owner on 2026-12-19 (dark mode, 1854 x 1045).
- **Documented**: stated in the public docs; details are in `dashboard.md`.
- **Design**: OpenMint's own answer where the hosted product has nothing to copy (it is not self-hosted). These are recommendations, and a spec may choose differently.

The dashboard behind the login was not walked screen by screen. Section 8 lists what to check when someone can sign in.

## Contents

1. Application shell
2. Publishes overview screen
3. Screen inventory and routes
4. Hosted concept to self-hosted equivalent
5. Architecture (design)
6. Data model (design)
7. Deployment lifecycle (design, with the documented labels)
8. To verify against the live product
9. Build order

---

## 1. Application shell

Observed. Three vertical zones plus an optional top banner.

| Zone | Size | Contents |
| - | - | - |
| Top banner | full width, about 48px | system notice with one action button and a dismiss control. In the hosted product it carries the trial notice; a self-hosted build has no billing, so keep the slot for instance notices (update available, storage nearly full) or leave it out |
| Icon rail | about 56px wide, full height, darkest surface | top: project/organization switcher (square avatar). Then one icon per area, 32px hit targets, the current one on a lighter rounded square. A thin divider splits the group in two. Bottom group: search, inbox, help (a dot marks unread items), user avatar |
| Section sidebar | about 280px, second-darkest surface | the current area's title ("Publishes") and its sub-pages as rows with a leading icon ("Overview"); the current row has a lighter fill and rounded corners. Collapsible through the toggle in the main header |
| Main | remainder | header row, then a centred content column about 1024px wide |

Main header row (observed, left to right): sidebar collapse toggle, an "Ask agent" button showing its shortcut (`Ctrl + J`), then a breadcrumb (`Publishes > Overview`).

Rail order (documented names, matching the observed icon count): Home (opens Publishes), Editor, Autopilot, Assistant, Analytics, then after the divider MCP and Settings. Bottom: Search (command palette), Inbox, Get help, profile menu.

Visual language (observed): near-black surfaces in three steps (rail, sidebar, main), 1px low-contrast borders, 8px card radius, 13-14px UI text, white primary buttons on dark, muted gray secondary text, and one warm accent (orange) reserved for in-progress status. No brand colour in the chrome.

For an open-source build: Autopilot, Assistant and the "Ask agent" button are AI layers (see `dashboard.md` section 8). Hide their rail entries unless a model provider is configured, so the default install shows Home, Editor, Analytics, Settings.

## 2. Publishes overview screen

Observed, top to bottom inside the content column.

**Project card** (full width, about 255px high, two halves):

- Left half: a preview thumbnail of the site. While the first build runs it is a skeleton wireframe (navbar line, sidebar lines, content blocks) with a centred pill reading "Updating" and a spinner.
- Right half: project name as the title with a status badge beside it (spinner icon and "Updating" in the accent colour); a "Visit site" button with an external-link arrow at the top right, disabled until a build is live; one muted line with the last event and relative time ("Creating just now"); then two rows pinned to the bottom of the card: a globe icon with the site address followed by an "Add custom domain" link, and a Git icon with a "Set up Git repository" link (shown when no repository is connected).

**Invite card** (dismissible, shown while the organization has one member): heading "Bring your team into <organization>", one line of explanation, a text input with the placeholder "Add emails, separated by commas" and an "Invite" button; decorative artwork on the right; a close control in the corner.

**Publishes table**:

- Section title "Publishes" at the left, one action button at the right (the manual update trigger; it shows a spinner while a build runs).
- Columns: `Update`, `Changes`, `Status`, `Time`, and a chevron at the end of each row that opens the detail.
- First row of a new project: "Creating your site", an em dash under Changes, an "Updating" badge, "just now".
- Footer: "Showing 1 out of 1 items" at the left, pagination at the right (previous, "1 / 1", next).

Documented behaviour of this screen (details in `dashboard.md` section 3): rows expand to the commit message, author, a Details tab with up to 10 failed pages and up to 10 pages skipped from search, and the build log; a search-indexing badge sits next to the status; successful rows offer Roll back, Undo rollback and Promote; a Previews sub-page sits beside Overview.

## 3. Screen inventory and routes

Documented routes, relative to `/{organization}/{project}` in the hosted app. Keep the same paths so links in docs and muscle memory carry over.

| Area | Route | Sub-pages |
| - | - | - |
| Publishes | `/publishes` | Overview; Previews at `/publishes/previews` |
| Editor | `/editor` | file tree, page editor, navigation editor, site settings, review, comments |
| Analytics | `/analytics` | traffic, search, feedback, assistant (when enabled) |
| Settings, personal | `/settings/account`, `/settings/personal/notifications` | profile, notifications |
| Settings, organization | `/settings/organization/general`, `/members`, `/access`, `/audit-logs`, `/api-keys`, `/skills`, `/streaming`, `/usage` | usage is credits/billing: omit |
| Settings, project | `/settings/project/details`, `/publishing`, `/editor`, `/git-settings`, `/automations`, `/export-docs` | publishing holds visibility, status, preview auth and the danger zone |
| Optional AI | `/products/autopilot`, assistant, MCP | only when a model provider is configured |

Screens a self-hosted build needs that the hosted product does not have (design): first-run setup (create the owner account, set the base URL), instance settings (base domain, storage path, SMTP, model provider), and a system status page (queue depth, disk use, version).

## 4. Hosted concept to self-hosted equivalent

Design. The left column is what the docs describe; the right column is how OpenMint provides the same capability without a vendor.

| Hosted concept | Self-hosted equivalent |
| - | - |
| `<name>.mintlify.site` site address | `<project>.<base-domain>` when a wildcard DNS record exists, otherwise `<base-url>/sites/<project>/`; the address shown on the project card comes from instance settings |
| GitHub App install | per-repository deploy key or access token plus a webhook URL and secret shown in Git settings; also plain `git` URLs, a local path, and a built-in bare repository for projects with no external Git host |
| Mintlify-hosted repository | the built-in bare repository in the data directory, cloneable over HTTP with an API key |
| Preview URL `<subdomain>-<branch>.mintlify.site` | `<project>-<branch-slug>.<base-domain>` or `<base-url>/previews/<project>/<branch-slug>/` |
| Custom domain with managed TLS | domain record with a verification state; TLS from the fronting proxy (document a Caddy and an nginx example) or a built-in ACME client later |
| Plans, trial banner, credits, usage, member caps | none; do not build |
| SSO, SCIM, audit log, IP allowlist, session policies | start with local accounts and generic OIDC; the rest are later optional specs |
| Assistant, agent, Autopilot, automations | optional; bring your own model key; off by default |
| Analytics pipeline and streaming | first-party page-view, search and feedback events stored locally; CSV export; no third-party calls unless `integrations` in `docs.json` asks for them |
| Email (invites, sign-in codes, notifications) | SMTP settings; when unset, show copyable invite links instead of sending |
| REST API on the vendor's API host | the same paths under the instance's own origin, so an existing CI script works after swapping the base URL and key |
| Static IP for allowlists, EU hosting, SOC reports | not applicable |

## 5. Architecture (design)

One process, started as `openmint serve --data <dir>`, in line with the repository being a single Zig binary:

| Part | Responsibility |
| - | - |
| Router | by host and path: dashboard UI, published sites, previews, REST API (`/v1`, `/v2`), Git webhooks, per-site dynamic endpoints (search, feedback, MCP, auth) |
| Store | SQLite file in the data directory for all state in section 6 |
| Artifact store | `<data>/builds/<project>/<deployment-id>/` holding the exact output of `openmint build`; a per-project pointer names the live build, so publish, rollback and promote are a pointer swap |
| Build queue | rows in the store; one worker loop; at most one running build per project and branch, later ones wait (this is the documented queueing rule) |
| Build worker | fetch the commit, run the existing build pipeline in-process, write the artifact, index search, flip the pointer, record logs and per-page failures |
| Site server | serves the live artifact as static files; applies redirects, the custom 404, `.md` variants, `llms.txt`, and access rules for private sites |
| Dashboard UI | server-rendered pages with small scripts; the editor is the only screen that needs a substantial client-side component |

Rules that keep it honest with the constitution: the static site produced by `openmint build` must stay complete without the server; the server only adds what static files cannot do.

## 6. Data model (design)

Derived from the entity list in `dashboard.md` section 1.1, cut down to what a first self-hosted release needs. Names are suggestions.

| Table | Key columns |
| - | - |
| `users` | id, email, name, password_hash, avatar, created_at |
| `sessions` | id, user_id, created_at, last_seen_at, expires_at |
| `organizations` | id, slug, name, owner_user_id |
| `memberships` | organization_id, user_id, role, joined_at |
| `invites` | id, organization_id, email, role, token_hash, state, created_at |
| `projects` | id, organization_id, slug, name, type (`site` or `knowledge_base`), visibility (`public` or `private`), auth_method, status (`published` or `not_published`), live_deployment_id |
| `repositories` | id, project_id, provider, url, branch, content_dir, credential_ref, webhook_secret_hash |
| `deployments` | id, project_id, kind (`production` or `preview`), branch, commit_sha, commit_message, author, trigger (`push`, `manual`, `api`, `editor`, `rollback`), status, search_status, created_at, started_at, finished_at, artifact_path |
| `deployment_issues` | deployment_id, kind (`failed_page` or `skipped_from_search`), page_path, message |
| `deployment_logs` | deployment_id, seq, ts, line |
| `previews` | id, project_id, branch, url_slug, source (`pr`, `manual`, `api`), auth_mode, password_hash, last_built_at, deleted_at |
| `domains` | id, project_id, hostname, kind (`subdomain`, `custom`), verification_state, verified_at |
| `api_keys` | id, organization_id, type (`admin` or `assistant`), label, prefix, key_hash, scope, expires_at, created_by |
| `events` | id, project_id, ts, kind (`view`, `search`, `feedback`, `assistant`), path, visitor_hash, traffic_class, payload |

Later tables, each with its own spec: editor drafts and branches, comments and suggestions, review requests, inbox items, notification preferences, audit log, custom roles.

## 7. Deployment lifecycle (design, with the documented labels)

The docs name only some status labels, so the state machine is OpenMint's, and the labels follow the product where one is known.

| State | Label shown | Source of the label | Enters when |
| - | - | - | - |
| `queued` | Queued | design | a trigger arrives while another build for the same project and branch runs |
| `building` | Updating | observed on the overview badge and table row | the worker starts fetching and building |
| `deploying` | Updating | observed (no separate label seen) | the artifact is written and search indexing starts |
| `succeeded` | Successful | to verify | the pointer now names this build |
| `partially_failed` | Partially failed | documented | some pages failed to compile; the rest went live |
| `failed` | Failed | to verify | nothing went live; the previous build keeps serving |
| `canceled` | Canceled | design | superseded or stopped by a user |

Search badge beside the status (documented): gray with a spinner while indexing, orange when some pages were skipped, red when indexing failed and the old index is still served.

Triggers (documented): push or merge to the deployment branch, editor publish, the manual update button, the update API call, rollback and promote (which serve an existing artifact without building).

## 8. To verify against the live product

None of these block a first implementation; record the answers here when someone checks.

- Exact status labels for finished and failed publishes, and their badge colours.
- The expanded publish row: tab names, log viewer layout, where Roll back and Promote sit.
- What the Changes column shows for a normal push (file count, commit title, or both) and what the Update column shows (commit message or trigger description).
- Previews sub-page: table columns and the create-preview dialog.
- Section sidebar entries for Editor, Analytics and Settings, and whether Settings is grouped as personal, organization, project.
- The project switcher menu, command palette contents, inbox layout and help menu items.
- Light mode: whether the dashboard has one, and its surface colours.
- Editor chrome: toolbar order, publish menu states, branch switcher.

## 9. Build order

Each line is one spec in `spec-roadmap.md` (the D-series), and each is usable on its own.

1. Instance bootstrap: `openmint serve`, data directory, first-run owner account, sign-in.
2. Projects and site serving: create a project from a local path or Git URL, build it, serve it at its address.
3. Publishes overview: project card, publishes table, manual update, deployment detail with logs.
4. Git push to deploy: webhook endpoint, deployment branch, queueing rule.
5. Members and roles: invites, the built-in roles, permission checks.
6. Previews: per-branch builds, URLs, visibility modes.
7. Domains: custom hostname records, verification, proxy guidance.
8. REST API and API keys: update trigger and status, preview trigger.
9. Rollback and promote.
10. Analytics: event capture, traffic, search and feedback reports, export.
11. Private sites: password and OIDC, group-based page visibility.
12. Web editor, in several specs: file tree and Markdown mode first, then visual mode, branches and pull requests, comments and review.
