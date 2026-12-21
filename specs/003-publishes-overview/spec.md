# Feature Specification: Publishes Overview (D03)

**Feature Branch**: `003-publishes-overview` (no git branch created; no git extension installed)

**Created**: 2026-12-20

**Status**: Draft

**Input**: User description: "Build the Publishes overview: project card with preview thumbnail, status badge, site address and repository link; the publishes table with update, changes, status and time columns and pagination; a manual update button; and a deployment detail view with commit, failed pages, pages skipped from search and the build log."

## Parity Scope *(mandatory)*

**Roadmap entry**: D03 Publishes overview (`references/spec-roadmap.md`)

**References read**: `references/dashboard-ui.md` sections 2 and 7; `references/dashboard.md` section 3; `.specify/memory/constitution.md` principles I, V, VII

**Surface area**: dashboard

**Tier**: required for the observed Publishes overview layout, column names, and status labels that the public docs name

## User Scenarios & Testing *(mandatory)*

### User Story 1 - See the project and its publishes (Priority: P1)

A signed-in owner opens Publishes and sees the project card and the publishes table for the current project.

**Why this priority**: This is the screen the overview exists to show.

**Independent Test**: With one published project, open `/publishes` and confirm the card, **Visit site**, site address, table columns `Update`, `Changes`, `Status`, `Time`, and the **Manual update** button.

**Acceptance Scenarios**:

1. **Given** a published project, **When** the owner opens `/publishes`, **Then** the project card shows the project name, a status badge, **Visit site**, and the site address.
2. **Given** a project with no Git repository, **When** the card is shown, **Then** it offers **Set up Git repository**.
3. **Given** deployment history, **When** the table is shown, **Then** each row has `Update`, `Changes`, `Status`, `Time`, and a control that opens the detail.
4. **Given** more than 10 publishes, **When** the table is shown, **Then** it pages the rows and says how many items are shown.
5. **Given** no project yet, **When** Publishes opens, **Then** the owner can still start **New project**.

---

### User Story 2 - Trigger a manual update and watch it (Priority: P1)

The owner clicks **Manual update**. A new publish appears as **Updating**, and the build log grows while the build runs.

**Why this priority**: Manual update is the documented way to publish when Git does not deploy on its own.

**Independent Test**: Click **Manual update**, open the new deployment, and confirm the log receives lines before the status leaves **Updating**.

**Acceptance Scenarios**:

1. **Given** a project, **When** the owner uses **Manual update**, **Then** a new publish is recorded and the button shows that a build is running.
2. **Given** a running build, **When** the owner opens that publish, **Then** the build log is visible and gains lines until the build finishes.
3. **Given** a finished successful build, **When** the overview reloads, **Then** the status is **Successful** and **Visit site** opens the live site.

---

### User Story 3 - Inspect a deployment (Priority: P2)

The owner opens a publish and sees the commit message, author, failed pages, pages skipped from search, and the build log.

**Why this priority**: The detail view is how a failed or partial publish is diagnosed.

**Independent Test**: Open a failed publish and confirm the error, the failed-page list, and the log are shown.

**Acceptance Scenarios**:

1. **Given** a publish, **When** its detail opens, **Then** it shows the commit message, author, status, and build log.
2. **Given** a build with page errors, **When** the detail opens, **Then** **Details** lists up to 10 failed pages.
3. **Given** pages skipped from search, **When** the detail opens, **Then** **Details** lists up to 10 of those paths.

---

### Edge Cases

- A build is already running: **Manual update** does not start a second build for that project.
- The first build of a new project uses the update text **Creating your site**.
- A failed rebuild leaves the previous live site in place and shows **Failed**.
- Some pages fail and the rest publish: the status is **Partially failed** and the live site is the new build.
- Times are shown as a relative phrase such as **just now** for a publish from the last minute.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: `/publishes` MUST show a project card with the project name, status badge, **Visit site**, last event, site address, and **Set up Git repository** when no repository is connected.
- **FR-002**: **Visit site** MUST be unavailable until a build is live, and MUST open `/sites/<slug>/` after that.
- **FR-003**: The publishes table MUST use the columns `Update`, `Changes`, `Status`, and `Time`.
- **FR-004**: The table MUST paginate and show **Showing N out of M items**.
- **FR-005**: **Manual update** MUST start a build from the project's current source and MUST NOT start a second build while one is running.
- **FR-006**: Status labels MUST be **Updating**, **Successful**, **Partially failed**, and **Failed** for the matching deployment states.
- **FR-007**: Opening a publish MUST show the commit message, author, **Details**, failed pages, pages skipped from search, and the build log.
- **FR-008**: **Details** MUST list at most 10 failed pages and at most 10 pages skipped from search.
- **FR-009**: While a build runs, the deployment log MUST be readable and MUST gain lines before the build finishes.
- **FR-010**: The first publish of a project MUST use the update text **Creating your site**.
- **FR-011**: A failed build MUST leave the previous live deployment unchanged.
- **FR-012**: The overview MUST work without JavaScript; log updates while a build runs MAY use a small script or a refreshing log address.

### Parity Contract *(mandatory unless Tier is OpenMint-specific)*

| ID | Identifier or rule | Kind | Type / accepted values | Default | Required behaviour | Source | Verified by |
|----|--------------------|------|------------------------|---------|--------------------|--------|-------------|
| PC-001 | Project card with name, status badge, **Visit site**, site address | behaviour | n/a | n/a | card is the top of the overview | `dashboard-ui.md` 2 | rendered-page test |
| PC-002 | **Set up Git repository** | label | n/a | shown when no repository | card offers the Git setup link | `dashboard-ui.md` 2 | rendered-page test |
| PC-003 | Columns `Update`, `Changes`, `Status`, `Time` | label | fixed list | n/a | table headers match | `dashboard-ui.md` 2 | rendered-page test |
| PC-004 | **Manual update** | label | n/a | n/a | starts a deployment | `dashboard.md` 3.1 | request test |
| PC-005 | **Creating your site** | label | n/a | first publish | first row uses this update text | `dashboard-ui.md` 2 | rendered-page test |
| PC-006 | **Showing N out of M items** | label | n/a | n/a | footer states the visible count | `dashboard-ui.md` 2 | rendered-page test |
| PC-007 | **Updating** | label | status | n/a | shown while a build runs | `dashboard-ui.md` 7 | rendered-page test |
| PC-008 | **Successful** | label | status | n/a | shown after a successful publish | `dashboard-ui.md` 7 | rendered-page test |
| PC-009 | **Failed** | label | status | n/a | shown when nothing went live | `dashboard-ui.md` 7 | rendered-page test |
| PC-010 | **Partially failed** | label | status | n/a | shown when some pages failed and the rest published | `dashboard.md` 3.2 | build test |
| PC-011 | **Details** lists up to 10 failed pages and up to 10 skipped-from-search paths | behaviour | n/a | n/a | detail view caps both lists at 10 | `dashboard.md` 3.2 | detail test |
| PC-012 | Build log | behaviour | n/a | n/a | detail view shows the log, and the log grows while the build runs | `dashboard.md` 3.1 | log test |

### Deviations from Mintlify *(mandatory, write "None" if there are none)*

| ID | What differs | Mintlify behaviour | OpenMint behaviour | Reason |
|----|--------------|--------------------|--------------------|--------|
| DV-001 | Invite card | shown while the organization has one member | omitted | deferred: D05 |
| DV-002 | **Add custom domain** | link on the project card | omitted | deferred: D07 |
| DV-003 | Roll back, Undo rollback, Promote | actions on successful rows | omitted | deferred: D09 |
| DV-004 | Preview thumbnail | screenshot of the live site | a simple site wireframe | clean-room: no hosted screenshot service |
| DV-005 | Search indexing badge | grey, orange, or red beside the status | omitted until search indexing reports skipped pages | deferred: A09 |
| DV-006 | Successful and Failed labels | exact hosted wording still unverified | **Successful** and **Failed** | upstream ambiguity: `dashboard-ui.md` section 7 marks both labels "to verify" |

### Key Entities

- **Deployment**: gains trigger, update text, commit message, author, status, log, failed pages, and skipped-from-search paths.
- **Project card**: the current project's name, live address, and latest status.

## Success Criteria *(mandatory)*

- **SC-001**: An owner can open Publishes and identify the live site address and latest status in under 10 seconds.
- **SC-002**: Every one of the 12 Parity Contract rows passes its check, and required coverage does not drop.
- **SC-003**: A manual update's log shows at least one line before the build finishes.
- **SC-004**: After a failed manual update, the previously live home page is unchanged.

## Assumptions

- One project is shown on the overview: the first project, until a project switcher exists.
- Pagination shows 10 publishes per page.
- **Successful** and **Failed** are the labels used until the live product is checked.
- Search skipped-page paths are recorded when the build reports them; otherwise the list is empty.
- The invite card, custom domains, and rollback actions stay out of this release.
