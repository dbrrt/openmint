# Feature Specification: Projects and Site Serving (D02)

**Feature Branch**: `002-projects-serving` (no git branch created; no git extension installed)

**Created**: 2026-12-20

**Status**: Draft

**Input**: User description: "Let a signed-in user create a project from a local path or Git URL, build it with the existing pipeline into a versioned artifact, and serve the live artifact at the project's address with redirects, the 404 page and Markdown variants."

## Parity Scope *(mandatory)*

**Roadmap entry**: D02 Projects and site serving (`references/spec-roadmap.md`)

**References read**: `references/dashboard-ui.md` sections 4, 5, 6, 7; `references/deploy.md` sections 1, 3, 4; `references/ai-search-seo.md` section 1.6; `.specify/memory/constitution.md` principles III, IV, V

**Surface area**: dashboard, deploy

**Tier**: required for the public site address shape and for serving the same files `openmint build` writes; OpenMint-specific for project creation from a local path (no hosted equivalent)

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Create a project and publish its first build (Priority: P1)

A signed-in owner opens the dashboard, creates a project from a local docs path or a Git URL, and the server builds that project with the same pipeline as `openmint build`. When the build succeeds, the site is live.

**Why this priority**: Without a project and a successful build there is nothing to serve.

**Independent Test**: Sign in, create a project from the sample `docs/` directory, and confirm a live artifact exists whose files match `openmint build` of that directory.

**Acceptance Scenarios**:

1. **Given** a signed-in owner and no projects, **When** they open Publishes, **Then** they can start **New project**.
2. **Given** the new-project form, **When** they submit a name, a site address slug, and a local path that contains `docs.json`, **Then** the project is created and a build starts.
3. **Given** a Git URL instead of a local path, **When** they submit the form with a deployment branch, **Then** the server fetches that branch and builds it.
4. **Given** a successful first build, **When** a reader opens the project address, **Then** the home page of the built site is served.
5. **Given** a path with no `docs.json`, **When** the form is submitted, **Then** no project is created and the form names the problem.

---

### User Story 2 - Serve the live artifact (Priority: P1)

A reader opens the project's address and receives the same files `openmint build` would write: pages, assets, `llms.txt`, `robots.txt`, redirect documents, and the custom 404 page. A request for a missing page receives the 404 page. A request for a `.md` URL receives the Markdown file when the artifact contains it.

**Why this priority**: Serving the build is the point of creating a project.

**Independent Test**: Build the sample site with `openmint build`, publish the same sources through the dashboard, and compare every served file with the build output byte for byte.

**Acceptance Scenarios**:

1. **Given** a live build, **When** a reader requests `/sites/<slug>/` and a nested page, **Then** the response body equals the corresponding file from `openmint build`.
2. **Given** a redirect in `docs.json`, **When** a reader requests the redirect source under the project address, **Then** the redirect document from the build is served.
3. **Given** an unknown path under the project address, **When** a reader requests it, **Then** the build's `404.html` is served with status 404.
4. **Given** a `.md` file in the artifact, **When** a reader requests that URL, **Then** it is served as Markdown.
5. **Given** no live build yet, **When** a reader opens the project address, **Then** they see that the site is not published.

---

### User Story 3 - Keep the previous site live when a build fails (Priority: P2)

The owner triggers another build. If that build fails, readers continue to see the previous successful site.

**Why this priority**: A bad build must not take a published site down.

**Independent Test**: Publish a good build, then point the project at sources that fail to build, and confirm the previous pages are still served.

**Acceptance Scenarios**:

1. **Given** a live successful build, **When** a later build fails, **Then** the live address still serves the previous artifact.
2. **Given** a failed build, **When** the owner opens the project, **Then** the failure is visible and the previous site remains live.

---

### Edge Cases

- The local path is outside what the operator allows, is missing, or is not a directory: the form rejects it.
- The Git URL cannot be fetched, or `git` is not available: the build fails and any previous live artifact stays live.
- Two builds of the same project are requested at once: the second waits; only one build runs at a time for that project.
- The slug is already used, empty, or contains characters other than lowercase letters, digits and hyphens: the form rejects it.
- A request tries to escape the artifact directory with `..`: it is refused.
- The content directory is set: `docs.json` is read from that subdirectory.
- `openmint build` and `openmint dev` continue to work with no dashboard running.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A signed-in user MUST be able to create a project with a name, a site address slug, and either a local path or a Git URL.
- **FR-002**: The slug MUST be unique on the instance and MUST contain only lowercase letters, digits and hyphens.
- **FR-003**: A local path MUST resolve to a directory that contains `docs.json`, or `docs/docs.json`, using the same discovery rule as `openmint build`.
- **FR-004**: A Git URL MUST be fetched at the configured deployment branch, default `main`, into the data directory before the build.
- **FR-005**: An optional content directory MUST select the subdirectory that holds `docs.json`.
- **FR-006**: Creating a project MUST start a build that runs the existing `openmint build` pipeline and writes a versioned artifact under the data directory.
- **FR-007**: A successful build MUST become the live artifact. A failed build MUST leave the previous live artifact unchanged.
- **FR-008**: The live site MUST be served at `/sites/<slug>/` on the dashboard origin when no base domain is configured.
- **FR-009**: Every file served from a live artifact MUST equal the corresponding file written by `openmint build` of the same sources.
- **FR-010**: The server MUST serve the artifact's redirect documents, `404.html` for unknown paths, and any `.md` files the artifact contains.
- **FR-011**: Site requests MUST NOT require a dashboard session.
- **FR-012**: At most one build MUST run at a time for a given project; a later request MUST wait.
- **FR-013**: Project records and the live pointer MUST survive a server restart.
- **FR-014**: The dashboard MUST offer **New project** from the organization switcher and from Publishes when no project exists.
- **FR-015**: `openmint build` and `openmint dev` MUST stay complete with no dashboard running.
- **FR-016**: Paths in site requests MUST stay inside the live artifact directory.

### Parity Contract *(mandatory unless Tier is OpenMint-specific)*

| ID | Identifier or rule | Kind | Type / accepted values | Default | Required behaviour | Source | Verified by |
|----|--------------------|------|------------------------|---------|--------------------|--------|-------------|
| PC-001 | Site address `<base-url>/sites/<project>/` | path | route | used when no base domain | live site is served under this prefix | `dashboard-ui.md` 4 | request test |
| PC-002 | Deployment branch | setting | branch name | `main` | Git fetch uses this branch | `deploy.md` 1, 2 | create-project test |
| PC-003 | Content directory | setting | relative path, no trailing slash | docs root | `docs.json` is read from this subdirectory | `deploy.md` 3.2 | build test |
| PC-004 | Successful build becomes the served build | behaviour | n/a | n/a | live pointer flips only after a successful build | `deploy.md` 1, 4 | failed-build test |
| PC-005 | Redirect documents | behaviour | n/a | n/a | redirect sources serve the build's redirect file | `deploy.md` 1 | request test |
| PC-006 | Custom 404 | behaviour | n/a | n/a | unknown path serves `404.html` with status 404 | `deploy.md` 1 | request test |
| PC-007 | `<page>.md` | path | Markdown file | n/a | served when the artifact contains that file | `ai-search-seo.md` 1.6 | request test |
| PC-008 | Build output identity | behaviour | n/a | n/a | served bytes equal `openmint build` output | roadmap D02 check | byte comparison |

### Deviations from Mintlify *(mandatory, write "None" if there are none)*

| ID | What differs | Mintlify behaviour | OpenMint behaviour | Reason |
|----|--------------|--------------------|--------------------|--------|
| DV-001 | Default site host | `<project>.mintlify.site` | `/sites/<slug>/` on the instance origin | self-hosting: no wildcard DNS assumed |
| DV-002 | Project source | Git provider connection | local path or Git URL | self-hosting; provider apps arrive in D04 |
| DV-003 | Markdown generation | platform emits `<page>.md` | served only when the artifact already contains the file | deferred: A10 generates Markdown variants |
| DV-004 | Redirect response | hosted edge may answer with an HTTP redirect | the static redirect document from `openmint build` is served | static first: served bytes match the build |
| DV-005 | Publishes overview | project card, table, logs | a short project status and the create form | deferred: D03 |

### Key Entities

- **Project**: name, slug, source kind (`local` or `git`), local path or Git URL, deployment branch, content directory, live deployment id.
- **Deployment**: id, project, status (`succeeded` or `failed`), artifact path, created time, error message.
- **Live pointer**: the deployment currently served for a project.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A signed-in owner can create a project from the sample docs and open the live home page in under 2 minutes.
- **SC-002**: 100% of files in a successful artifact match `openmint build` of the same sources byte for byte.
- **SC-003**: After a failed rebuild, 100% of previously live pages still return the previous bytes.
- **SC-004**: Every one of the 8 Parity Contract rows passes its check, and required coverage reported by the parity check does not drop.
- **SC-005**: After a server restart, the live site and the project record are unchanged.

## Assumptions

- One organization; any signed-in user may create a project until roles arrive in D05.
- No base domain is configured in this release, so every site uses `/sites/<slug>/`.
- Git fetch uses the `git` program on the operator's machine.
- The Publishes overview layout is D03; this release only needs project creation, build status, and site serving.
- Markdown files are served if present; generating them is A10.
- The storage engine stays the JSON files chosen in D01, extended with `projects.json`. Relational storage remains deferred until queries need it.
