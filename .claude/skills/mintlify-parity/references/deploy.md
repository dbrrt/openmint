# Mintlify publishing, hosting and access spec

Scope: how a docs repository is connected, built and published; previews, rollbacks and CI checks; custom domains, subpath hosting and reverse proxy rules; CSP; private-docs authentication; and static export / self-hosting. Written for an implementer of an equivalent self-hosted platform. "(paid/enterprise in Mintlify)" marks features that an open-source build may treat as optional.

Sources: /deploy/choose-repository-setup, /deploy/ci, /deploy/monorepo, /deploy/multi-repo, /deploy/multirepo-action, /deploy/authentication-setup, /deploy/emails-authentication, /deploy/deployments, /deploy/preview-deployments, /deploy/rollbacks, /deploy/github, /deploy/gitlab, /deploy/ghes, /deploy/gitlab-self-hosted, /deploy/azure-repos, /deploy/bitbucket, /customize/custom-domain, /deploy/docs-subpath, /deploy/reverse-proxy, /deploy/csp-configuration, /deploy/export, /deploy/self-host, /deploy/custom-portal, /deploy/cloudflare, /deploy/route53-cloudfront, /deploy/vercel, /deploy/eu-hosting, /cli/agent-signup.

Table of contents
1. Pipeline overview
2. Repository connection (GitHub, GitLab, GHES, Bitbucket, Azure Repos)
3. Repository layout: monorepo, multi-repo, multirepo-action
4. Build and deploy lifecycle, status values, manual triggers
5. Preview deployments
6. Rollbacks
7. CI checks
8. Custom domains and TLS
9. Subpath hosting and reverse proxy
10. Content Security Policy
11. Authentication for private docs
12. Static export
13. Self-hosting
14. Gaps

## 1. Pipeline overview

1. A Git repository holds `docs.json`, pages, snippets, assets. A deployment branch is configured per source.
2. A provider integration (GitHub App, or webhook plus access token) tells the platform about pushes and pull/merge requests, and gives it read access to content.
3. A push to the deployment branch triggers a production build; a PR/MR against it triggers a preview build.
4. A successful build becomes the served build for the site. The platform also updates the search index after each publish.
5. Status flows back to the provider as checks, commit statuses or comments.

Hosted default addresses: `<subdomain>.mintlify.site` (EU: `<subdomain>.eu.mintlify.site`). Dashboard: `app.mintlify.com` (EU `app.eu.mintlify.com`). API: `api.mintlify.com`. The repository may be Mintlify-hosted (no GitHub App needed; edited in the web editor) or the customer's own.

## 2. Repository connection

All connection settings live under dashboard "Git Settings". Common fields: provider, repository, deploy branch, optional "docs.json is in a subdirectory" toggle with a path (no trailing slash). Saving a change to the path triggers a new deployment.

### 2.1 GitHub (GitHub App)

| Item | Value |
| - | - |
| Mechanism | A GitHub App installed on the account/org that owns the docs repo; needs org owner or repo admin to install; choose "Only select repositories" |
| Read | `metadata` |
| Read and write | `checks` (status checks on PRs), `code` (read file changes on commit to docs branch), `deployments` (preview deployments for PRs), `pull requests` (branches and PRs from the web editor) |
| Branch protection | App cannot push directly to protected branches |
| Webhook endpoint (cloud app) | not stated |
| IP allowlist | GitHub Enterprise Cloud orgs with allowlists must allow Mintlify egress IP `54.242.90.151` |
| Reset procedure | Uninstall the app, revoke authorized app, reinstall, re-authorize in profile Integrations |
| Clone options for Mintlify-hosted content | One-click clone into a new repo in the user's GitHub org, or manual (download zip, then pick org/repo/branch) |

Troubleshooting checks when pushes do not deploy: app installed on the right repo; pushed branch equals configured deploy branch.

### 2.2 GitHub Enterprise Server (Enterprise in Mintlify)

Customer registers their own GitHub App on GHES named `Mintlify` (homepage `https://mintlify.com`, user authorization callback `https://<ghes-host>/`).

| Item | Value |
| - | - |
| Repository permissions | Checks RW, Contents RW, Deployments RW, Metadata R, Pull Requests RW; no org/account/enterprise permissions |
| Webhook events | Installation, Installation Target, Create, Delete, Public, Pull Request, Push, Repository |
| Webhook URL | `https://leaves.mintlify.com/github-enterprise/:subdomain` (subdomain value supplied by Mintlify; may change) |
| Webhook secret | random string 32+ chars |
| Credentials shared with Mintlify | GHES base URL, App ID, client ID, client secret, installation ID, installation owner, private key (.pem contents), webhook secret |
| Network | Outbound 443 from GHES to `leaves.mintlify.com` (by hostname, no static IPs); inbound 443 from Mintlify egress `54.242.90.151` to GHES; valid (not self-signed) TLS on GHES; air-gapped GHES not supported |
| Reviewer callback | Optional extra callback URL added to the App under "Identifying and authorizing users" so editor approvals mirror as PR approvals |

### 2.3 GitLab (gitlab.com and self-managed)

Mechanism: access token pulls content; a project webhook pushes events.

| Item | Value |
| - | - |
| Fields | Project ID, Branch, Deployment token, optional self-hosted instance URL (`https://`, port 443 only, no credentials in URL, publicly reachable) |
| Token | Project access token, name `Mintlify`, role Maintainer, scopes `api` and `read_api` (personal token allowed but expires). Validation rejects tokens lacking `api` scope or unable to publish to the deploy branch |
| Webhook | Auto-created on save; one per Mintlify org connecting the project; re-created if deleted or URL changed |
| Manual webhook | Name `Mintlify`; URL `https://leaves.mintlify.com/gitlab-webhook`; Secret token = webhook token from dashboard; events: Push events (all branches) and Merge requests events; test with "Push events", expect `Hook executed successfully: HTTP 200` |
| Connection warnings (deploys stop until fixed) | token expired/revoked/unusable; webhook missing; webhook disabled by GitLab after failures; push events off. Dashboard also shows last webhook receipt time; revalidate by clicking the green Active badge |
| Reporting back | MR comment with preview status (plus failure reason); commit status named `Mintlify Deployment (<subdomain>)` on pushes to deploy branch showing running/succeeded/failed with link and description |
| Not available on GitLab | CI checks, Git LFS (LFS files only downloaded from GitHub), Autopilot MR comment replies |
| Self-hosted OAuth (for automations/reviewers only; separate from deploy token) | OAuth app named `Mintlify`, redirect URI `https://app.mintlify.com/api/gitlab-oauth/callback`, not Trusted, Confidential, scopes `api`, `read_repository`, `write_repository`; Mintlify registers webhook at `https://app.mintlify.com/gitlab-oauth-webhook`; needs Maintainer; instance must be reachable from Mintlify egress `54.242.90.151` on 443 and allow webhooks to local network if needed; rotating the secret means revoke connections, remove instance, re-add |

### 2.4 Bitbucket Cloud (Enterprise in Mintlify)

OAuth to `bitbucket.org` (Data Center unsupported). Fields: Workspace slug, Repository slug, Deploy branch. Mintlify registers a repository webhook named `Mintlify` (push and pull request events). Per-repository enable/disable under "Bitbucket OAuth"; disabling removes the webhook; revoking removes all webhooks for that account. All multi-repo sources must be enabled there first.

### 2.5 Azure Repos (Enterprise in Mintlify)

Azure DevOps Services only (not Server), backed by Microsoft Entra ID. Mintlify's Entra app needs admin consent, Basic access at org level, membership in the project, and membership in the project's Project Administrators group (required to create service hooks). Connecting account needs project admin or Manage permissions on the repo. Fields: Organization, Project, Repository, Deploy branch, optional content directory. Creates three Web Hooks service-hook subscriptions: Code pushed, Pull request created, Pull request updated (saving Git settings replaces unhealthy ones). Preview shows as a `Mintlify preview ready` status on the PR. Hooks are not removed when switching provider.

### 2.6 Provider comparison

| Capability | GitHub | GHES | GitLab | Bitbucket | Azure Repos |
| - | - | - | - | - | - |
| Push-to-deploy | yes | yes | yes | yes | yes |
| PR/MR previews | yes | yes | yes | yes | yes |
| CI checks | yes | not stated | no | not stated | not stated |
| Multi-repo | yes | not stated | yes (all GitLab) | yes (all Bitbucket) | yes (all Azure) |
| Git LFS | yes | not stated | no | not stated | not stated |
| Available in EU region | yes | yes | no | no | no |

## 3. Repository layout

### 3.1 Choosing a setup

| | Monorepo | Multi-repository project (Enterprise) | multirepo-action |
| - | - | - | - |
| Storage | subdirectory of one repo | several repos combined at deploy time | child repos copied into a parent repo |
| Site-wide settings | `docs.json` in the docs dir | base source's `docs.json` | parent's `docs.base.json` |
| Providers | any | one provider for every source | GitHub |
| Editing | web editor ok | editor with source switching | synced files overwritten every run |

### 3.2 Monorepo

Enable "docs.json is in a subdirectory" and enter a relative path such as `/docs` (no trailing slash). The directory must contain a valid `docs.json`. Saving triggers a deployment. The repo directory name does not set the public base path (that is a domain setting).

### 3.3 Multi-repository project

- Each source has: provider connection, branch, optional content directory, URL path, own `docs.json`. Each repo can be added once per project (even with different branches/dirs); all sources must be one provider (adding another provider removes the others).
- URL paths: unique, non-overlapping (no `/docs` plus `/docs/api`); at most one source may use root (empty or `/`); leading slashes optional (normalized).
- Base source: first configured by default; its `docs.json` supplies theme, colors, logo, name, top-level navigation, integrations, SEO. Changing the base replaces those with the new base's values. Source order controls product-section order and precedence among non-base sources.
- Other sources contribute navigation (as a top-level product section named from the source `name`), redirects, `.mintignore`, and variables the base lacks. Nested `navigation.products` inside a source is unsupported.
- Cross-source links must be root-relative with the destination's URL path (for example `/api/reference/auth`), never `https://` URLs.
- Path conflicts (root source vs another source): the source with the more specific URL path wins; a warning is logged in the deployment update.
- Variables: merged; base wins; between non-bases the source configured first wins with a warning.
- Redirects: merged; non-base `source` and `destination` are prefixed with the source URL path (external destinations unchanged); base redirects apply as written; duplicate `source` keeps first (base first, then config order) and warns per drop.
- `.mintignore`: per source, relative to its docs root; on conflict the base pattern wins.
- `sourceRef`: `{ "sourceRef": "owner/repo" }` inside a navigation array of the base `docs.json` mounts another source's navigation there. Needs at least two path segments (GitLab nested groups: full path or last two segments unless ambiguous). Referenced source must declare the same navigation kind (a `sourceRef` in `anchors` needs `navigation.anchors`). No cycles, no self-reference, not at top level of `navigation`. Allowed in `anchors`, `tabs`, `groups`, `pages`, `products`, `menu`, and arrays under `navigation.global`. In a tab `menu` it expands to the referenced source's `navigation.groups[*].menu` items (deployment fails if none). Without `sourceRef`, each source becomes a top-level product section.
- Editor: combined navigation tree on the deploy branch only when the base nav includes a page from each accessible source and has no generated API pages or external links outside `navigation.global`; otherwise a repository menu. Each source keeps its own branch protection.
- Removing sources: when one remains, its URL path is dropped and it becomes the root source.

### 3.4 multirepo-action (`mintlify/multirepo-action@v1`)

Per run: fetch each child (only its docs folder, in parallel), copy into `destination` (also the URL path), rewrite root-relative links/images/snippet imports in `.md`/`.mdx` to include the destination (not inside code blocks; links already pointing at another child's destination are left), generate `docs.json` from `docs.base.json`, then open/update a PR (default) or push (`mode: push`). Any child failure fails the run with the parent unchanged.

Config file `.github/mintlify-multirepo.yml`, key `sources[]`:

| Field | Required | Meaning |
| - | - | - |
| `repo` | yes | `owner/repo` |
| `destination` | yes | folder and URL path in parent |
| `path` | no | folder in child containing `docs.json` (default repo root) |
| `ref` | no | branch, tag or full SHA (default child's default branch) |
| `name` | no | nav label when no `sourceRef` (default child's `docs.json` `name`) |
| `exclude` | no | glob list |
| `rewriteLinks` | no | `false` disables rewriting (default true) |

Never copied: dotfiles, symlinks, `node_modules`, child `docs.json`. Only child `navigation`, `variables`, `redirects` are merged. `sourceRef` in `docs.base.json` is replaced by the child's same-kind array (in `pages`: child `pages`, or its `groups` if no `pages`); children without `sourceRef` are appended to the base's top-level `products`/`tabs`/`anchors`/`dropdowns`. Removing a child deletes its folder next run. Workflow triggers: `workflow_dispatch`, `schedule` (cron), `repository_dispatch` type `docs-updated`; concurrency group `mintlify-multirepo`; needs `contents: write`, `pull-requests: write`; private children need a token with `contents: read` (GitHub App token or fine-grained PAT). A child can notify the parent with `gh api repos/<owner>/<parent>/dispatches -f event_type=docs-updated`.

## 4. Build and deploy lifecycle

| Stage | Behaviour |
| - | - |
| Trigger | Push to deploy branch (via App/webhook); saving Git settings; saving domain/auth/visibility settings (site redeploys); API/CLI; manual |
| Build | Reads `docs.json` at configured content root, builds pages; per-page errors (invalid MDX/frontmatter) do not stop the site |
| Result | Publish succeeds, fails, or is **Partially failed** (rest of site published; Details tab lists up to 10 page errors with paths) |
| Search indexing | After every publish; badge next to status: grey with spinner (in progress), orange (updated but some pages could not be parsed; up to 10 paths listed under Details; they stay out of search until changed and republished), red (failed; search keeps previous version) |
| GitHub reporting | Check named **Mintlify Deployment**; completes neutral and lists failed pages on partial failure |
| GitLab reporting | See 2.3 (commit status `Mintlify Deployment (<subdomain>)`) |
| History | Dashboard "Publishes" page: commit message and author per publish |
| Manual trigger | Dashboard "Manual update" button in Publishes; also "Redeploy" for previews; API endpoint "Trigger preview deployment" for previews |
| Publish/unpublish a site | Owners/admins only. Publish: "Set up site", Access Public or Private (with method), "Publish site". Turn off: all pages offline, project reverts to a knowledge base, sign-in settings and custom domains removed |
| Delete project | Irreversible; reserves the subdomain for the org; encryption key destroyed 7 days later; admin gets an email |

Status vocabulary stated explicitly: `Partially failed`, `Deleted` (previews), `running/succeeded/failed` (GitLab commit status), domain `verified`/pending, reader `Invited`/`Active`/`Removed`. A full status enum for publishes (for example queued/building) is not stated.

## 5. Preview deployments (paid in Mintlify)

| Aspect | Behaviour |
| - | - |
| Automatic trigger | PR targeting the deploy branch; GitHub stacked PRs whose bottom PR targets the deploy branch (each preview includes lower PRs' changes); PRs opened by the Mintlify bot against other branches |
| Other-branch PRs (GitHub) | A skipped `Mintlify Deployment` check appears; users with write/admin click **Build preview** on the Checks tab; builds latest commit, check shows requesting username |
| Fork PRs | Not built automatically (runs contributor code). A `Mintlify Preview (fork)` check with Action required status plus a PR comment link to approve |
| Updates | Rebuilt on each push to the source branch; PR comment/link posted by the bot (GitHub), MR comment (GitLab), `Mintlify preview ready` status (Azure) |
| Manual | Dashboard Previews page, "Create custom preview", enter branch; in multi-repo a Repository menu picks the source (other sources build from their configured branches). Optional "Make private" with password of at least 8 characters |
| API | "Trigger preview deployment" endpoint; body may include an `auth` object to set Password or Dashboard login |
| Redeploy | Previews page, open preview, Redeploy |
| URL shape | Generated automatically, unique per branch; subdomain/domain not configurable; custom domains do not apply; recreating a preview for the same branch may issue a new URL. Exact host pattern: not stated |
| Lifetime | Deleted when PR merges/closes or branch deleted; manual previews persist until deleted; any preview with no build for 30 days is deleted; previews from a previous repository stop updating and are deleted after 7 days unless the repo is switched back |
| Deleted state | Remains listed with status `Deleted`; cannot be visited or redeployed |

Preview widget (bottom right, previews only): lists changed files versus the deploy branch (theme v2: "Changes" switch and page count; New and Removed badges; search by title/path; theme v1: file list with "Open in editor"). "Changes" mode (theme v2, previews without restricted access) marks diffs inline: margin bar orange edited, green added, red removed; added words green highlight, removed words red strikethrough; side-by-side for changed images/Mermaid; dot on tabs/accordions containing changes (accordions auto-open); `j`/`k` to step through changes; share with query `?diff=1`. Unavailable for new pages, metadata-only changes, or pages changed on the deploy branch after branching.

Access control (restricting is Enterprise): previews are public by default, even with unpublished content. Options per preview: **Dashboard login** (org members signed in), **Password**, **Emails** (readers by domain or invite; each preview has its own empty reader list; Readers tab supports Invite and Import CSV). If the site requires authentication, preview auth is forced on and new previews default to Dashboard login (Emails selectable via "Sign-in for new previews"). Site setting "Preview authentication" toggle; per-preview "Auth override" (changing redeploys, old password stops working, leaving Emails drops readers). When authentication is turned on for the site, "Existing preview deployments" setting: `Delete public` (default; deletes previews without dashboard/password/emails), `Keep existing`, `Delete all` (confirmation). Multiple sites each follow their own settings. Only previews with auth are encrypted at rest.

Troubleshooting inputs listed: missing `docs.json` at content root, invalid JSON, schema errors (bad `theme`, malformed `navigation`, unresolved `$ref`), missing paths, invalid frontmatter, broken images; validate locally with `mint dev` and `mint validate`.

## 6. Rollbacks (Enterprise in Mintlify)

| Aspect | Behaviour |
| - | - |
| Scope | Serve any of the last 10 successful builds; no commit revert, no rebuild; effective in seconds |
| Roles | Owner, admin, publisher, editor (not commenter or viewer) |
| UI | Publishes page: expand a successful publish, **Roll back** (absent on the newest successful build) |
| While rolled back | New commits still build and are listed but do not go live |
| Return to latest | **Undo rollback** on the rolled-back build, or **Promote** on the newest successful build (both serve the newest successful build) |
| Limits | Not available on sites with authentication enabled; not for previews; not to builds predating the feature |
| Audit | Recorded in audit logs under the Project category (actor and time) |

## 7. CI checks (GitHub only; Pro/Enterprise in Mintlify)

Run on pull requests against the configured deployment branch; configured under dashboard Site > Publishing "CI/CD checks".

| Level | Behaviour |
| - | - |
| `Warning` | Never produces a failure status, even with errors or suggestions |
| `Blocking` | Produces a failure status on any error or suggestion |

| Check | Validates | Reporting |
| - | - | - |
| Broken links | Internal links between pages (same logic as `mint broken-links`); external links not checked | Check run on the PR Checks tab; lists files with broken links |
| Vale | Prose lint with Vale 3.26.0 on added/modified `.md`/`.mdx` files in the PR; passes without running when none changed | Check status plus a warning annotation on each flagged line |

Vale configuration rules:
- If `.vale.ini` exists in the root content directory, only it and its `StylesPath` are used (no default config or vocabulary). `StylesPath` must be a relative path inside the repo (check fails if missing or outside); default `styles` in the content root. Section globs match paths relative to the content root. Changed pages that are symlinks to files outside the repo are skipped and noted in the log.
- Without `.vale.ini`, the default config applies: `StylesPath = /app/styles`, `MinAlertLevel = suggestion`, `IgnoredScopes = code, tt, img, url, a`, `SkippedScopes = script, style, pre, figure`, `Vocab = Mintlify`, and for `[*.{md,mdx}]`: `BasedOnStyles = Vale`, `Vale.Terms = NO`. A built-in vocabulary of common technical terms (product names, languages, abbreviations) is accepted by default; list not reproduced here.
- Custom vocabulary only when no `.vale.ini`: `styles/config/vocabularies/Mintlify/accept.txt` (ignored words) and/or `reject.txt` (flagged words), each at most 1 MB (larger fails the check), merged with defaults. In a monorepo, place `styles/` inside the docs directory.
- Packages: those present under `StylesPath` are used; others may be downloaded only from the Vale package registry.
- MDX: Vale 3.10.0+ locally; use `{/* vale off */}` and `{/* vale on */}` comments, not as direct children between siblings of a JSX component (for example between `<Step>`s).

## 8. Custom domains and TLS

Set under dashboard Site > Publishing (Domain section) or `mint add-domain`. A base path may follow the domain (`example.com/docs`).

Setup method: **DNS configuration** (Mintlify serves all traffic and issues the certificate) or **Reverse proxy** (customer proxies to Mintlify; providers Cloudflare, AWS, Vercel). Domain with base path starts as Reverse proxy in the dashboard; without a base path as DNS; `mint add-domain` uses DNS unless `--setupMethod reverse-proxy`. Switching DNS to Reverse proxy removes Mintlify-managed DNS config and certificate.

Base path rules: starts with `/`, no spaces, query or hash, at most 128 chars, not reserved. Reserved: `/_next`, `/_mintlify`, `/_sites`, `/_live-preview`, `/api`, `/login`, `/logout`, `/mcp`, `/feedback`, `/openapi-specs.download`, `/llms.txt`, `/llms-full.txt`, `/sitemap.xml`, `/robots.txt`, `/skill.md`, `/.well-known`. Changing it rebuilds; the old path serves until the new deploy succeeds, and on failure keeps serving the old path.

DNS records (subdomain, for example `docs.example.com`):

| Type | Name | Value |
| - | - | - |
| TXT | `_acme-challenge.<domain>` | token shown in dashboard (authorizes Let's Encrypt) |
| TXT | `_cf-custom-hostname.<domain>` | token shown in dashboard (proves ownership) |
| CNAME | `<domain>` | `cname.mintlify.builders` (EU: `cname.eu.mintlify.builders`) |
| A (apex only, instead of CNAME) | `@` | `162.159.143.13` (no A option in EU; use CNAME flattening/ALIAS to the EU target) |

Rules: add TXT records first; do not add or change the CNAME/A until both TXT records show verified (green check) or HTTPS may break. Apex: remove stray AAAA records; alternatively CNAME-flatten/ALIAS to `cname.mintlify.builders`, never both A and CNAME. Cloudflare-proxied (orange cloud) domains cannot verify TXT before the CNAME changes: add TXT, switch CNAME, wait (brief invalid certificate possible), or set the CNAME to DNS only for zero downtime; when Cloudflare is DNS provider set SSL/TLS mode to Full (strict) and turn off Always Use HTTPS. CAA: if used, add `0 issue "letsencrypt.org"`. `/.well-known/acme-challenge` is reserved and must not be redirected or rewritten.

Verification states: records pending, then verified (per record, polled in background); a domain waiting for validation can be retried with **Retry validation** (TXT normally validates in about 5 minutes). Behaviour timeline: propagation 1-24 h (up to 48); after records resolve, HTTP works first, HTTPS after certificate provisioning (hours, up to 24 h); free Let's Encrypt certificate, auto-renewed.

Other: removing a domain releases it for other projects (errors on add: "already in use by another deployment in your organization", "already claimed by another organization"). Authentication is not supported on sites with a custom subpath. Canonical URL via `docs.json` `seo.metatags.canonical`. The default `*.mintlify.site` address stays reachable after adding a domain.

## 9. Subpath hosting and reverse proxy

Prerequisite: set the base path (default `/docs`) in the dashboard Domain section so the site is built to serve under it; the directory name in the repo is irrelevant. Proxy target must be `<subdomain>.mintlify.site` (outdated hostnames cause stale content).

### 9.1 Paths that must be forwarded (base path `/docs`)

| Public path | Upstream path | Required | Caching |
| - | - | - | - |
| `/docs` | `/docs` | yes | none |
| `/docs/*` | `/docs/*` | yes | none |
| `/docs/_llms/*` | `/docs/_llms/*` | yes (covered by `/docs/*`; list explicitly when using a granular allowlist) | none |
| `/_mintlify/*` | `/_mintlify/*` (root, never under the base path) | yes | follow origin headers |
| `/mintlify-assets/*` | `/mintlify-assets/*` (root) | yes (harmless if unused) | follow origin headers |
| `/.well-known/vercel/*` | same | yes for Vercel-backed verification | none |
| `/.well-known/acme-challenge/*` | same | yes when external proxy sits in front of a Vercel/ACME flow | none |
| `/.well-known/skills/*` | `/docs/.well-known/skills/*` | optional (root alias) | none |
| `/.well-known/agent-skills/*` | `/docs/.well-known/agent-skills/*` | optional | none |
| `/.well-known/search` | `/docs/.well-known/search` | optional | none |
| `/skill.md` | `/docs/skill.md` | optional | none |
| `/llms.txt` | `/docs/llms.txt` | optional | none |
| `/llms-full.txt` | `/docs/llms-full.txt` | optional | none |

With a custom base path replace `/docs` with it; `/_mintlify/*` and `/mintlify-assets/*` stay at the root (the base-path-prefixed variants return 404). Do not rewrite only `/docs/llms.txt` to root; forward the whole `<base>/*` so `_llms` index links keep the public prefix. Agent search endpoint: `GET <base>/.well-known/search?q=<query>` returns Markdown passages with source URL, page path and a 0 to 1 relevance score; optional `scoreThreshold=<0-1>`; semantic-only matches score at most 0.5; pages advertise it with meta tags `agent:endpoint`, `agent:method`, `agent:instructions`, `agent:documentation`, and Markdown responses repeat them in an `agent:` frontmatter block. Pass the query string through unchanged.

Vercel rewrites equivalent: `/_mintlify/:path*`, `/api/request` to `/_mintlify/api/request`, `/docs`, `/docs/:match*`, `/mintlify-assets/:path+`, all to `https://<subdomain>.mintlify.site`. External proxies in front of Vercel must also pass `/.well-known/acme-challenge/*` and `/.well-known/vercel/*` unmodified and forward `Host` correctly.

### 9.2 Methods and headers

- All HTTP methods must be allowed on documentation and `/_mintlify/*` paths: analytics events and API playground calls are `POST` to `/_mintlify/api/*`. GET/HEAD-only proxies silently break analytics. CloudFront default allows only GET/HEAD; set all methods. WAF rules may block these POSTs (look for blocked paths under `/docs/_mintlify/`).
- Required request headers to the origin:

| Header | Value |
| - | - |
| `Origin` | `<subdomain>.mintlify.site` |
| `X-Forwarded-Host` | public domain, for example `example.com` (every proxied path; no scheme or path) |
| `X-Forwarded-For` | preserve client IP |
| `X-Forwarded-Proto` | original protocol |
| `X-Real-IP` | client IP |
| `User-Agent` | forwarded |
| `Host` | must NOT be forwarded (symptom of violating: features and API calls 404). Exception: the Cloudflare Worker example sets `Host` to the `.mintlify.site` host and `X-Forwarded-Host` to the public domain |

- Caching: no-cache (`no-cache, no-store, must-revalidate`) on docs paths and well-known/llms paths; pass through origin cache headers on `/_mintlify/*` and `/mintlify-assets/*` (versioned `/_mintlify/assets/*` files are long-term cacheable, API responses uncacheable).
- Cloudflare Worker logic: let `/.well-known/*` (except `/.well-known/search`) pass through unchanged; proxy paths matching `^/docs`, `^/mintlify-assets/`, `^/_mintlify/` and `/.well-known/search` (rewritten to `/docs/.well-known/search`) to `<subdomain>.mintlify.site`; set `Host`, `X-Forwarded-Host`, `X-Forwarded-Proto: https`, and keep client IP (`CF-Connecting-IP`). Route patterns must include the root `/_mintlify/*` and `/mintlify-assets/*`. If Cloudflare is also DNS provider, disable proxying on the CNAME.
- CloudFront behaviors (six): `/.well-known/*` (CachingDisabled), `/docs` and `/docs/*` (CachingDisabled; origin request policy AllViewerExceptHostHeader; redirect HTTP to HTTPS; all methods), `/mintlify-assets/*` and `/_mintlify/*` (UseOriginCacheControlHeaders-QueryStrings; AllViewerExceptHostHeader; `/_mintlify/*` all methods), `Default (*)` to the main site origin (CachingOptimized). Origin custom header `X-Forwarded-Host: <public domain>` on the `.mintlify.site` origin. ACM certificate for the alternate domain must live in `us-east-1`. Route 53: alias record to the distribution.
- Let Mintlify manage the domain instead (DNS configuration setup method) only when the domain hosts nothing else.

## 10. Content Security Policy

Hosted sites send this `Content-Security-Policy` on every page: `default-src 'self' https:; script-src 'self' 'unsafe-inline' 'unsafe-eval' https:; style-src 'self' 'unsafe-inline' https:; img-src 'self' data: blob: https:; font-src 'self' data: https:; media-src 'self' data: blob: https:; frame-src 'self' blob: https:; connect-src 'self' data: https: wss:; worker-src 'self' blob:; object-src 'none'; base-uri 'self'; upgrade-insecure-requests;` plus `frame-ancestors 'self' https://dashboard.mintlify.com https://app.mintlify.com; form-action 'self';`. Effects: plain-HTTP resources, `blob:`/`data:` scripts, `<object>`/`<embed>`, cross-origin workers are blocked.

If a proxy overwrites the CSP with a stricter one, allow these (strict-policy domain allowlist):

| Domain | Purpose | Directives | Required |
| - | - | - | - |
| `*.mintlify.site` | docs content | `connect-src`, `frame-src` | yes |
| `*.mintlify.com` | dashboard, API, analytics proxy | `connect-src` | yes |
| `leaves.mintlify.com` | assistant API | `connect-src` | yes |
| `d3gk2c5xim1je2.cloudfront.net` | icons, images, logos | `img-src` | yes |
| `d1ctpt7j8wusba.cloudfront.net` | version and release files | `connect-src` | yes |
| `mintcdn.com`, `*.mintcdn.com` | images, favicons | `img-src`, `connect-src` | yes |
| `cdn.jsdelivr.net` | emoji for OG images | `script-src`, `img-src` | yes |
| `mintlify.s3.us-west-1.amazonaws.com` | S3 images | `img-src` | yes |
| `hcaptcha.com`, `*.hcaptcha.com` | CAPTCHA | `script-src`, `frame-src`, `style-src`, `connect-src` (+ `unsafe-eval`, `unsafe-inline`) | yes |
| `fonts.googleapis.com` | Google Fonts | `style-src`, `font-src` | optional |
| `www.googletagmanager.com` | GA/GTM | `script-src`, `connect-src` | optional |
| `cdn.segment.com` | Segment | `script-src`, `connect-src` | optional |
| `plausible.io` | Plausible | `script-src`, `connect-src` | optional |
| `us.posthog.com` | PostHog | `connect-src` | optional |
| `tag.clearbitscripts.com` | Clearbit | `script-src` | optional |
| `cdn.heapanalytics.com` | Heap | `script-src` | optional |
| `chat.cdn-plain.com` | Plain chat | `script-src` | optional |
| `chat-assets.frontapp.com` | Front chat | `script-src` | optional |
| `browser.sentry-cdn.com` | Sentry | `script-src`, `connect-src` | optional |
| `js.sentry-cdn.com` | Sentry SDK | `script-src` | optional |

For a self-hosted open-source build the Mintlify-specific domains are not needed; the table shows which categories of origin a docs frontend loads from (assets CDN, image CDN, captcha, analytics, assistant API, fonts).

## 11. Authentication for private docs

General: authentication is available only on a custom domain or the Mintlify subdomain, not under a custom subpath. Default when on: every page requires sign-in. Dashboard settings: Site > Publishing > Visibility: Access = Private, Method = Password / Authenticated / Custom (OAuth or JWT) / Emails.

| Method | Plan in Mintlify | Groups | API playground prefill | Personalization |
| - | - | - | - | - |
| Password | Pro+ | no | no | no |
| Private ("Authenticated": Mintlify org members; guests cannot sign in) | all | no | no | no |
| OAuth 2.0 | Enterprise | yes | yes | yes |
| JWT | Enterprise | yes | yes | yes |
| Emails | Enterprise | yes | no | no |

### 11.1 Password
One shared password set in the dashboard; site redeploys; visitors enter it. No per-user data. Handshake, cookie and lifetime: not stated.

### 11.2 Private (Mintlify accounts)
Visitors sign in to the Mintlify organization; membership managed under Members with roles. Not applicable to a self-hosted build beyond "internal users only".

### 11.3 OAuth 2.0 (Authorization Code flow)

Dashboard fields:

| Field | Required | Meaning |
| - | - | - |
| Authorization URL | yes | IdP authorization endpoint |
| Client ID | yes | |
| Client secret | yes | |
| Scopes | no | full scope strings; multiple allowed (include `openid` if reading groups from `id_token`) |
| Additional authorization parameters | no | extra query parameters on the authorization request |
| Token URL | yes | code exchange endpoint |
| Info API URL | no | user info endpoint; omit and the flow only proves identity |
| Logout URL | no | exact-match redirect target on logout (GET, no query params appended); default redirect `/login` |

The dashboard shows a **Redirect URL** to register at the IdP (exact path: not stated). User info endpoint contract: `GET`, header `Authorization: Bearer <access_token>`, no extra query params, called server-side at sign-in, must return the `User` object (11.7).

Groups from token claims (alternative to Info API; needs a client secret): config `{ "source": "id_token" | "access_token", "groupsClaim": "groups" (default), "groupsDelimiter": "," }`. `groupsDelimiter` 1-4 chars, used only to split string claims (omit if group names can contain it); whitespace trimmed, empty segments dropped; without delimiter a string claim is one group; array claims are one group per element, never split. `sub` is read from the info response or the token.

### 11.4 JWT

Requirements: backend that signs a JWT with **EdDSA** (example uses a PKCS8 private key imported with algorithm `EdDSA`) and redirects the browser to the docs. Dashboard: login URL (up to 10 login URLs, each with display name; one URL redirects automatically; two or more show a selection page), optional Logout URL, then "Generate new key" (private key shown for the backend; site redeploys).

Handshake:
1. Unauthenticated visit to `https://docs.foo.com/quickstart` redirects to `<loginUrl>?redirect=%2Fquickstart` (validated `redirect` is forwarded).
2. The customer backend authenticates the user and builds a JWT whose payload is the `User` object (11.7), header `alg: EdDSA`, signed with the private key.
3. Backend redirects to `https://<docs-host>/login/jwt-callback?redirect=%2Fquickstart#<SIGNED_JWT>` (JWT in the URL fragment/hash; the `redirect` query is optional).
4. Docs verifies the signature and `host`, stores the user data, and sends the visitor to the original page.

Timing: JWT `exp` should be 10 seconds or less (replay protection); session length is the separate `expiresAt` payload field (Unix seconds; hours to weeks; example: two weeks). `host` is required and must exactly equal the serving hostname (blocks cross-site token reuse).

### 11.5 Emails (Enterprise)

Mintlify-hosted reader accounts. Settings: sign-in methods **Email and password** and/or **Sign-in code**; reader emails branding (From name default site name, Reply-to, Logo URL https, Brand color); Allowed domains; Domain rules; optional sending domain.

| Rule | Value |
| - | - |
| Invite link expiry | 7 days; reader status `Invited` until first sign-in, then `Active`; `Removed` after removal (re-invite restores) |
| Sign-in code | 6 digits, valid 10 minutes |
| Sign-in link (allowed-domain readers via "Email me a code") | valid 15 minutes |
| Password reset link | valid 1 hour, single use |
| Password policy | minimum 12 characters; 10 failed attempts lock the account 15 minutes |
| Session | 7 days, or until the reader's `Access until` date if earlier |
| Anti-enumeration | same "Check your email" message for unknown emails; email only sent if the domain is in Allowed domains |
| Allowed domains | one per line; `acme.com` matches `x@acme.com`; `*.acme.com` matches subdomains but not the apex; public mail domains (for example `gmail.com`), public suffixes (for example `co.uk`) and shared mail domains (for example `onmicrosoft.com`) are rejected; removing a domain locks out readers who joined through it (invited readers keep access) |
| Domain rules | line format `<domain> <group> [<group>...]` (space separated), same wildcard semantics; only adds groups |
| Groups on reader | re-inviting replaces the reader's groups (empty field removes all); CSV import updates groups without emails or restoring removed readers |
| CSV import | columns `email` (required), `groups` (separate with `;` or `|`), `access_until` (date such as `2026-12-31`); header row optional; no invite emails sent |
| API | "Invite readers" and "Remove readers" endpoints with an admin API key |
| Sending domain | default sender `notifications@mintlify.com`; custom: sender name plus domain, DKIM TXT and SPF MX/TXT records on the `send` subdomain, then **Verify**; one domain per site, one site per domain; unverified falls back to default |

### 11.6 Public and partial pages, groups

| Rule | Behaviour |
| - | - |
| Public page | frontmatter `public: true` |
| Public group | `"public": true` on a group object in `docs.json` navigation |
| Restrict by group | frontmatter `groups: ["admin"]`; user needs at least one listed group; otherwise a 404 is returned |
| No `groups` | any authenticated user |
| `public: true` and no `groups` | everyone |
| Partial authentication | any mix of public and protected pages |
| Share by link (Pro+; off by default; owners/admins enable "Single-page sharing") | link grants read of one page without sign-in |
| Visibility component | `<Visibility for="signed-in">` or group-scoped; content is sent only to matching readers |
| Standalone personalization | identifies visitors while pages stay public; groups then affect visibility but do not block direct URLs; works under custom subpaths |

### 11.7 User data shape (OAuth info response, JWT payload, personalization)

```ts
type User = {
  host?: string;            // required for JWT; exact docs hostname
  sub?: string;             // stable opaque id; reported as user_id in MCP analytics; must be a string
  expiresAt?: number;       // session expiry, Unix seconds (distinct from JWT exp)
  groups?: string[];
  content?: Record<string, any>;   // exposed to MDX as variable `user`
  apiPlaygroundInputs?: {
    server?: Record<string, string>;
    header?: Record<string, unknown>;
    query?: Record<string, unknown>;
    cookie?: Record<string, unknown>;
    path?: Record<string, unknown>;
  };
};
```
After `expiresAt`, stored user data expires and the visitor re-authenticates. `apiPlaygroundInputs` prefill only fields matching the endpoint's security scheme; user edits persist in browser local storage. Sessions created before `sub` was added do not carry it (re-login needed).

### 11.8 Feature availability when authentication is on

| Feature | Fully authenticated | Partially authenticated |
| - | - | - |
| `llms.txt` | behind auth | public, public pages only |
| `llms-full.txt` | not generated | public, public pages only |
| MCP server | requires auth to connect | public pages anonymous; protected with auth |
| Markdown export, search, assistant | work, respect groups | work, respect groups |
| PDF export | works; includes all groups' pages | same |
| `skill.md` | only skills marked `public: true` for anonymous users; signed-in see their groups' skills | same |
| Sitemap | unavailable (redirects to login; empty for authenticated) | public, public pages only |
| `robots.txt` | behind auth | public |
| Rollbacks | unsupported | unsupported |

Encryption at rest (hosted): pages, snippets, editor drafts/history, comments, DB rows are encrypted with a per-site key; page titles, navigation, API reference/OpenAPI files, PDFs and media are not. Self-hosted authenticated content needs an AWS KMS key to sign reader sessions.

## 12. Static export (`mint export`)

Input: whole site via the CLI (needs Node 22.20+, internet for asset bundling). Output: zip (default `export.zip`) of pre-rendered pages for offline viewing; no account needed to view, only Node.

| File | Purpose |
| - | - |
| HTML pages | one pre-rendered page per navigation page; page at `/<path>` is `<path>/index.html` |
| `_mintlify/assets/` | CSS, JS, static assets |
| `_mintlify/export-assets/` | icons, fonts, other assets downloaded from external hosts |
| `_mintlify/search-index.json` | offline search index |
| `llms.txt` | index of exported pages |
| `README.md` | viewing and hosting instructions |
| `serve.js` | zero-dependency Node HTTP server (default `http://localhost:3000`; with a base path serves under it and redirects `/` to it) |
| `Start Docs.command` | macOS launcher |
| `Start Docs.bat` | Windows launcher |

Hosting rules for your own server (default client): serve the unzipped folder statically from domain root (or under the exported base path, applying rules to the remainder of the path); `<path>/index.html` for `/<path>`; `Cache-Control: public, max-age=31536000, immutable` for `_mintlify/assets/*` and `_mintlify/export-assets/*`; `Cache-Control: no-cache` for pages. `--classic` archives use different rules listed in their README.

Bundled for offline use: icons referenced by name (Font Awesome, Lucide), code-block language icons, language-selector flags, Google and externally hosted fonts, LaTeX stylesheets and fonts, files referenced from bundled stylesheets. Downloads only from public hosts; a failed download prints `could not bundle <url>` and the page falls back to the original host.

Offline search: index built at export time; same rules as live search (skips `noindex: true` / `searchable: false` pages); results limited to the reader's current language and version.

Unavailable or different offline: assistant; analytics and other `docs.json` integrations; images/files referenced by external URL (not bundled); hidden pages (not in navigation); authentication (archive is unauthenticated; `--groups` only decides which restricted pages are baked in); updates (a new zip must be regenerated and redistributed).

## 13. Self-hosting (Enterprise in Mintlify; scoped engagement)

Models: static export; bring your own cloud (operated by Mintlify in the customer's AWS/Azure/GCP); self-managed on Kubernetes via Helm chart (Helm 3.8+); managed on-premises. Platforms: AWS (CDK or Terraform to EKS plus Helm), EKS, AKS, GKE, OKE, OpenShift (standard Ingress, not Routes), any Kubernetes.

Architecture and hostnames (under the customer domain): `server.`, `dashboard.`, `client.`, `*.client.` (each docs site at `<subdomain>.client.<domain>`), `assets.`.

| Component | Role |
| - | - |
| Docs client | serves each site |
| Dashboard | admin app |
| Server | API, sign-in, uploaded assets |
| Workers | build, publish, index; Git host webhooks must reach the server; build worker requests 14 GiB |
| MongoDB (replica set) | orgs, sites, users, content |
| PostgreSQL 16 | databases `specs`, `usage`, `chat`, `audit`, plus search index |
| Valkey or Redis | queues, cache, rate limiting |
| Object storage | 13 private S3-compatible buckets |
| Optional | OIDC IdP (dashboard SSO; SAML is cloud-only), Amazon Bedrock (AI), ClickHouse (analytics), AWS KMS key (reader sessions for authenticated content) |

Differences from cloud: no email at all (add people and set passwords from the release control plane); no global edge/CDN/bot protection (bring own CDN and WAF; optional in-cluster page cache); custom domains partial (extra hostnames in Helm values; served from host root so a site with a base path such as `/docs` cannot use one); AI features off by default and Bedrock-only; `skill.md` custom only (no auto generation); integrations limited to Slack, Google Drive/Docs; npm packages not installed in builds (use snippets); static export and translations/page narration are listed as cloud-side; GitHub via an app you own, GHES, GitLab incl. self-managed; if authenticated content is on, every site in the deployment must require sign-in; updates via versioned chart releases (`helm upgrade`/`helm rollback`; rollback does not roll back data), optional release control plane with signed feed and policies manual / approval / automatic in a maintenance window. Air-gapped: possible with self-managed GitLab, S3-compatible store and mirrored registry; AWS-dependent features unavailable.

Custom developer portals (Enterprise, self-hosted only): a bespoke front end built by Mintlify on top of the self-hosted platform, using platform content, search and personalization plus customer APIs for applications, subscriptions and support, and the customer IdP; not a self-serve feature.

EU region: separate platform at `app.eu.mintlify.com`; addresses `<subdomain>.eu.mintlify.site`, `cname.eu.mintlify.builders`, `https://mcp.eu.mintlify.com`, `https://api.eu.mintlify.com`; no analytics, translations, autopilot, GitLab/Bitbucket/Azure sync, PDF export.

## 14. Gaps (source silent or ambiguous)

- Publish status enum beyond `Partially failed`; build queue/timeout/concurrency limits; exact preview URL host pattern.
- GitHub App webhook endpoint and event list for the cloud app (only GHES list is given); webhook signature verification beyond the GitLab secret token and GHES webhook secret.
- Password-auth cookie name, hashing and lifetime; OAuth Redirect URL path, `state`/PKCE use, ID token validation details; JWT key format (only that EdDSA is used, PKCS8 in the sample) and exact claim validation order; session cookie name and storage.
- Contradiction-adjacent: preview auth statements (Dashboard login is the forced default when the site requires auth) versus rollbacks and subpaths both being unsupported on authenticated sites; treat authenticated sites as always served at domain root with no rollbacks.
- The self-host page lists "Static export" as unchecked-by-note ("generate from Mintlify Cloud") while the model table lists it as a deployment option; static export is generated by the CLI/cloud, not by the self-hosted platform.
- CI check levels for Vale suggestions vs errors mapping, and failure conditions for the broken-links check, are only described as "errors or suggestions".
