# Dashboard Specification (self-hosted equivalent)

Scope: the authenticated web application around a docs site: organizations, projects, members and roles, onboarding, publishes/deployments, previews, rollbacks, the web editor, analytics, settings, the platform REST API, and optional AI layers. The authoring format (docs.json + MDX) is covered elsewhere; deployment pipeline mechanics are covered elsewhere.
Conventions: identifiers in `code` or **bold UI labels** are copied from Mintlify's public docs and are the compatibility surface. "not stated" means the docs are silent. "(paid/enterprise in Mintlify)" marks features an open-source build may treat as optional.

Sources: /quickstart, /dashboard/{audit-logs,inbox,members,network-access,notifications,profile,roles,scim,security-contact,session-security,sso}, /editor/{agent,collaborate,index,keyboard-shortcuts,pages,publish,review,settings,tutorial}, /analytics/{assistant,index,search,traffic,dashboard,export,savings,streaming,user-engagements}, /deploy/{deployments,preview-deployments,rollbacks}, /organize/projects, /api/* (introduction, update, preview, automations, autopilot, agent/v2, analytics/*, assistant/*, readers/*, static-export/*), /reference/{concepts,glossary}, /agent/*, /automations/*, /autopilot (skimmed).

## Table of contents

1. [Concepts and data model](#1-concepts-and-data-model)
2. [Onboarding flow](#2-onboarding-flow)
3. [Publishes and deployments](#3-publishes-and-deployments)
4. [Web editor](#4-web-editor)
5. [Analytics](#5-analytics)
6. [Settings](#6-settings)
7. [REST API](#7-rest-api)
8. [Optional AI layers](#8-optional-ai-layers)
9. [Glossary](#9-glossary)
10. [Gaps in the source](#10-gaps-in-the-source)

---

## 1. Concepts and data model

The repository is the source of truth. Pages are `.mdx` files, `docs.json` is the required config, assets/specs/snippets live beside them. The dashboard never owns content except private pages, comments and review state, which are not committed to Git. Editing (saved automatically, not in Git) and publishing (writes to Git) are separate stages.

Historical naming: a **project** was formerly called a "deployment"; some APIs still say deployment for project (for example the `list_deployments` MCP tool).

### 1.1 Entities

| Entity | Attributes mentioned in the docs | Notes |
| - | - | - |
| Organization | name; members; owner (exactly one); admin contact emails (one or more, receive billing alerts, deployment notifications); security contact email (enterprise); audit-log stream config; analytics stream config; shared credits (AI usage pool); one or more projects; verified email domains (SSO); IP allowlist; idle session timeout; max session lifetime; API keys; custom roles; org-level skills | Created at sign-up; creator is owner. Free plan caps members at 5 (paid/enterprise in Mintlify). |
| Project | type (`Site` or `Knowledge base`); subdomain / **Site address**; repository connection; content directory (repo root or subdirectory such as `docs/`); deployment branch (typically `main`); site status (Published / **Not published**); visibility (**Public** / **Private**) with auth **Method**; custom domains; preview authentication settings; editor settings; Git settings; assistant settings | One org has many projects. Deleting reserves the subdomain for the org. Encrypted content key destroyed 7 days after deletion. |
| Site vs knowledge base | Site: public or authenticated URL for readers, edit on branch then publish. Knowledge base: readable only in dashboard and AI tools by org members, edits to shared pages auto-commit | Convert via **Set up site** / **Turn off site**. |
| Repository connection | provider (GitHub, GitHub Enterprise Server, GitLab incl. self-hosted, Bitbucket, Azure Repos, or Mintlify-hosted); repository; deployment branch; content-directory path (`docs.json is in a subdirectory` setting); connected Git App/token; multiple repositories per project ("multi-repo", each with its own URL path and review rules); context/source repositories (read-only, for agent) | Mintlify-hosted repos commit straight to deployment branch when no approvals are required. |
| Member | email; name; profile picture; role (built-in or custom); per-project role override (incl. `No access`); custom access (repo subset); joined date; invite state (pending/active); "Managed by SSO" flag when role comes from IdP | Cannot change own role; owner cannot be removed. |
| Invite | email; role; state pending; actions Resend invite / Cancel invite | Up to 250 addresses per submit; bulk CSV (paid/enterprise in Mintlify). |
| Guest | a member with role **Guest**; sees only pages/folders shared to them; per-page role Viewer/Commenter/Editor | Enterprise in Mintlify. |
| Custom role | label; description; permission set (Content, Project, Organization groups); assignable to members | One per member per scope. |
| Custom access | project; label (unique per project); description; at least one repository | At most one per member per project. |
| Publish / deployment | commit message; author; status; search-indexing badge; details (up to 10 failed pages, up to 10 skipped-from-search paths); build log; branch; timestamp | Production deployment built from deployment branch. |
| Preview deployment | branch; URL; source (PR-triggered, manual, API); auth mode (public / **Dashboard login** / **Password** / **Emails**); password (min 8 chars); readers list (Emails mode); status (includes **Deleted**); last build time | URL is system-generated; custom domains do not apply. |
| Domain | custom domain/subdomain/subpath for the production site; managed by owners/admins | Detail not in these pages. |
| API key | type (admin `mint_` / assistant `mint_dsc_`); label (<=256 chars); expiration (7/30/60/90 days or none; default 90); scope (Read and write / Read only, admin only); IP allowlist; created-by member; key start (prefix shown in UI) | Immutable after creation. Shown once. |
| Review request | requester; reviewers (people, group or custom role expanded to members); per-page items plus one **Site changes** item plus one item per uploaded file; per-reviewer decision (Approved / Changes requested / Awaiting review / Removed); comment (<=4,000 chars); approval counts | Closed as published / discarded / withdrawn. |
| Comment thread | anchor (text range, block, or page); author; replies; reactions (emoji); resolved flag; branch | Never committed to Git. Summary appended to PR description. |
| Suggestion | anchor; proposed change (text, formatting, or structure); thread; accepted/rejected | Visual mode only. |
| Private page / folder | owner; sharing list with role per person (Full Access / Editor / Commenter / Viewer); general access (**Only people invited** / **Everyone at** org) | Not in Git; no publish step; moving to site is one-way. |
| Inbox item | one per thread; read/unread; kind (comment, suggestion, request, invite, verification); status label | Per user per project. |
| Notification preference | per user, per event: Email on/off, Slack on/off; delivery per section (Immediately / Daily digest) | |
| Audit log entry | timestamp; actor email; action; event ID; category; outcome; resource name+ID; error; metadata | Enterprise in Mintlify. |
| Agent chat session | first message (title); branch; model; effort; changed files; read/unread | Per user. |
| Skill | name (lowercase letters, numbers, single hyphens, <=64 chars); description; instructions; scope (Organization/Personal); enabled flag | `SKILL.md` format. |
| Automation / run | trigger; update mode; target repo; context repos; integrations; instructions; target languages; run status | See section 8. |

### 1.2 Dashboard navigation (left sidebar)

Project switcher (top; includes **New project**, **Invite members**), **Home** (opens Publishes), **Editor**, **Autopilot**, **Assistant**, **Analytics**, **MCP**, **Settings**. Bottom: **Search** (command palette), **Inbox** (dot = unread), **Get help** (docs, support, product updates, **Keyboard shortcuts**), avatar profile menu. Project URL shape: `https://app.mintlify.com/{organization}/{project}`.

Settings page routes (path under app origin), useful for route design:

| Route | Page |
| - | - |
| `/publishes` | Publishes (deployments) |
| `/publishes/previews` | Previews |
| `/editor` | Editor |
| `/analytics` | Analytics |
| `/settings/account` | Profile |
| `/settings/personal/notifications` | Notifications |
| `/settings/organization/general` | Organization general (admin/security contacts) |
| `/settings/organization/members` | Members |
| `/settings/organization/access` | Security (SSO, SCIM, Policies) |
| `/settings/organization/audit-logs` | Audit log |
| `/settings/organization/api-keys` | API keys |
| `/settings/organization/skills` | Skills |
| `/settings/organization/streaming` | Analytics streaming |
| `/settings/organization/usage` | Usage (credits) |
| `/settings/project/details` | Project General (Danger zone: delete) |
| `/settings/project/publishing` | Site > Publishing (visibility, status, Previews, Danger zone) |
| `/settings/project/editor` | Editor settings |
| `/settings/project/git-settings` | Git settings |
| `/settings/project/automations` (`?tab=runs`) | Automations and Runs |
| `/settings/project/export-docs` | Exports |
| `/products/autopilot` | Autopilot |

---

## 2. Onboarding flow

Two paths exist: web onboarding (start page) and CLI onboarding. A self-hosted build needs at least the web path; CLI parity is optional.

### 2.1 Web path

| Step | What happens |
| - | - |
| 1. Sign up / sign in | Account created; organization created; creator becomes owner. |
| 2. Create first project | Project switcher > **New project** > choose **Site** or **Knowledge base** > for a site enter **Site address** (subdomain) > **Continue**. |
| 3. Choose update method | **Web editor**, **Local development**, or **MCP**. Only affects initial setup; all methods remain available. Then **Create project**. |
| 4. Connect repository | Connect a Git provider (GitHub App install, GitLab, Bitbucket) or use a Mintlify-hosted repo. If org exists but no subdomain, user must finish selecting/connecting a repo. Without GitHub App installed, pushes do not deploy. |
| 5. First deploy | Starter content (an `index.mdx` titled "Introduction", `docs.json`) is deployed to `https://<project-name>.mintlify.site`. Exact URL is listed on Publishes. |
| 6. First change | Either web editor (open **Introduction**, edit description, **Publish** in top-right, watch Publishes) or Git (edit `index.mdx` frontmatter, run local preview on `http://localhost:3000`, commit and push; push to deployment branch deploys). |
| 7. Next steps surfaced | Use the editor; invite teammates; connect docs MCP; explore CLI; add custom domain before sharing publicly. |

### 2.2 CLI path (optional parity)

Commands named in the quickstart: `mint --version`, `mint update`, `mint login`, `mint status` (shows email, organization, subdomain), `mint new <directory> --name <name> --theme <theme>` or `--template <template-name>`, `mint migrate --from <platform>`, `mint dev` (`--no-open`), `mint validate`, `mint broken-links`, `mint deploy --subdomain <name>`, `mint claim`, `mint agent setup --agent <claude-code|codex|cursor>`, `mint instructions`. Requirement: Node.js v22.20.0 or newer, not Node 25.

Anonymous deploy: `mint deploy --subdomain <name>` publishes without an account to `https://<subdomain>.mintlify.site`; it returns a hosted-repo URL and a write token (sent as an `Authorization: Bearer` header for Git only); the site expires unless claimed via `mint claim` (sign in with any account, click Confirm).

Completion criterion: onboarding is done only when the deployed site URL loads.

---

## 3. Publishes and deployments

### 3.1 Publishes page (`/publishes`)

- Header section titled **Publishes** with a **Manual update** button (forces a deployment from the configured deployment branch; used when a connected repo does not auto-deploy).
- List of publishes (deployment history). Clicking a row expands it: commit message, author, **Details** tab, build log access.
- Sub-navigation to **Previews** (`/publishes/previews`).
- Dashboard shows the live URL (`<name>.mintlify.site`), **Visit site** after publishing.
- Roll back / Undo rollback / Promote actions on rows (section 3.5).

Triggers for a production deployment: push to deployment branch; merge of a PR into it; editor **Publish** on deployment branch; **Manual update**; `POST /project/update/{projectId}`; rollback/promote (serves existing build, no build).

### 3.2 Statuses and badges

The docs do not enumerate the full set of publish status values. Values and labels stated:

| Value / label | Where | Meaning |
| - | - | - |
| **Partially failed** | publish status | Some pages failed to build (invalid MDX or frontmatter) but the rest of the site published. **Details** tab lists up to 10 errors, each with its page. On GitHub the **Mintlify Deployment** check completes with a neutral result listing failed pages. |
| Search badge, grey with spinner | next to status | Search indexing in progress. |
| Search badge, orange | next to status | Search updated but some pages could not be parsed and are absent from search. **Details** lists up to 10 paths. Skipped page stays out until changed and republished. |
| Search badge, red | next to status | Indexing failed; search still serves the previous index. |
| Editor publish menu progress | editor | Phases shown: commit, build, deploy, then link to live page. On failure: **View build log**. |
| `statusId` (API) | `POST /project/update/{projectId}` response | Handle to poll `GET /project/update-status/{statusId}`; response field list not stated. |
| Agent job `status` | deprecated agent API | `active` then `completed` or `failed`. |
| Preview **Deleted** | previews page | Preview deleted (auth change, branch/PR closed, 30 days idle, manual delete); cannot visit or redeploy. |
| Export statuses | exports page | **Queued**, **Exporting**, **Ready**, **Failed**, **Canceled** (from another page; included for the exports table). |
| Static export job `status` | static export API | `queued`, `running`, `completed`, `failed`. |
| **Deployment** check on GitHub | PR checks | Skipped (for non-default-target PRs, with **Build preview** action), neutral (partial failure). |
| **Mintlify Preview (fork)** check | fork PRs | **Action required** until a repo-write user approves via link in PR comment. |

Build the full lifecycle yourself (suggested): queued, building, deploying, succeeded, partially failed, failed. This is not stated in the docs.

Transitions that are stated: build runs, then publish is live within ~30 seconds to a few minutes; one publish per branch at a time, others queue and start automatically; failed individual changes stay pending while others publish; media upload failure or no publishable change fails the publish and names files.

### 3.3 Site publish / unpublish

| Action | Who | Steps / effects |
| - | - | - |
| Publish a site | Owner, admin | **Site > Publishing** > **Set up site** > **Visibility** > **Access** `Public` or `Private` (Private needs auth **Method**, see authentication setup) > **Publish site** (confirm again for Public). **Status** section then shows the address with **Visit site**. |
| Turn off site | Owner, admin | **Danger zone** > **Turn off site** > confirm. Takes pages offline, project becomes knowledge base; removes sign-in settings and custom domains; turns on auto publish; turns off Require review before publishing and Auto-create branches. Can republish later. |
| Delete project | Owner only under RBAC | Project **General** > **Danger zone** > **Delete project** row > **Delete...** > enter reason > **Delete project**. Irreversible; removes preview deployments; subdomain reserved for org; org admin emailed; redirected to another project (or homepage if none). |
| Terminated deployment | Operator | Offline plus email to members listing subdomains. Self-hosted build can ignore. |

### 3.4 Previews (`/publishes/previews`)

Creation:

| Method | Detail |
| - | - |
| Automatic (PR) | For PRs targeting the deployment branch, GitHub stacked PRs whose bottom PR targets it, and PRs opened by the Mintlify bot. Bot comments on the PR with a link to the preview. Rebuilds on each push. |
| On-demand for other PRs (GitHub) | A skipped **Mintlify Deployment** check; user with write/admin on repo opens **Checks** > the check > **Build preview**. Built from latest commit; check marked successful with requester's GitHub username. |
| Fork PRs | Not built automatically (preview executes contributor code). **Mintlify Preview (fork)** check with **Action required** and PR comment containing an approve link. |
| Manual | Previews page > **Create custom preview** > branch name (and **Repository** menu in multi-repo; defaults to base source) > optional **Make private** toggle + password (>=8 chars) > **Create preview**. |
| API | `POST /project/preview/{projectId}` (section 7). |

URL shape: `<subdomain>-<branch-name>.mintlify.site` (exact URL is system-generated, shown in the PR comment; not configurable; custom domains do not apply; a recreated preview for the same branch may get a new URL).

Redeploy: Previews page > click preview > **Redeploy** (refresh content or retry failure; manual previews rebuild from latest commit of the branch).

Detail view: logs of the deployment (build errors), **Auth override** selector, **Readers** tab (Emails mode: **Invite**, **Import CSV**), **Delete**.

Visibility and auth:

| Mode | Behaviour |
| - | - |
| Public (default) | Anyone with the URL, even if content is unpublished. |
| **Dashboard login** | Only signed-in members of the org. Default for new previews when preview authentication is on. |
| **Password** | Anyone with the password (min 8 chars). Settable at creation, in the detail view, or via API `auth`. |
| **Emails** | Readers by invite or allowed email domain; each preview has its own reader list (starts empty). Sign-in via **Email and password**, **Sign-in code**, or both; optional **Domain rules** (assign groups by domain) and **Allowed domains** (sign in without invite). Applies only to previews created after saving the setting. |

Site settings (Site > Publishing > **Previews** section): **Preview authentication** toggle; **Sign-in for new previews** (`Dashboard login` or `Emails`) plus the Emails options. If the site itself requires authentication, preview authentication is forced on and cannot be disabled. Changing a preview's auth (**Auth override** > **Save**) redeploys it; replacing a password or leaving Emails asks for confirmation (readers lose access). Restricting previews is enterprise in Mintlify; previews themselves are paid.

Setting **Existing preview deployments** (appears only when turning authentication on): `Delete public` (default; deletes previews not using Dashboard login/Password/Emails), `Keep existing`, `Delete all` (confirmation required).

Lifetime: auto-deleted after 30 days without a build. PR previews live while the PR is open; deleted on merge, close, or branch deletion. Manual previews live until deleted or 30 idle days. After changing the repository in Git settings, previews from the old repo stop updating and are deleted after 7 days (kept if you switch back before then).

Preview widget (bottom-right of preview only): page count and list of changed pages with **New** and **Removed** badges, search by title/path, **Changes** switch (theme v2; unavailable on restricted-access previews). Theme v1 widget lists changed files with an **Open in editor** icon. Share a preview with changes on via `?diff=1`. Diff marks: margin bar orange (edited), green (added), red (removed); added words green highlight, removed words red strikethrough; images/Mermaid side by side; tabs/accordions with changes show a dot (accordions open); `j` next change, `k` previous change. No diff on new pages, metadata-only changes, or pages changed on the deployment branch after the branch started.

Preview troubleshooting checklist (useful as build-error hints): missing `docs.json` at content root; invalid JSON; schema errors (`theme`, `navigation`, unresolved `$ref`); missing nav paths; invalid frontmatter; broken images.

### 3.5 Rollbacks (enterprise in Mintlify)

| Aspect | Rule |
| - | - |
| Who | Owner, admin, publisher, editor. Hidden for commenter/viewer. |
| Range | Any of the last 10 successful builds. |
| Action | Expand a successful publish > **Roll back**. Serves that build within seconds; no Git revert, no rebuild. The newest successful build has no **Roll back** button. |
| While rolled back | New commits keep building and appear in Publishes but do not go live. |
| Return | **Undo rollback** on the build rolled back to, or **Promote** on the newest successful build. Both serve the newest successful build. |
| Limits | Not supported when authentication is enabled; previews cannot roll back; cannot roll back to builds before the feature existed. |
| Audit | Recorded under **Project** category (rollbacks and promotions). |

---

## 4. Web editor

Open by default when the dashboard loads. Autosaves to local/server state (persists across tabs, devices, network loss); publish is the only step that writes to Git. Incoming pushes sync into the editor by three-way merge; conflicts keep both versions highlighted.

### 4.1 Layout

| Area | Contents |
| - | - |
| Top bar | **Collapse sidebar**; **Ask agent**; on private pages **Share**; on site pages **Preview**, **Publish** (or **Request review**), branch selector (when visible), **More options** (Page settings, Comments, Version history, Duplicate, Move, Copy link, Source mode switch, Branches toggle, Move to trash / Delete page, Star). Page icon via **Add icon**. |
| Sidebar sections | **Navigation** (pages in docs.json), **Files** (repo files not in nav: snippets, images, videos, OpenAPI specs, `docs.json`), **Recents** (3 shown, **Show more** up to 10), **Starred** (personal), **Personal** (private pages), **Shared with me**. Recents/Starred/Shared with me hidden when empty. Sections reorderable by drag (order stored in browser), collapsible (stored on account). In a site, Recents/Starred list only private pages. Multi-repo: combined or repo menu. |
| Bottom of sidebar | **New page**, **Site configuration** (global nav, site settings), **Search**, **Inbox**, **Get help**, avatar. |
| Canvas | 768px column by default; **Fit editor to full width** option; optional breadcrumbs. |
| Dashboard search | `Cmd/Ctrl+K`. Finds pages, settings pages, `docs.json` sections, Analytics/Publishes sections, automations by name; runs actions (invite members, create automation, open/close agent, show/hide sidebar, toggle theme, contact support, list keyboard shortcuts); role-gated actions hidden; suggests context-specific results before typing. |

### 4.2 File tree and page operations

| Operation | Behaviour |
| - | - |
| Create page | Plus button on section header or group/element > **New page** (header = top of nav; element = inside; Files/folder = file outside nav). Bottom **New page** adds to top of nav. File named after title. |
| Add existing page | Plus > **Add existing page** to put a repo file in nav. |
| Create nav elements | Same plus menu creates groups, tabs, dropdowns, anchors, languages, products, versions. **Convert to** changes element type. Invalid nestings (tab in group) prevented. |
| Knowledge base nesting | `/page` slash command creates a child page, inserts link at cursor, link text follows title. |
| Reorder / nest | Drag in Navigation; written to `docs.json` on publish. Multi-select: Shift-click range, Cmd/Ctrl-click toggle; drag or right-click to move, duplicate, delete; `Esc` clears. |
| Add/remove from nav | Drag Files > Navigation (folder becomes group) or **Move to navigation**; drag out or **Move to files** to remove from nav without deleting; undo toast. |
| Move | Options menu > **Move** or `Cmd/Ctrl+Shift+P`; picker with search, expand; options depend on section. Roles: owner/admin/publisher/editor; disabled in suggesting mode; no moves in Shared with me. |
| Copy to project | Options menu > **Copy to a project** (needs access to both projects). Copy is independent. |
| Delete | **More options** > **Move to trash** (page + nav entry removed; **Undo** toast). Private pages: **Delete page**, permanent. Deleting a folder deletes all inside; publishes together. |
| Duplicate, Star, Leave | Duplicate in menu; **Star** personal; **Leave** removes shared page from your sidebar. |
| File open rules | MDX/MD (incl. snippets) visual or source; images preview with zoom; video plays; `docs.json` source only; text/code (YAML, JSON, CSS, JS, `.jsx`, `.tsx`) source editor; fonts/archives not previewable. Drag files from computer onto **Files** to upload. |
| API-reference pages | Pages with `openapi`, `openapi-schema`, or `api` frontmatter render endpoint and fields labelled **Generated from OpenAPI**, read-only; user content allowed between; empty `description` shows spec description, editing it saves `description` to frontmatter. |
| Page settings panel | **URL** (path; changing moves file; redirect URL); **Navigation** (sidebar title, tag, mode, hidden, user groups allowed); **SEO & sharing** (Open Graph image, keywords); **Thumbnails** (overrides); **Properties** (owner, custom properties). Group/tab/anchor/dropdown/product/version/language/menu-item settings panels have their own panels and a **Thumbnails** section. |
| Version history | **More options** > **Version history** > pick version, diff vs current, **Restore this version**, **Exit comparison**. New version ~10 s after editing stops, at least once a minute during continuous edits; Git-sync changes create versions with author "Git sync". Branch-scoped. Not for `docs.json`. Restore: owner/admin/publisher/editor (private pages: Editor or Full Access). Private page restore affects all branches. |
| Reset editor | Editor settings > **Reset editor**: discards local state, reloads, resyncs from Git; loses uncommitted changes; for empty tree or `Unable to find docs.json`. Owner/admin/publisher/editor. |

### 4.3 Visual and source modes

| Aspect | Visual | Source |
| - | - | - |
| Rendering | WYSIWYG blocks | MDX text with line numbers (CodeMirror) |
| Components | `/` menu | `<` menu |
| Toggle | `Cmd/Ctrl+Shift+S` or **Source mode** switch; choice remembered | same |
| Collaboration | yes | yes; mixed modes on same page |
| Comments | create and view | view/reply/resolve only; cannot start new |
| Suggestions | yes | unavailable while suggesting mode is on |
| Save key | autosave | `Cmd/Ctrl+S` formats document; asks confirmation if a single change alters >10,000 chars |
| Invalid MDX | n/a | stays local to author until fixed; teammates only receive valid content; invalid MDX disables **Publish** and **Request review** (tooltip shows count of pages with errors) |

Slash/insert commands named in the docs: `/` opens component menu (see components spec); `/image`, `/video`, `/embed`, `/page` (knowledge base); `:` + keyword emoji picker; `@` mention menu (teammates and pages); block hover menu **Block actions** > **Add block below**, **Turn into**, **Comment**. Markdown shortcuts such as `##` + space convert block type. Smart substitutions in visual mode (skipped in code and in suggesting mode): `->` to arrow right, `<-` to arrow left, `=>` to double right arrow, `<=` to less-or-equal, `>=` to greater-or-equal, `!=` to not-equal.

### 4.4 Media

| Rule | Value |
| - | - |
| Insert | `/image`, `/video`, drag from computer, or drag from **Files**; file path editable before insert |
| Storage folders | `images/`, `videos/`, `files/`; committed with next publish |
| Accepted | PNG, JPG, GIF, WebP, AVIF, ICO, BMP; MP4, WebM, MOV; PDF. SVG upload not allowed in the editor. |
| Size | 20 MB per upload (sites) |
| Image interactions | click to select; drag to move (including in/out of frames, cards, tabs, callouts); edge handles resize; `Delete`/`Backspace` removes |
| Dark mode image | **Edit Image** > clear **Same as light mode** under **Dark mode** > choose image > **Save changes** |
| Rename | **Edit Image** > **Rename file**, or Files options menu; references across pages updated on publish except inside code blocks |
| Embeds | `/embed`: **Video link** tab (YouTube, Loom, Vimeo URL or direct video file link) or **Embed code** tab (iframe/snippet) |

### 4.5 Branches, saving, publishing

Saving: automatic, not a commit. Edits on a deployment branch are "pending changes" (content, new/deleted pages, nav, media, configuration).

Git mapping:

| Editor action | Git operation |
| - | - |
| Edit a page | autosave; no commit |
| Publish on deployment branch | commit + push; triggers deployment |
| Edit on a feature branch | commit + push ~15 s after you stop editing; first commit opens PR against deployment branch |
| Request review | marks PR ready for review |
| Merge and publish | merges PR; triggers deployment |
| Create / switch branch | `git checkout -b <branch-name>` / `git checkout <branch-name>` |
| External push or CLI update | three-way merge into editor |

Publish matrix:

| Situation | Available actions |
| - | - |
| Deployment branch, no protection | **Publish** |
| Deployment branch, PRs required | **Create branch** (with **Auto-create branches** first edit auto-branches); on GitHub admins may **Publish without review** on the new branch if the app is on the bypass list |
| Deployment branch, Require review before publishing on | **Request review** |
| Deployment branch protected on GitHub + review required | **Create branch**, then **Request review**; admins **Publish without review** (bypass list needed) |
| Feature branch, no protection | **Request review**, then **Merge and publish** |
| Feature branch, review required | **Request review**, then **Publish approved changes** after every page approved; admins **Publish without review** |
| Feature branch (Bitbucket, review required) | **Request review**, then **Publish approved changes** |
| Feature branch in Mintlify-hosted repo, no approvals | **Publish** (merge) |
| Feature branch without PR, deployment branch needs no approvals | **Publish** (opens PR and merges) |
| Feature branch, protected | **Create branch** |
| Sub-branch with open PR | **Publish to `<deployment branch>`**, **Merge into `<parent branch>`**, **Change target to `<branch>`** |
| Auto publish on | no branch selector, no **Publish**; commits ~1 min after edits stop |
| Private page | no publish; **Share** |
| Viewer | no **Publish** |

Publish semantics: one publish at a time per branch (queue). If one change fails, others publish and the failed one (plus dependents) stays pending. Selective publish (deployment branch without protection only): **Publish** menu lists **Your changes** with checkboxes (all preselected; clearing all disables **Publish**); with **Show teammates' changes** on, adds **Modified by others** (unselected by default); per-section **Discard**/**Discard all**; contributors icon; dependent changes (page + nav entry) must be selected together or publish errors. Feature-branch publish includes every pending change.

Branch management: branch selector (deployment branch shows **Live** badge) > **Find a branch** field (title) > **New branch** (default name is current date; with pending changes choose **Bring them to this branch** or **Leave them behind**). Menu lists deployment branch, editor-created branches, branches with open/draft PRs (with PR status); others via search or **Show all branches**. Hover actions: **Open in GitHub** (provider name), **Rename branch** (changes displayed title and PR title, not Git name), **Delete branch** (closes PR, deletes branch and unpublished work; viewers cannot). Selector hidden on unprotected deployment branch unless **Branches** toggled on in **More options** (personal preference); always shown when protected or on feature branch. Sub-branches (GitHub, GitLab, Azure Repos): branch whose parent is not the deployment branch.

Conflict handling: on a branch, same-region change on deployment branch makes publish menu show **Can't publish these changes** and disables **Publish**; conflicting pages show **Conflict** badge and **Resolve conflicts** banner; per numbered conflict choose **Keep yours**, **Use published**, **Keep both** (or edit in source mode); **Save** / **Reset**; non-page files get per-file choice then **Update this branch?** > **Update branch**; `docs.json` conflicts need an admin. Resolved pages need new review. Choices persist only in the browser until saved.

Commit signing: with a connected GitHub account in Profile, editor commits are signed with the user's account; otherwise the Mintlify GitHub App signs.

### 4.6 Pull request flow

- PR title = branch title. PR opens as a draft when **Create draft pull requests by default** is on (default on).
- Publish menu shows PR status: **Pull request created**, **Review required**, **Changes requested**, **Approved**; Mintlify-hosted repo shows **Draft in progress**; **View request** opens PR in provider. Unresolved comment threads show a warning with count instead of **Ready to publish**/**Approved** (merge still allowed).
- Flow: **Publish** > **Request review** (mark ready) > reviewers approve in Git provider (GitHub reviewers can approve in editor via the **This branch needs a GitHub review** banner after connecting GitHub) > **Publish** > **Merge and publish** (merges, deploys, switches to deployment branch).
- Compare changes: click a changed file in publish menu for diff vs published; **Viewing changes** exits; source-mode diffs have **Unified**/**Split** (default by window width, remembered). Hidden pages appear in the diff list. Images/deleted files listed but not clickable.
- Merge method (**PR merge method**): `Merge` (default), `Squash`, `Rebase`.
- PR description gets a summary of unresolved comment threads, updated live.

### 4.7 Review (enterprise in Mintlify)

Four setups: publish without review (default); review PRs in Git provider; **Require review before publishing** (in-editor approvals); same with a protected deployment branch (GitHub).

Request review: **Request review** > **Choose reviewers** (people, a group, or a custom role; only members who can approve; role/group expands to current approvers, later joiners not added) > **Request**. Request covers every changed page not already in review. Non-page changes (navigation, site settings, deleted non-page files) become one **Site changes** item; each uploaded file is its own item. Sidebar badges **In review**, **Approved**, **Conflict**, **Removed** (deleted pages). Each reviewer gets email plus inbox item.

Reviewing: banner > **Review** > optional comment (<=4,000 chars) > **Approve** (all pages) or **Request changes**. Page diff includes title/description; source mode shows text diff; **Hide changes** / **Show changes** toggle persists across pages and Site settings. Site changes reviewed in **Site settings** with before/after values; navigation tree marks added (green), removed (red), changed (old/new), groups with changes show a dot; `docs.json` read-only diff via **Show changes**. Cannot approve or request changes on own request (exception: branch created by another member and you are a listed reviewer). Multi-approval progress shown as "**1 of 2 approvals**".

After feedback: **View reviews** in banner; **Reviews** tab lists reviewer, status (**Approved**, **Changes requested**, **Awaiting review**, **Removed**), comment, **Previous reviews**; only current decisions count. **Re-request review** asks only reviewers who requested changes or whose approval lapsed.

Publish approved: owner/admin/publisher > **Publish** > **Publish <Requester>'s changes** > confirm (label **Publish approved changes** or **Publish changes** on branches). Commit gets `Approved-by` trailers (public repos: GitHub no-reply email or name only). Navigation changes depending on another unapproved request stay unpublished.

Other actions: add reviewers to open request (**Publish** menu > **Reviewers** > **Request**; on deployment branch only requester or reviewers; on a branch any non-viewer; cannot add branch creator; can add requester only on others' branches); **Withdraw** (banner **More review actions**; per-reviewer **Withdraw**, only requester; removing all reviewers or discarding all changes closes it); auto-close on PR merge (closed as published) or PR close/branch delete (discarded); disabling the setting closes all requests and notifies reviewers as withdrawn.

Publish without review (**Publish without review** > dialog **Publish without review?** > **Bypass and publish**): owner, admin, custom role with **Bypass review**; only on branches, never the deployment branch itself; audit action `deployment.review_skipped` with `branch`, `via: merge`, `prNumber`. On Azure Repos requires the connected Microsoft account to hold "Bypass policies when completing pull requests". On Bitbucket works only if branch restriction does not enforce required approvals.

Edit after approval: with **Dismiss approvals on new changes** off, edited approved pages stay approved on the deployment branch (Git-side changes always need re-review; branch approvals persist while PR open). On, editing prompts **Edit approved page?** and requires **Re-request review** (banner text **You edited this branch after it was approved** / **This branch changed in git after it was approved**). Moving/reordering approved page needs only that page re-reviewed.

Provider-specific reviewer behaviour: GitHub.com approvals in Mintlify approve the PR as the reviewer if they connected GitHub (required by default); GitHub Enterprise, GitLab, Azure Repos, Bitbucket have analogous connect prompts (**Connect GitLab**, **Connect Bitbucket**, **Open profile settings**) and fall back to a PR comment with reviewer name and link. GitHub-side reviews appear for reference only and do not count as editor approvals.

### 4.8 Comments, suggestions, mentions, collaboration

Comments (viewers read-only; commenter and above can write):

| Feature | Behaviour |
| - | - |
| Create | Highlight text > **Comment** icon or `Cmd/Ctrl+Shift+M`; block comment via hover **Block actions** > **Comment** or cursor in block + shortcut; page comment via **Add comment** at title or **New comment** in comments panel; also from diff view on added/unchanged blocks |
| Deleted anchor | Thread moves beside the title with a "commented block was removed" note |
| Panel | **More options** > **Comments**; tabs include **Reviews** |
| Reactions | Emoji on a comment (**Add reaction**), or highlight text > **Add reaction** (creates a comment holding the emoji); notifies the author; visual mode for text reactions |
| Edit/delete | Own comments editable; own comments deletable; admins can delete any under RBAC; deleting first comment deletes the thread |
| Persistence | Never committed or published; copied to new branches by Auto-create branches |
| Mentions | `@` teammate (must have accepted invite) -> email + inbox |

Mentions in page content: `@` in either mode opens menu; mention a teammate (email + inbox if they can access the page; **Page @mention** notification toggle) or a page (link using page title).

Suggestions: highlight > **Switch to suggesting** or `Cmd/Ctrl+Shift+E`; **Suggesting** label in top bar; edits display as highlighted proposals; formatting and structural changes (new blocks, turn-into, Enter before/after headings, code indentation, accordion/card/step titles, tab add/remove/rename/reorder, rich paste) all become suggestions. **Accept suggestion** / **Reject suggestion** resolve the thread. Disabled: source mode, moving pages, path edits while suggesting. Live preview omits unaccepted blocks. RBAC: owner/admin/publisher/editor may accept or reject; without RBAC any member. If the editor agent edits the branch, you are switched to editing.

Ask the agent: `@mintlify` in a comment/suggestion/reply, or highlight > **Ask Mintlify**. Runs in background with page/thread/branch context and replies in-thread; edits only on explicit change requests, never publishes; commenters get read-only replies.

Real-time editing: same page and branch, live cursors and avatars, visual and source mix, automatic merge (no conflicts within a page), undo only own edits, offline edits save locally and sync, invalid MDX stays local, AI agent shows as collaborator with live cursor.

### 4.9 Live preview and sharing

- **Preview** in top bar: full-screen render of unpublished edits, no build; **Refresh preview**, **Close preview**, **Site settings** (edit config in context), **Ask agent**. Option **Open live preview in new tab**. Unavailable for sites using standalone personalization without authentication.
- Preview types: live preview (instant, inside editor, while editor open) vs preview deployment (build needed, shareable URL, until PR merges/closes).
- **Copy link** on a page: editor deep link usable by any org member.

### 4.10 Private pages and guest sharing

Private pages: **Personal** section; plus button > **New page** / **New folder**; drag Markdown/MDX files in to import; **Change icon** on folders (Icons or Emojis tab, **Remove**); autosave, never committed. **Share**: search teammates with role **Full Access** / **Editor** / **Commenter** / **Viewer**; general access **Only people invited** or **Everyone at** org (excludes guests); outside email + **Invite** creates a guest (Editor/Commenter/Viewer). Viewers can **Request edit access** (approved by Full Access holders). Only Full Access changes sharing. Move to site: **Move** > **Navigation** or a group (max 20 pages at once; folder becomes group with icon; one-way, discard does not restore). Sharing nav pages with guests (enterprise in Mintlify): **Share** on page or group; applies only to the branch shared from; guest sees them under **Navigation** and in search; guests can only change `title`, `description`, `sidebarTitle` frontmatter and lack Version history.

### 4.11 Editor settings (`/settings/project/editor`)

| Setting | Scope | Default | Behaviour |
| - | - | - | - |
| **Fit editor to full width** | personal | off | canvas edge-to-edge instead of 768px |
| **Show breadcrumbs** | personal | off | nav location above canvas |
| **Open live preview in new tab** | personal | off | |
| **PR merge method** | project | `Merge` | `Merge`, `Squash`, `Rebase` for **Merge and publish** |
| **Auto publish** | project | off | commits ~1 min after edits stop; hides branches/publish; turns off Require review and Auto-create branches; enterprise: admins only; excludes agent branch ops |
| **Auto-create branches** | project, admin only | on for new orgs, off for existing; beta | first change on a protected/branch-required deployment branch moves work to a new branch named after the change (e.g. **Update Quickstart**, **Add Guides group**, **Update branding**); opening pages, cursor moves, selecting, comments do not start a branch; failure keeps changes in browser (**Try again**, **Open draft**); copies unresolved threads; cannot enable while a review request is open |
| **Create draft pull requests by default** | project | on | editor PRs open as drafts |
| **Add co-authors to commits** | project | off | co-author trailers for everyone in the commit; private repos: GitHub no-reply email else account email; public repos: GitHub no-reply email else name only; deactivated members excluded |
| **Show teammates' changes** | personal (deployment branch, no protection) | off | formerly **Granular publishing**; splits Publish menu into **Your changes** / **Modified by others** |
| **Show all branches** | personal | off | branch menu lists every branch |
| **Require review before publishing** | project, admin | off | beta, enterprise; auto publish off when on; turning off closes open requests |
| Sync settings with GitHub / GitLab / Azure Repos | per repo, admin | GitHub on, others off | copies **Required approvals**, **Dismiss approvals on new changes**, **Always require branches** from provider rules; GitLab needs Premium/Ultimate and at most one applicable rule, <=10 approvals, code-owner dismissal off; Azure needs each minimum-reviewers policy <=10, consistent push handling, no last/every-iteration approval policies; **Apply GitHub minimums** raises saved values |
| **Required approvals** | per repo | 1 | range 1 to 10; each reviewer counts once |
| **Dismiss approvals on new changes** | per repo | off | |
| **Always require branches** | per repo | off | forces branch-based publishing; GitHub PR-required protection makes it on; GitLab locked on if token cannot push; Bitbucket can only be turned off |
| **Require connected GitHub account for reviewers** | project | on | GitHub.com; can be turned off only when review is on, repo on GitHub.com, branch protected, app on bypass list (confirm dialog **Stop requiring GitHub accounts?** > **Turn off**) |
| **Require connected GitHub Enterprise account for reviewers** | project | off | needs reviewer callback registered first |
| **Require connected GitLab account for reviewers** | project | off | self-hosted needs callback registered first |
| **Require connected Microsoft account for reviewers** | project | off | Azure Repos |
| **Require connected Bitbucket account for reviewers** | project | off | Bitbucket |
| **AI instructions** | per user | empty | <=20,000 chars; applies to agent sessions and `@mintlify` replies |
| **Reset editor** | action | n/a | see 4.2 |

Multi-repo: a **Repository** menu below the review toggle selects per-repo values for sync, approvals, dismissal, always-require-branches, connected-account requirement; unset values inherit from base source.

Required admin role for settings: owner/admin/publisher/editor may change publishing behaviour; only admins change reviewing, Auto-create branches; enterprise: only admins change Auto publish.

### 4.12 Keyboard shortcuts

Shortcuts shown with macOS / Windows keys. `Shift+?` (outside text fields) or **Get help** > **Keyboard shortcuts** opens the searchable list.

Editor-wide (visual and source):

| Command | macOS | Windows |
| - | - | - |
| Search the dashboard | `Cmd+K` | `Ctrl+K` |
| Open or close the agent | `Cmd+J` | `Ctrl+J` |
| Switch visual/source mode | `Cmd+Shift+S` | `Ctrl+Shift+S` |
| Move current page | `Cmd+Shift+P` | `Ctrl+Shift+P` |
| Show or hide the sidebar | `Cmd+\` | `Ctrl+\` |
| Undo last page action (undo toast visible, focus outside editor) | `Cmd+Z` | `Ctrl+Z` |
| Exit diff or version comparison | `Cmd+Shift+D` | `Ctrl+Shift+D` |
| Apply `docs.json` changes (while unapplied) | `Cmd+S` | `Ctrl+S` |

Sidebar:

| Command | macOS | Windows |
| - | - | - |
| Clear the selection | `Esc` | `Esc` |
| Cancel a drag | `Esc` | `Esc` |
| Save and close a configuration panel (valid unsaved changes) | `Enter` | `Enter` |

Visual mode, text formatting:

| Command | macOS | Windows |
| - | - | - |
| Bold | `Cmd+B` | `Ctrl+B` |
| Italic | `Cmd+I` | `Ctrl+I` |
| Underline | `Cmd+U` | `Ctrl+U` |
| Strikethrough | `Cmd+Shift+X` | `Ctrl+Shift+X` |
| Code | `Cmd+E` | `Ctrl+E` |
| Subscript | `Cmd+,` | `Ctrl+,` |
| Superscript | `Cmd+.` | `Ctrl+.` |

Visual mode, headings:

| Command | macOS | Windows |
| - | - | - |
| Text | `Cmd+Option+0` | `Ctrl+Alt+0` |
| Heading 1 to 6 | `Cmd+Option+1` ... `Cmd+Option+6` | `Ctrl+Alt+1` ... `Ctrl+Alt+6` |

Visual mode, lists and blocks:

| Command | macOS | Windows |
| - | - | - |
| Unordered list (also turns a task into a plain bullet) | `Cmd+Shift+8` | `Ctrl+Shift+8` |
| Ordered list (also turns a task into a plain numbered item) | `Cmd+Shift+7` | `Ctrl+Shift+7` |
| Task list | `Cmd+Shift+9` | `Ctrl+Shift+9` |
| Indent selected list items | `Tab` | `Tab` |
| Outdent selected list items | `Shift+Tab` | `Shift+Tab` |
| Blockquote | `Cmd+Shift+B` | `Ctrl+Shift+B` |
| Next table cell (adds a row from last cell) | `Tab` | `Tab` |
| Previous table cell | `Shift+Tab` | `Shift+Tab` |
| Toggle accordion group (cursor in accordion) | `Cmd+G` | `Ctrl+G` |

Visual mode, content actions:

| Command | macOS | Windows |
| - | - | - |
| Add link to selected text | `Cmd+K` | `Ctrl+K` |
| Add line break | `Cmd+Enter` or `Shift+Enter` | `Ctrl+Enter` or `Shift+Enter` |
| Comment on highlighted text or current block | `Cmd+Shift+M` | `Ctrl+Shift+M` |
| Toggle suggesting mode | `Cmd+Shift+E` | `Ctrl+Shift+E` |
| Component menu | `/` | `/` |
| Emoji picker | `:` + keyword | `:` + keyword |
| Print page (content only) | `Cmd+P` | `Ctrl+P` |

Source mode (CodeMirror; common code-editor keys also work):

| Command | macOS | Windows |
| - | - | - |
| Search the dashboard | `Cmd+K` | `Ctrl+K` |
| Find | `Cmd+F` | `Ctrl+F` |
| Show details at cursor | `Cmd+.` | `Ctrl+.` |
| Go to definition of a component defined in the page | `F12` or `Cmd`+click | `F12` or `Ctrl`+click |
| Bold (wraps in `**`) | `Cmd+B` | `Ctrl+B` |
| Italic (wraps in `_`) | `Cmd+I` | `Ctrl+I` |
| Toggle comment | `Cmd+/` | `Ctrl+/` |
| Format document | `Cmd+S` | `Ctrl+S` |
| Fold all | `Cmd+Option+Shift+[` | `Ctrl+Alt+Shift+[` |
| Unfold all | `Cmd+Option+Shift+]` | `Ctrl+Alt+Shift+]` |
| Indent line | `Tab` | `Tab` |
| Outdent line | `Shift+Tab` | `Shift+Tab` |
| Move line up | `Option+Up` | `Alt+Up` |
| Move line down | `Option+Down` | `Alt+Down` |
| Duplicate line | `Shift+Option+Down` | `Shift+Alt+Down` |

Other keys: preview widget `j` / `k` (next/previous change); `Esc` clears multi-select or cancels drag; `Delete`/`Backspace` removes a selected image; `Enter` in config panel saves.

---

## 5. Analytics

Page: `/analytics` (paid in Mintlify; dashboard activity, user engagement, savings are enterprise). Data usually appears within minutes. Retention 365 days; **All time** means up to 365 days. Assistant conversations deleted after 365 days. Email addresses and phone numbers in assistant conversations and search queries are replaced with `[REDACTED_EMAIL]` and `[REDACTED_PHONE]` in UI, CSV, and API.

### 5.1 Views

| View | Contents |
| - | - |
| **Traffic** | visitors, page views, assistant conversations, searches, feedback; popular pages; referral sources; human vs agent traffic; agent breakdown by provider (ChatGPT, Claude, Cursor, others) with buckets **HTTP clients** (cURL, wget, Python clients), **Browser** (Markdown requests from a browser), **Other** |
| **Assistant** | usage over time; **Conversation categories** (categories = high-level themes, topics = specific tasks; topic table with category, response count, satisfaction, feedback; filter by category or feedback; topic drawer with satisfaction and conversations); **Satisfaction** (thumbs up/down on assistant responses; separate from page feedback); **All conversations** (feedback badge per row, full transcript); **Unanswered conversations** (could not be answered from docs = content gaps) |
| **Search** | volume; frequent queries; queries with no results; click-through rate (CTR) |
| **User engagements** | overview, actions over time, user flow, user funnel (enterprise) |
| **Savings** | time saved and money saved (enterprise) |
| **Feedback** | feedback over time, specific ratings and written feedback, follow-up tracking (documented on the optimize/feedback page, not in scope here) |
| **Dashboard activity** | editor/Git/MCP/Slack authorship analytics (enterprise, not in EU region) |

Traffic classification: every request classified by user agent; only human and agent traffic counts toward visitor and page-view totals; search-index crawlers, AI training crawlers and other bots excluded; Mintlify internal traffic (link checking, revalidation) excluded. Agent visitors identified by IP + user agent (approximates distinct sources, not sessions). Notes: a counting-method change in June 2026 widened agent measurement; visitor counts adopted crawler filtering in September 2026. A self-hosted build should record a methodology version.

### 5.2 Controls

- Date range selector: presets (for example **Last 7 days**, **All time**) or custom calendar range. Exports use the same range. Engagement/assistant date picker defaults vary by view; inbox is separate.
- **Filter** menu: scope to a page or path prefix (`docs/authentication` includes `docs/authentication/*`). **Assistant** and **Search** views are always site-wide. In Traffic, filtering by a page makes the popular-pages ranking start at that page and continue down.
- Dashboard activity controls: source filter (`editor`, `git`, `mcp`, `slack` shown as **Web editor**, **Git**, **MCP**, **Slack**), **Edits**/**Publishes** toggle, **Ranking type** menu, time-zone aware (API accepts IANA `timeZone`, default UTC).
- Asking the editor agent analytic questions is supported (see 8).

### 5.3 Metrics and dimensions

Traffic export columns (categories mutually exclusive, each view counted once):

| Column | Definition |
| - | - |
| `humanViews` | HTML page views from non-bot traffic |
| `aiViews` | views from AI agents (ChatGPT, Claude, Cursor) plus Markdown fetches from clients not recognized as crawlers |
| `searchIndexViews` | search/indexing crawlers (Googlebot, Bingbot, OAI-SearchBot) |
| `trainingViews` | AI training crawlers (GPTBot, ClaudeBot, CCBot) |
| `otherAiViews` | other AI-related bots |
| `totalViews` | `humanViews` + `aiViews` only (the three crawler columns are excluded) |

Assistant export extra columns: `resolutionStatus` (`answered` or `unanswered`), `feedback` (`positive`, `negative`, or empty); plus queries, responses, sources.

Section feedback export (when section feedback is enabled; filter `source` = `section`): `sectionId` (heading anchor; link = `path#sectionId`), `tabId`, `version`, `locale` (empty for other feedback types); `helpful` holds latest vote; `feedback` holds approved comment.

Search metrics: query volume, frequent queries, no-result queries, CTR. CTR counts a search as clicked only when a user selects a specific result (pointer or keyboard activation of a highlighted result); asking the AI assistant instead does not count.

Dashboard activity (enterprise):

| Metric | Definition |
| - | - |
| Active editors | members who edited or published at least once |
| Edits | page edits across all sources |
| Publishes | changes published to live site |
| Pages edited | distinct pages with at least one edit |
| (each shows % change vs the preceding period of equal length; 0% if preceding period predates org access; summary ignores source filter) | |
| Breakdown | per-day, stacked by source; toggle Edits/Publishes |
| Rankings | **Most edited pages** (edits from all sources); **Most viewed pages** (editor opens, max one per member per page per 30 minutes) |
| Members table | columns **Edits**, **Publishes**, **Slack queries**, **Total**; departed members shown as **Removed member** |

Source attribution: Web editor; Git (an edit per changed page per commit, author matched by email; push to deployment branch = publish; GitHub/GitLab track all branches, Bitbucket only the deployment branch); MCP; Slack (credited to requesting member). Viewing permission: owner/admin, or custom role with **Dashboard analytics**; without RBAC any member. Retention 365 days.

User engagements (enterprise):

| Item | Definition |
| - | - |
| Total interactions | CTA clicks + page-level actions |
| Average interactions per session | total interactions / sessions with CTA, action, or page-view activity |
| CTA click rate | CTA clicks / human page views, capped at 100% |
| Delta badges | vs preceding period of same length |
| CTA clicks | clicks on the primary navbar button (`navbar.primary` in docs.json) |
| Actions | context-menu actions, code-block copies, API playground requests, thumbs-up/down feedback |
| Pages table | ranked by clicks + actions; columns page views, clicks, CTA rate, actions, action rate (rates / human page views) |
| User flow | pick an entry point (top 10 pages by starting sessions); follows sessions through entry page and up to 3 further page interactions; each column up to 6 named pages ranked by arriving sessions plus **Other (N pages)** node; node hover shows **In**, **Out**, drop-off; last column no drop-off |
| Funnel: **Search-to-answer** (default) | stages **Opened search** (only for ranges starting 2026-07-31 or later with search-open events), **Entered a query**, **Clicked a result**, **Landed on a page**, **Taken an action** |
| Funnel: **Assistant conversation** | excludes spam-flagged sessions; stages **Started a conversation**, **Got an answer** (>=1 completed answer), **Asked a follow-up** (>=2 completed answers), **Engaged with the answer** (a completed answer plus source click, response copy, web-search-result click, or thumbs feedback in same session, any order) |

Savings (enterprise):

| Item | Definition |
| - | - |
| **Time saved (hours)** chart | categories: **Autopilot (human prompted)**, **Autopilot (agent automated)**, **Self-updating automations**, **Maintenance automations**, **Custom automations** |
| Counting | only merged PRs first opened in the selected range |
| Hours per PR by changed lines | fewer than 20 lines: 0.5; 20 to 99: 2; 100 or more: 5 |
| Fallback when line count unavailable | Draft changelog, Fix broken links, Fix SEO issues, Fix grammar & typos: 0.5; Autopilot, Update from code changes, Fill gaps from assistant conversations, Improve docs from user feedback, Update from support feedback, Translate content, Enforce your style guide: 2; Custom automations: 5 |
| **Money saved** | $12 per assistant-answered question + $100 per hour saved |
| **Questions answered by assistant** | conversations answered without routing to sales or support |

### 5.4 Export

| Export | Entry | Columns / content |
| - | - | - |
| Analytics CSV | **Export to CSV** > category (traffic, referrals, assistant conversations, searches, feedback); emailed download link; uses selected range | see 5.3 |
| Dashboard activity CSV | Dashboard section > **Export to CSV** > **Summary**, **Activity breakdown**, **Most edited pages**, **Most viewed pages**, **Members** > **Export**; uses range and source filter (breakdown/members); emailed link | Summary: `metric`, `value`, `delta`. Activity breakdown: `date`, `source`, `edits`, `publishes`. Most edited pages: `path`, `edits`. Most viewed pages: `path`, `views`. Members: `name`, `removed`, `edits`, `publishes`, `slackQueries`, `total` |
| Audit log CSV | **Export CSV**; emailed link | see 6.6 |
| MCP | `get_analytics_report` tool with `request.report` in `dashboard_summary`, `dashboard_breakdown`, `dashboard_most_edited`, `dashboard_most_viewed`, `dashboard_members`; params `dateFrom`, `dateTo`, `source` (`editor`, `git`, `mcp`, `slack`; breakdown/members/summary), `timeZone` | |
| REST | section 7 analytics endpoints | |

Self-hosted note: CSV-by-email requires an async job and mailer; a simple build can stream the download.

### 5.5 Streaming (enterprise)

Settings page `/settings/organization/streaming`, **Stream configuration** > **Configure**. Admins add multiple destinations. Destination type: Amazon S3 only. Fields: optional label, bucket, AWS region, optional key prefix, authentication **IAM role** (default; **Role ARN**; dashboard shows trust policy with per-org external ID and permissions policy granting `s3:PutObject` on bucket objects) or **Access key** (access key ID + secret; temporary session-token credentials not supported). Destination status: **Active**, **Failing**, **Stopped**, **Paused**; failing/stopped shown above the table with reason; remove via remove icon > **Remove**.

Inclusion model: no events stream until at least one category and one project are selected; the same selection applies to all destinations; new projects are not auto-included; changes apply within ~1 minute.

| Category | Examples |
| - | - |
| Page views | page and Markdown view events |
| Navigation | nav item clicks, nav CTA clicks, version changes |
| Search | queries, result clicks, search closes, search comparisons |
| Page components | expandable, accordion, code block, API playground interactions |
| Feedback | thumbs up/down, detailed feedback |
| AI Assistant | conversations, sources, suggestions, feedback, errors |
| Context menu & MCP | context menu actions, MCP link copies, MCP installs, MCP tool calls |

Output: newline-delimited JSON (`.jsonl`) objects; object names from UTC timestamps, under the optional prefix. Each line: `{ "eventType": "<event name, e.g. docs.content.view>", "payload": { ... } }` where payload may be an object or a JSON-encoded string.

Payload fields: `event_id` (UUID, dedupe key), `subdomain`, `user_id` (authenticated user; for MCP the `sub` of user data), `anon_id`, `session_id`, `created_at` (ISO 8601), `event` (same as `eventType`), `path`, `referrer`, `user_agent`, `ip`, `properties` (object or JSON string). Events may contain personal data (IPs, IDs, queries, feedback contact info).

---

## 6. Settings

### 6.1 Organization

**General** page (`/settings/organization/general`, admins): **Admin contact emails** (one or more; billing alerts, deployment notifications, org communications); **Security contact email** (enterprise; add/update/remove; receives security communications). Other org-level pages: Members, Security, Audit log, API keys, Skills, Streaming, Usage (credits; overages; package). Billing/plan: managed by owner/admin (out of scope for an open-source build).

### 6.2 Members and invitations (`/settings/organization/members`)

| Action | Detail |
| - | - |
| Invite | **New member** field: emails separated by comma, semicolon, space, or newline; max 250 per submit; choose role (default **Viewer** on enterprise); **Invite**. If any entry is invalid, duplicate, already a member or invited, a review drawer opens (remove rows, change roles, **Send invites**). Also reachable from the project switcher > **Invite members** and dashboard search. Invite scope: up to your own role; without RBAC any member can invite. |
| Bulk invite | **Bulk invite**: upload CSV, choose role, review (paid in Mintlify). |
| Pending invites | **Invites** section; actions **Resend invite**, **Cancel invite** (admins only; link no longer works). |
| Change role | row menu > **Edit role** > **Edit access and permissions** drawer > **Organization** > **Role** > **Save**; effective next dashboard load; cannot change own role; owner changes only via transfer; SCIM-managed rows show **Managed by SSO**. |
| Project role | in same drawer under project name: choose role (more access than org role) or **No access**; choose org role again to remove. |
| Custom access | drawer **Access**: **All repos** or a custom access or **Create custom access**; **New custom access** in **Custom access** section (**Label**, optional **Description**, **Repos** at least one; label unique per project); stays **All repos** for project admins. Edit/delete from section menu. |
| Transfer ownership | owner only; **Edit role** > **Owner** > **Save** > type `TRANSFER` in **Transfer ownership?** dialog > **Transfer ownership**. Previous owner becomes admin. Target must be an active member (not pending invite, not IdP-managed). Only owner sees **Owner** role. |
| Assign custom role | custom roles appear below built-ins in every role picker; only roles whose permissions you hold are offered. |
| Delete custom role | **Custom roles** section menu > **Delete role**; reassign members (unreassigned become viewers); **Delete permanently**; blocked if role comes from IdP. |
| Remove member | admins; row menu > **Remove member**; dialog warns e.g. "2 API keys will stop working" (expand to list admin and assistant keys; expired keys omitted); **Remove**. Deletes member's keys. Cannot remove owner or **Managed by SSO** member. Audit entry per key (enterprise). |
| Revoke credentials | admins; row menu > **Revoke credentials**; checkboxes: **Sessions** (signs out dashboard), **CLI tokens** (signs out CLI), **API keys** (deletes member's keys), **Discovery API keys** (deletes assistant keys), **M2M clients** (machine-to-machine credentials), **Connected apps** (OAuth-authorized apps); **Revoke**; irreversible; membership kept; cannot revoke own. |

### 6.3 Roles and permissions

Built-in roles: `owner`, `admin`, `publisher`, `editor`, `commenter`, `viewer` (displayed capitalised: Owner, Admin, Publisher, Editor, Commenter, Viewer). Plus **Guest** (restricted to shared pages). Without RBAC (non-enterprise), every member has full access. Roles gate the dashboard/editor only, never Git: anyone with repository write access can push, and pushes to the deployment branch deploy. You may only invite/assign roles up to your own.

Permissions matrix (Y = yes):

| Permission | Viewer | Commenter | Editor | Publisher | Admin | Owner |
| - | - | - | - | - | - | - |
| View pages | Y | Y | Y | Y | Y | Y |
| Preview unpublished edits | Y | Y | Y | Y | Y | Y |
| Comment on pages | - | Y | Y | Y | Y | Y |
| Create and edit pages | - | - | Y | Y | Y | Y |
| Reorganize pages | - | - | Y | Y | Y | Y |
| Delete pages | - | - | Y | Y | Y | Y |
| Publish changes if review isn't required | - | - | - | Y | Y | Y |
| Request a review | - | - | Y | Y | Y | Y |
| Approve review requests | - | - | - | Y | Y | Y |
| Publish approved changes | - | - | - | Y | Y | Y |
| Publish without review if review is required | - | - | - | - | Y | Y |
| Merge branches from the editor without approval if review is required | - | - | - | - | Y | Y |
| Manage site and workspace settings | - | - | Y | Y | Y | Y |
| Set up or turn off a site | - | - | - | - | Y | Y |
| Invite and remove members | - | - | - | - | Y | Y |
| Assign roles | - | - | - | - | Y | Y |
| Manage page access | - | - | - | - | Y | Y |
| Manage custom domain | - | - | - | - | Y | Y |
| Manage billing and plan | - | - | - | - | Y | Y |
| View dashboard analytics | - | - | - | - | Y | Y |
| Delete the project | - | - | - | - | - | Y |
| Delete the organization | - | - | - | - | - | Y |
| Transfer ownership | - | - | - | - | - | Y |

Role semantics: Owner = admin plus delete project/org and transfer ownership (exactly one per org). Admin = full control incl. billing and custom domain; can publish a branch without review (on protected deployment branches only if the GitHub app is on the bypass list). Publisher = editor plus publish and approve. Editor = create/edit content, comment, request reviews, manage site/workspace settings, integrations, API keys, assistant; cannot publish or approve. Commenter = viewer plus comment. Viewer = view and preview unpublished edits.

Additional facts from other pages: rollbacks allowed to owner/admin/publisher/editor; API keys creatable by owner/admin/publisher/editor (limit 10 per hour per org); Slack app installable by owner/admin/publisher/editor; the editor agent openable by owner/admin/publisher/editor; Reset editor by owner/admin/publisher/editor; publishing/turning off a site, owner/admin; delete project, owner only under RBAC; editor-change settings, see 4.11.

Custom roles: **Custom roles** section on Members page (owner/admin manage); **New custom role** > **Label** (shown in menus) + optional description > pick permissions or **Grant all permissions** > **Create role**; **Manage role** from row menu. Groups:

| Group | Permissions |
| - | - |
| Content | **Pages** (read, write); **Comments**, **Publishing and reviews**, **Bypass review** (write only; each requires **Pages** read; **Bypass review** = publish without review like admins) |
| Project | view or manage: **Domain setup**, **Site**, **Editor**, **Git**, **Assistant** (project-level settings) |
| Organization | view or manage: **Members**, **Security**, **Billing**, **API keys**; **Dashboard analytics** (view dashboard activity analytics) |

You can only grant permissions you hold; owner-only permissions (delete org, transfer ownership) are unavailable; every custom role can always view the org, project, its publish history and members.

Project roles: per-project override. Can give more access (admin, publisher, editor, commenter, viewer; must exceed org role; for a custom org role must include all of it) or block (**No access**: hidden in dashboard, editor, CLI, MCP; deep links redirect to another accessible project). Not settable for owner/admin; you can only assign roles whose permissions you hold; cannot change your own; raising org role to include the project role removes it; promoting to admin removes **No access** assignments. Members page **Role** column shows role on the currently open project.

Custom access (multi-repo, enterprise): member sees only repositories in their custom access (editor, search, comments, agent, MCP and nav hide others). One per member per project; **All repos** default; not applicable to owner/admin or project admins (promotion removes it); single-repo projects unaffected; cannot remove a repo that would empty a custom access.

Guests: see only shared pages/folders; per-page role Viewer/Commenter/Editor (no Full Access except on pages they create); can use editor, inbox, account and notification settings; no org settings or member list; no **Personal** section (private shares appear in **Shared with me**); cannot share pages, view embedded databases, or sign in to authenticated docs sites; `@mintlify` in comments does not start the agent for guests; can add pages inside private folders where Editor; "Everyone at" org sharing excludes guests; invited via role **Guest** or from a page's **Share** menu by owner/admin/publisher/editor.

### 6.4 SSO, SCIM, session security, network access (enterprise-optional)

SSO (SAML) at `/settings/organization/access` **SSO** section: **Verify email domains** (admin portal shows DNS record; badge **Verified** in **Verified email domains**); **Set up SSO** (disabled until a domain is verified); status **SAML SSO** + **Connected**; **Manage SSO** reopens portal. After connection, any sign-in with a verified-domain email goes to the IdP; sign-in from login page or IdP app catalog. First SSO sign-in auto-provisions a member with the IdP-assigned role, default **editor** if none assigned. Delegated to a third-party admin portal in Mintlify; a self-hosted build would implement OIDC/SAML directly.

SCIM: **SCIM** section > **Set up directory sync** > portal steps (Okta, Microsoft Entra, other); **Directory sync** badge **Connected**; **Manage directory**. Provisioned members get IdP-assigned role (changes sync); rows show **Managed by SSO**; removal in the IdP deletes membership and keys. Audit logs cover SCIM provisioning/deprovisioning (no own category).

Session security (**Policies** section of Security page):

| Setting | Rule |
| - | - |
| Idle session timeout | toggle + value + unit (minutes, hours, days). Off means 14 days idle. Any dashboard request resets timer. |
| Maximum session lifetime | toggle + value + unit (minutes, hours, days, weeks). Off means no cap. Measured from sign-in; activity does not extend. Lowering applies to active sessions on next request. |
| Bounds | both 5 minutes to 14 days (20,160 minutes) |
| Interaction | session ends at whichever limit hits first |
| Audit actions (**Organization** category) | `org.session_security_session_duration_updated`, `org.session_security_session_duration_deleted`, `org.session_security_max_session_lifetime_updated`, `org.session_security_max_session_lifetime_deleted`, `org.session_security_ip_allowlist_updated` |

Dashboard IP allowlist (**Allowed IP addresses**): entries are single IPv4/IPv6 addresses or CIDR ranges (`203.0.113.7`, `2001:db8::1`, `10.0.0.0/8`, `2001:db8::/48`); add with `Enter` (comma-separate for several); saves immediately; first entry requires **Add and enable** confirmation; remove with x; removing the last entry disables it; badge **Active** (>=1 entry) / **Disabled**; current IP displayed above the field to avoid lockout; blocked requests get a message that the address is not on the allowlist. Applies to dashboard, editor and SSO sign-in; not to the published docs site; API requests use separate per-key IP controls.

### 6.5 Notifications and inbox

Notifications (`/settings/personal/notifications`, per-user): each event has **Email** and **Slack** toggles.

| Category | Events | Email default |
| - | - | - |
| Comments | new comments on a page, replies to followed threads, `@` mentions, thread resolutions, reactions | on (reactions off) |
| Pages | `@` mentions in page content; review requests; approvals and publishes of your own requests (when review required) | on |
| Suggestions | new, accepted, rejected | on |
| Automation runs | succeeded, failed | off |
| General product feedback | positive and negative page feedback | off |

Slack defaults off for all events. **Delivery** per Comments and Suggestions section: **Immediately** (default) or **Daily digest** (one summary a day with counts per type, via email and/or Slack matching switches). Slack: **Integrations** > **Connect Slack** (installs `mintlify` app if needed; owners/admins/publishers/editors can install); alt path **Open Slack** > DM `connect notifications` > **Connect account** (link valid 1 hour); **Disconnect** turns off Slack notifications and clears pending digests. Not available on the EU platform. Notifications do not affect the inbox.

Inbox (left sidebar **Inbox**; per project; dot for unread):

| Aspect | Detail |
| - | - |
| Item creation | reply in thread you started or were mentioned in; `@` mention in a comment or page content (new mention on a page returns the existing item to **Unread**); comment/suggestion on a page you own (private page you manage or page you wrote most of) and later replies; a page or folder shared with you; review request addressed to you (and approvals/publishes of yours); verification status change or expiry for a page you own/verified |
| One item per thread | new activity updates it and moves it to top; your own actions never create items |
| Sections | **All**, **Suggestions** (filters **From the agent**, **From people**), **Comments** (**Mentions**, **On my pages**), **Requests & invites** (**Requests**, **Invites**), **Verification** (**For me**, **Outdated**, **Needs verification**, **Verified**) with counts; date picker default last 30 days |
| Actions | **View** (opens thread), **Review** (suggestion or review request), **View page**, **Dismiss** (suggestion only; not a rejection), **More inbox actions** > **Mark all as read**, **Restore** (from Read back to Unread) |
| Read transitions | opening a comment or share; thread resolved; suggestion accepted/rejected; access removed; review request approved/published/withdrawn/discarded; suggestions stay unread until acted on or dismissed. Status labels on read items: **Resolved**, **Applied**, **Rejected**, **Access removed**, **Approved**, **Published**, **Withdrawn**. New activity returns an item to Unread. |
| Read tab | **All** > switch **Unread** to **Read** |
| MCP | `read_inbox` tool |

### 6.6 Audit logs (enterprise-optional; `/settings/organization/audit-logs`)

Visible/exportable only by org admins. Retention 455 days; view and export the last 90 days. Row detail fields: Timestamp, Actor (email), Action, Event ID, Category, Outcome (succeeded/failed), Resource (name and ID), Error, Metadata. Filters: preset date range and **Category**:

| Category | Covers |
| - | - |
| Organization | org settings updates, deletion requests |
| Member | invitations, removals, role changes, credential revocations |
| Project | config changes: custom domains, authentication, Git sources, MCP client credentials, rollbacks, build promotions |
| Preview deployment | creation, updates, authentication changes |
| API key | API key and discovery API key creation and deletion |
| Assistant | support email, web search sites, starter questions |
| PDF export | generation and deletion |
| Integration | installs, removals, config changes (GitHub, GitLab, Bitbucket, Azure DevOps, Slack, Discord, Microsoft Teams, Linear, Notion, MCP connectors) |
| Billing | subscription updates, add-ons, invoice views |
| Quota | overage policy and alert config |
| User | individual notification settings |
| Audit log | views and exports |
| Auth | logins, logouts, session creations |
| Support | support-case visibility changes |

SSO, SCIM and automation events have no category filter; use **All categories**. Named actions: `api_key.deleted` (admin keys) and `discovery_api_key.deleted` (assistant keys), category **API key**, resource = key ID, metadata `key_start` and `revoked_member_email`, actor = admin who removed/revoked (or IdP via SCIM); `deployment.review_skipped` in **Project** with metadata `branch`, `via: merge`, `prNumber` (not recorded for approved changes, failed publishes, or auto publish); session-security actions in 6.4.

Streaming: add multiple destinations (**Amazon S3** or **Datadog**), optional label; S3: bucket, region, IAM role ARN (default; trust policy with external ID + permission `s3:PutObject`) or access key ID/secret, optional key prefix; Datadog: **Datadog site** (for example `datadoghq.com`, `us3.datadoghq.com`, `us5.datadoghq.com`, `datadoghq.eu`, `ap1.datadoghq.com`, `ddog-gov.com`) + API key (not an application key). **Streamed categories** (all by default; selection applies to all destinations) > **Save**. Destination status **Active**, **Failing**, **Stopped**, **Paused**; remove via actions menu > **Remove**. Export: **Export CSV** (filters apply) > emailed download link. Streaming is an enterprise add-on in Mintlify.

### 6.7 Profile (`/settings/account`)

| Setting | Detail |
| - | - |
| Personal information | first name, last name, profile picture (PNG, JPEG, WebP, SVG) |
| **Starting page** (Preferences) | default is the editor; used on dashboard open, org switch, and project root URL; deep links still win |
| **Appearance** | **Light** or **Dark**; per-device |
| Desktop app | **Always open in desktop app** (only if signed in through desktop app; per-browser) |
| **Organization** section | join date; role (when roles used) |
| Integrations | **Authorize** GitHub (commits signed as you; agent PRs attributed to you); **Disconnect**. Variants: **Microsoft** (Azure DevOps; needed for approving when required), **GitHub Enterprise** (**Connect GitHub Enterprise**; shows **Connected as** username), **GitLab** (**Connect GitLab**; self-hosted needs admin callback), **Bitbucket** (**Connect Bitbucket**; authorize on each approval) |

### 6.8 Domains

Custom domains: defined by the glossary as "domain, subdomain, or subpath instead of `.mintlify.site`", managed by owners/admins ("Manage custom domain"), audited under **Project**, custom-role permission **Domain setup**. DNS record details, TLS issuance, and subpath hosting are not in this spec's source pages.

### 6.9 Git settings (`/settings/project/git-settings`)

Not specified field-by-field in these pages. Facts available: repository and deployment branch connection; content-directory setting **docs.json is in a subdirectory**; changing the repository strands old previews for 7 days; provider-specific reviewer callbacks (GitHub Enterprise, self-hosted GitLab) registered in Git settings; Azure Repos connected Microsoft account changeable there; GitLab deployment token determines whether **Always require branches** is locked; GitHub App must be installed on the owning account/org for pushes to deploy.

### 6.10 API keys (`/settings/organization/api-keys`)

Two sections: **Admin API keys** and **Assistant API keys**; **Create key** button; the page lists keys by label (falling back to key start), shows **Expires in ...** badge (within 7 days) and **Expired** badge; project ID is copyable from this page. Options per key: see 7.2. Created-by tracked so member removal deletes their keys. Only owner/admin/publisher/editor create or delete; 10 creations per hour per org. Key shown once.

### 6.11 Other settings pages

**Skills** (`/settings/organization/skills`): sections **Organization** (owners/admins manage) and **Personal**; **Add skill** > **Create a skill** (name, description, instructions) or **Upload a skill** (`SKILL.md`, `.skill`/`.zip`, folder; up to 20 skills per upload; each folder with `SKILL.md` is one skill, other files are references); toggle on/off; menu **Edit**, **Download**, **Delete**, admin **Move to organization**. Agent can save a chat workflow as a personal skill. `SKILL.md` needs YAML frontmatter `name` and `description`. Distinct from assistant skills in the repo.

**Site > Publishing** (`/settings/project/publishing`): **Visibility** (**Access** Public/Private, **Method**), **Status** (address, **Visit site**), **Previews** section (3.4), **Danger zone** (**Turn off site**). **Project > General** (`/settings/project/details`): details and **Danger zone** (**Delete project**). Detailed docs.json-driven site settings are covered in the docs.json spec.

---

## 7. REST API

Base host: `https://api.mintlify.com`. Spec files are split: admin endpoints in `openapi.json` / `admin-openapi.json` / `analytics.openapi.json` / `static-export-openapi.json`; assistant endpoints in `discovery-openapi.json` (mounted under `/discovery`). The path column below is the path shown in each endpoint's header; examples in the docs show the version prefix (`/v1` for the openapi.json family and analytics; `/v2` for `admin-openapi.json` workflow/autopilot/agent; `/discovery/v2` for assistant message, `/discovery/v1` for search and page). Platform REST API requires Pro or Enterprise in Mintlify.

### 7.1 Authentication

`Authorization: Bearer <key>` on every request.

| Key type | Prefix | Belongs to | Use |
| - | - | - | - |
| Admin API key | `mint_` | the organization (usable across its projects) | updates, previews, automations, agent jobs, analytics exports, readers, static export; server-side only |
| Assistant API key | `mint_dsc_` | the project where created | assistant messages, search, page content; proxy through your backend; never ship to browsers |

Assistant API: calls without `groups` return public content only (if every page needs authentication, content open to any signed-in user as if `groups: []`); a server sets `groups` per user; group membership is not verified by Mintlify. Search and page-content requests consume no credits; assistant messages consume credits.

Admin scope: derived from HTTP method. `GET`/`HEAD` need Read; all others need Write. A **Read only** key gets `403` from write endpoints. Expired keys return `401`. IP-allowlisted keys return `403` from other IPs; allowlist entries are IPv4/IPv6 addresses or CIDRs; catch-all `0.0.0.0/0` and `::/0` are not allowed.

### 7.2 Key options

| Option | Values | Default |
| - | - | - |
| Label | text <=256 chars | none |
| Expiration | 7, 30, 60, 90 days or **No expiration** | 90 days |
| Scope (admin keys only) | **Read and write**, **Read only** | **Read and write** |
| IP allowlist | IPv4/IPv6 addresses and CIDRs | empty (any IP) |

Keys cannot be edited after creation; rotate by creating a new key, updating integrations, deleting the old one.

### 7.3 Endpoints

| Method | Path | Auth | Purpose | Key params | Response / notes |
| - | - | - | - | - | - |
| POST | `/project/update/{projectId}` | Admin | Queue a deployment from the configured deployment branch | path `projectId` | returns a status ID (`statusId`) to poll; rate limit 10 per 10 s per org (shared) |
| GET | `/project/update-status/{statusId}` | Admin | Status of a deployment update and other details about docs | path `statusId` | field list not stated |
| POST | `/project/preview/{projectId}` (example URL `/v1/project/preview/{projectId}`) | Admin | Create or update (redeploy if existing) a preview for a branch | body `branch` (must exist in connected repo; no forks; GitHub App required), optional `auth`: `{"type":"password","password":"..."}` (min 8 chars) or `{"type":"mintlify"}` (org-member login) | returns `statusId` (track via update status) and the preview URL; omitted `auth` keeps current access; `403` if plan lacks preview auth, `409` if site/preview auth not enabled; 5 requests per minute per org |
| POST | `/workflow/{projectId}/{workflowSchemaId}/trigger` (example URL `/v1/workflow/$PROJECT_ID/$WORKFLOW_ID/trigger`) | Admin | Run a scheduled (Custom schedule trigger) automation now; picks up changes since last completed run | path ids | `400` for other trigger types; shares limit 10 per 10 s per org; consumes credits |
| POST | `/v2/workflow/{projectId}/{workflowSchemaId}/webhook` | Admin key with write access (org key) | Queue a run of a custom automation with a webhook trigger | path ids; request body ignored; header from automation settings **Copy auth header** | `404` for predefined automations or other triggers; shares 10 per 10 s limit; uses saved prompt and full repo history |
| POST | `/v2/autopilot/{projectId}/webhook` | Admin key with write access | Start an Autopilot run following a prompt | body `prompt` (string) | Autopilot must be enabled; if paused, run waits; 250 credits when a PR is opened/updated; shares 10 per 10 s limit |
| GET | `/v2/agent/{projectId}/job/{id}` | Admin | Get agent job status (deprecated, removed 2027-01-08) | path ids | `status` goes `active` to `completed` or `failed`; `prLink` once PR created |
| POST | `/v2/agent/{projectId}/job/{id}/message` | Admin | Follow-up message to an agent job (deprecated, removed 2027-01-08) | body `prompt` | async; 100 uses per org per hour |
| GET | `/v1/analytics/{projectId}/assistant/caller-stats` | Admin | Conversation counts by caller type | `dateFrom`, `dateTo` | `web`, `api`, `other`, total; each conversation counted once, in the range where it started |
| GET | `/v1/analytics/{projectId}/assistant` | Admin | Assistant conversation history (one row per user turn) | `dateFrom`, `dateTo`, `cursor`; page while `hasMore` is true | row fields: `id`, `conversationId`, `query`, `response`, `responseType` (`answer` or `clarifying_question`, default `answer`), `sources` (title, URL), `resolutionStatus` (`answered`/`unanswered`), `timestamp`, `queryCategory`, `feedback` (`positive`/`negative`/null), `pageUrl`; up to 20 user messages per conversation |
| GET | `/v1/analytics/{projectId}/assistant/threads/{threadId}` | Admin | Full transcript of one thread | path `threadId` (= `conversationId` or the `threadId` query param appended in Link support-routing mode) | ordered messages each with ID, role, content, timestamp |
| GET | `/v1/analytics/{projectId}/feedback` | Admin | List feedback | `dateFrom`, `dateTo`, `source` (`code_snippet`, `contextual`, `agent`, `thumbs_only`, `section`), `status` (`pending`, `in_progress`, `resolved`, `dismissed`), `cursor`; page with `nextCursor` while `hasMore` | types: contextual (`helpful`, optional `contact`), thumbs-only (`helpful`; status always `resolved`), code snippet (`code`, `filename`, `lang`), agent (`comment`, `path`), section (`sectionId`, `helpful`, `comment`; requires `source=section`) |
| GET | `/v1/analytics/{projectId}/feedback/by-page` | Admin | Feedback counts per page path | `dateFrom`, `dateTo`, `source` (`code_snippet`, `contextual`, `agent`, `thumbs_only`), `status` | per page: thumbs up/down (contextual), code-snippet count, total |
| GET | `/v1/analytics/{projectId}/searches` | Admin | Search terms by hit count desc | `dateFrom`, `dateTo`, `nextCursor` pagination | rows: `searchQuery`, hits, click-through rate, most-clicked result path, last searched time; plus `totalSearches` (sum of all hits) |
| GET | `/v1/analytics/{projectId}/views` | Admin | Per-path and site-wide view counts split human/AI | `dateFrom`, `dateTo`, `limit`, `offset`; increment `offset` while `hasMore` | |
| GET | `/v1/analytics/{projectId}/visitors` | Admin | Per-path and site-wide approximate distinct visitors by traffic type | `dateFrom`, `dateTo`, `limit`, `offset` | `total` deduplicated across human and AI (union of distinct IDs) |
| POST | `/readers/{projectId}/invite` | Admin (enterprise) | Invite/update readers on an emails-auth site | body up to 100 readers; `sendEmails` (default true); per-reader groups and access end date; existing readers updated | removed readers can be re-invited |
| POST | `/readers/{projectId}/remove` | Admin (enterprise) | Revoke reader access | body up to 100 emails | readers signed out at next session refresh |
| POST | `/static-export/{projectId}/jobs` | Admin (enterprise, not public) | Start a static export job | path `projectId` | returns `jobId`; `409` if a job is `queued` or `running`; 10 starts per org per hour |
| GET | `/static-export/{projectId}/jobs/{jobId}` | Admin | Poll export job | path ids | `status` (`queued`, `running`, `completed`, `failed`); on completion `bundleUrl` (presigned, time limited), `sizeBytes`, `expiresAt`; bundle is `.tar.gz`; static URLs end in `.html` while canonical/sitemap stay extensionless |
| POST | `/discovery/v2/assistant/{domain}/message` | Assistant | Generate assistant response, AI SDK v5+ compatible, streams SSE (UI message stream, `data: {...}` lines, `text-delta`, ends `data: [DONE]`) | body: `messages` (with `parts`; text parts and `file` parts with `filename`, `mediaType`, `url`), `fp` (fingerprint, `anonymous` or user id), `retrievalPageSize` (recommended 5), optional `context` (array of `{type: "code"|"textSelection", value, path?, elementId?}`), `currentPath` (<=200 chars), `threadId`, `threadKey`, `regenerate`, `filter`, `groups` | response headers `X-Thread-Id`, `X-Thread-Key`, `X-Message-Id`; v1 returns `410 Gone`; limit 10,000 per org per hour |
| POST | `/v1/search/{domain}` (served under `/discovery`) | Assistant | Semantic + keyword docs search with filtering and pagination | body not detailed | free of credits; 10,000/hr per org |
| POST | `/v1/page/{domain}` (served under `/discovery`) | Assistant | Full text of a page by path | body not detailed (page path) | free of credits; 10,000/hr per org |

### 7.4 Rate limits (summary)

| Scope | Limit |
| - | - |
| Trigger update, Trigger automation, automation webhook, Autopilot webhook | 10 requests per 10 seconds per org (shared) |
| Trigger preview | 5 requests per minute per org |
| Analytics endpoints | 100 requests per org per hour (shared across all analytics endpoints) |
| Agent follow-up message | 100 uses per org per hour |
| Assistant message / search / page | 10,000 requests per org per hour |
| Create API key | 10 per hour per org |
| Static export start | 10 per org per hour |
| Automation runs | 500 per automation per day (failed runs excluded) |

Error codes mentioned: `400` (wrong trigger type), `401` (expired/invalid key), `403` (read-only key, IP not allowed, plan lacks feature), `404` (automation not found/wrong trigger), `409` (conflict: job already active, auth not enabled), `410` (assistant v1). No error body schema stated.

---

## 8. Optional AI layers

Entire section is optional for an open-source build; all depend on an LLM provider and credit metering.

**Editor agent** (paid in Mintlify). Chat panel opened with **Ask agent** or `Cmd/Ctrl+J`, for owner/admin/publisher/editor, also on settings pages. Works on the chat's branch (can list/create/switch branches, cannot when Auto publish is on); edits autosave but still need publish; settings changes apply immediately and respect the user's permissions. Capabilities: edit pages, search content, view images (JPEG/PNG/GIF/WebP), mention teammates and pages (no notification emails), edit navigation and `docs.json`, read-only shell (`grep`, `rg`, `find`), research GitHub/GitLab repos and the web, work with private pages, use integrations (enterprise), answer analytics questions, read Slack. Controls: `@` page mention for focus; up to four clarifying questions; model and effort selector (fixed when bring-your-own-model is configured); attachments (images JPG/PNG/GIF/WebP/SVG, PDF, code/text; 5 MB per image/PDF, SVG 256 KB, text/code 20 MB each, max 10 files and 20 MB per message; SVG scripts stripped); asks for comments or suggestions on request (cannot annotate frontmatter or raw MDX tags); reads and replies to unresolved threads and can resolve comment (not suggestion) threads; review changes via file-changes list, **Discard changes**, **Discard all**, **Undo changes**, **Redo changes**; session history (**Show agent history**, groups **Today**, **Last 30 days**, **Older**, **New chat**, delete). Persistent guidance via **AI instructions** (20,000 chars) and **Skills**. Also reachable by `@mintlify` in comments.

**Automations** (enterprise in Mintlify). Each automation = prompt + exactly one trigger. Trigger types: **Content update** (push/merge to project repo), **Code change** (PR merge in connected source repos; per-repo author exclusion and path filter), **Custom schedule** (queues within 10 minutes), **Integration** (event in connected integration or Slack channel message), **Webhook** (custom automations only; see API). Update mode: open a pull request (default) or **Update and merge changes** (off by default; needs bypass permission on GitHub, Maintainer role on GitLab). Configuration: target repository, trigger (and code-change filters), update mode, context repositories, integrations, Slack and email notifications, instructions, target languages. Predefined set with default triggers: Update from code changes (schedule, twice weekly Tue/Thu), Draft changelog (schedule), Fill gaps from assistant conversations (schedule), Improve docs from user feedback (schedule; needs feedback enabled), Update from support feedback (schedule; needs Intercom, Plain, Pylon or Zendesk), Translate content, Fix broken links, Fix SEO issues, Fix grammar & typos, Enforce your style guide (content-update triggered). Runs tab statuses: **Review needed**, **Running**, **Accepted**, **Closed**. PRs are titled with the automation name, grouped/appended where applicable, reviewers derived from source-code authors (GitHub only). Costs 250 credits per run that changes docs; limit 500 runs per automation per day.

**Autopilot** (paid in Mintlify). A background agent that decides what to update with no prompts: opens PRs when merged code changes and runs a daily quality check; facts only from merged code, existing docs and connected specs; messages/issues/feedback only locate work. Dashboard page `/products/autopilot` with chat, **Webhook** section (URL + **Copy auth header**), **Pull requests** > **Merging** (**Require review** default, or **Auto merge** after 3 merged PRs; never merges drafts, conflicted, change-requested or failing/running-check PRs), pause toggle on the **Autopilot** card (auto-pauses when credits exhausted or plan lacks it; resumes automatically; on resume it builds context but does not backfill updates), Slack chat, screenshot refresh, feature-launch handling. Costs 250 credits per self-started run that opens/updates a PR; user-requested work is free.

---

## 9. Glossary

| Term | Definition (paraphrased) |
| - | - |
| Agent | AI for maintainers: researches, writes, validates and proposes changes by PR or direct commit |
| Anchor | persistent top-level navigation link |
| API playground | interactive request tester generated from OpenAPI |
| Assistant | reader-facing AI Q&A with citations; never edits docs |
| Automation | configured agent task with a trigger |
| Branch | separate line of Git work |
| Build | validate and compile project files into a deployable site (production or preview) |
| Commit | saved Git snapshot; editor publish creates one |
| Component | reusable MDX element (card, callout, accordion, tab, code group) |
| Content directory | folder holding `docs.json` (repo root or subdirectory) |
| Context repository | extra repo read by the agent, not published |
| Credits | metering unit for AI usage, pooled per org |
| Custom domain | domain/subdomain/subpath instead of `.mintlify.site` |
| Dashboard | authenticated app for editing, deploys, members, settings |
| Deployment | a built-and-published version of a project (production or preview); also legacy term for project |
| Deployment branch | branch that builds the live site, typically `main` |
| Docs MCP server | read-only MCP per published site at `/mcp` (formerly search/hosted MCP) |
| `docs.json` | required site configuration file |
| Dropdown | top-level menu-style navigation grouping |
| Editor | browser editor with autosave, live preview, Git sync, publishing |
| Feature branch | any non-deployment branch |
| Frontmatter | YAML metadata at top of an MDX page |
| Group | labeled set of pages in the sidebar |
| Integration | connection to another service |
| Language | locale version configured in navigation |
| Live preview | in-editor render of unpublished edits |
| Live site | production site from the deployment branch |
| `llms.txt` / `llms-full.txt` | generated AI discovery files (index / full content) |
| Markdown | plain-text syntax; any page available as Markdown by appending `.md` |
| MDX | Markdown plus JSX |
| Merge | combine branches; merging into deployment branch publishes |
| Mintlify MCP server | authenticated MCP for managing projects (formerly admin MCP); deploy-branch edits stay unpublished until published, other-branch edits go through a PR, settings and automation changes apply immediately |
| Navigation | hierarchy in `docs.json` (pages, groups, tabs, dropdowns, products, versions, languages, anchors) |
| OpenAPI | HTTP API description format |
| Organization | workspace of members, settings, credits, projects |
| Overlay | patch document applied to an OpenAPI spec |
| Page | `.mdx` file rendered as a route |
| Preview deployment | temporary shareable build from a PR or branch |
| Product | top-level navigation for multiple products |
| Project | a documentation site in an org (formerly "deployment") |
| Publish | write changes to Git; effect depends on branch and review rules |
| Pull request | proposal to merge branches (GitLab: merge request) |
| Redirect | rule mapping old URL to new |
| Repository | Git repo; source of truth |
| Reusable snippet | content in a separate file imported into pages |
| `skill.md` | generated file describing product capabilities for agents |
| Source repository | repo with the product code the docs describe; readable by the agent |
| Tab | top-level navigation section for parallel doc areas |
| Theme | base layout and visual system |
| Version | parallel navigation for multiple doc versions |
| WebMCP | browser API letting pages register MCP tools |
| Site / Knowledge base | the two project types (section 1.1) |
| Pending changes | unpublished editor changes on the deployment branch |
| Private page | uncommitted personal draft |
| Guest | restricted member limited to shared pages |

---

## 10. Gaps in the source

Things an implementer needs that these pages do not state:

- Full list of publish/deployment status values and per-status triggers (only **Partially failed**, search badges, **Deleted** previews, and editor progress phases are named); response schema of `GET /project/update-status/{statusId}`.
- Deployments table column names (the docs describe an expandable list with commit message, author and a Details tab, but no column headers).
- Request and response bodies for search, page content, invite/remove readers, and the update endpoints; the exact error response shape.
- Exact URL prefix per endpoint (page headers show `/project/...` and `/readers/...` while examples show `/v1/...` and `/v2/...`).
- Git settings page fields; custom domain procedure; billing and credit mechanics beyond 250-credit examples.
- Traffic view metric definitions beyond the export columns (visitor uniqueness window, referral dimensions).
- Slash-command menu contents (component list lives in the components docs).
- Full notification event identifiers (only categories and labels).
