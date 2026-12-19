# Feature Specification: Dashboard Server (D01)

**Feature Branch**: `001-dashboard-server` (no git branch created; no git extension installed)

**Created**: 2026-12-19

**Status**: Draft

**Input**: User description: "the dashboard server (D01)"

<!--
  OPENMINT PARITY RULES FOR THIS SPEC (project override of the core template)
  Names that authors or readers can see or type are REQUIREMENTS: write them verbatim.
  Anything that will knowingly differ from Mintlify goes in Deviations.
-->

## Parity Scope *(mandatory)*

**Roadmap entry**: D01 Instance bootstrap and sign-in (`references/spec-roadmap.md`)

**References read**: `references/dashboard-ui.md` sections 1, 3, 4, 5, 6, 8; `references/dashboard.md` sections 1.1, 1.2, 2; `.specify/memory/constitution.md` principles III, IV, VII

**Surface area**: dashboard

**Tier**: required for the shell, routes and navigation names (public product surface); OpenMint-specific for first-run setup, local accounts and the data directory (no upstream equivalent because the hosted product is not self-hosted)

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Start the server and create the owner account (Priority: P1)

An operator runs `openmint serve` with a data directory for the first time. When they open the dashboard address in a browser, it asks them to set up the instance: the owner's name, email and password, and the organization name. After submitting, they are signed in and see the dashboard.

**Why this priority**: Nothing else works until an instance exists and someone can enter it. This alone is a usable MVP: a running, claimed dashboard.

**Independent Test**: Start the server on an empty data directory, open it in a browser, complete setup, and land on the Publishes page signed in.

**Acceptance Scenarios**:

1. **Given** an empty data directory, **When** the operator opens the dashboard, **Then** they see only the first-run setup form and no other dashboard page is reachable.
2. **Given** the setup form, **When** the operator submits a valid name, email, password and organization name, **Then** the owner account and organization are created and the operator is signed in.
3. **Given** setup is complete, **When** anyone opens the setup address again, **Then** it is no longer available and they are sent to sign-in.
4. **Given** a password shorter than 8 characters or an invalid email, **When** the form is submitted, **Then** nothing is created and the form names the field to fix.

---

### User Story 2 - Sign in and out (Priority: P1)

A returning user opens the dashboard, is asked to sign in with email and password, and after signing in reaches the page they asked for. They can sign out from the profile menu; signing out ends the session everywhere on that browser.

**Why this priority**: Without protection the dashboard would be open to anyone who can reach the port.

**Independent Test**: With a claimed instance, request any dashboard page while signed out and confirm sign-in is required; sign in, reach the page, sign out, and confirm access is gone.

**Acceptance Scenarios**:

1. **Given** a signed-out visitor, **When** they request any dashboard page, **Then** they see the sign-in page and, after signing in, arrive at the page they originally requested.
2. **Given** wrong credentials, **When** sign-in is submitted, **Then** a single generic error appears that does not reveal whether the email exists.
3. **Given** repeated failed sign-ins for one email, **When** the limit is exceeded, **Then** further attempts are refused for a cooling-off period.
4. **Given** a signed-in user idle past the session lifetime, **When** they next act, **Then** they are asked to sign in again.
5. **Given** a signed-in user, **When** they choose sign out in the profile menu, **Then** the session ends and the sign-in page is shown.

---

### User Story 3 - Navigate the dashboard shell (Priority: P2)

A signed-in user sees the dashboard frame: a narrow icon rail on the left with the organization/project switcher on top, one icon per area, and search, inbox, help and profile at the bottom; a section sidebar showing the current area's sub-pages; and a main area with a header row (sidebar toggle and breadcrumb) and a centred content column. Each area opens at its documented address and shows a clear empty state saying it is not set up yet.

**Why this priority**: It fixes the layout, route names and navigation that every later dashboard feature plugs into, and it is what the user's reference screenshot shows.

**Independent Test**: Sign in, click each rail icon and sidebar row, and confirm the address, section title, breadcrumb and highlighted rows match the route table below.

**Acceptance Scenarios**:

1. **Given** a signed-in user, **When** the dashboard opens, **Then** it lands on Publishes with its Overview row highlighted and the breadcrumb reading `Publishes > Overview`.
2. **Given** the rail, **When** the user selects Editor, Analytics or Settings, **Then** the address, section sidebar title and breadcrumb change to that area and its icon is marked current.
3. **Given** the sidebar toggle in the header, **When** it is used, **Then** the section sidebar collapses and expands, and the choice is remembered on the next visit.
4. **Given** a narrow window, **When** the dashboard is shown, **Then** the rail and sidebar adapt (sidebar becomes a drawer) and no content is cut off.
5. **Given** an area with no feature built yet, **When** it opens, **Then** the main column shows a short empty-state message and nothing broken or blank.
6. **Given** the profile menu, **When** opened, **Then** it offers account settings and sign out.

---

### User Story 4 - Run the sample stack with one command (Priority: P3)

A developer runs `process-compose up` and gets the sample site and the dashboard together; the dashboard process starts and reports ready, using a fresh data directory under `.openmint/data`.

**Why this priority**: It is how the project owner wants to try everything locally; it connects the existing `process-compose.yaml` to the real server.

**Independent Test**: Enable the dashboard process, run the stack from a clean checkout, and see both the site and the dashboard setup page respond.

**Acceptance Scenarios**:

1. **Given** the repository's stack file, **When** the dashboard process is enabled and the stack started, **Then** the dashboard reports ready and shows first-run setup on its port.
2. **Given** the dashboard process is restarted, **When** it comes back, **Then** the existing account and sessions still work.

---

### Edge Cases

- The data directory does not exist: it is created. It exists but is not writable, or is a file: the server stops with a message naming the path.
- The configured port is already in use: the server stops with a message naming the port instead of a stack trace.
- Two browsers submit first-run setup at the same moment: exactly one succeeds; the other is told the instance is already set up.
- The data directory is corrupted or from a newer version: the server refuses to start and says so, without modifying it.
- A request for an unknown address inside the dashboard shows a not-found page within the shell (signed in) or sign-in (signed out).
- Cookies are disabled: sign-in fails with a message explaining that cookies are required.
- Forms submitted from another site are rejected.
- The password is very long or contains unusual characters: accepted up to a generous limit; never shown in logs.
- The server is stopped abruptly: on restart no partial account or half-finished setup remains.
- The page is used without JavaScript: setup, sign-in and sign-out still work; only enhancements (sidebar toggle memory) are lost.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The system MUST provide a command `openmint serve` with flags `--data <directory>` (default `.openmint/data`) and `--port <number>` (default 4100) that starts the dashboard server and prints the address it listens on.
- **FR-002**: The server MUST listen on the loopback address by default and only listen on other addresses when the operator gives an explicit `--host` value.
- **FR-003**: The server MUST keep all of its state in the data directory, create the directory when missing, and survive restarts without losing accounts, organization or sessions.
- **FR-004**: On an instance with no owner, every dashboard address MUST lead to first-run setup, which collects owner name, email, password and organization name and creates exactly one owner and one organization.
- **FR-005**: After setup completes, first-run setup MUST become permanently unavailable.
- **FR-006**: Passwords MUST be at least 8 characters, MUST be stored only as a salted slow hash, and MUST never appear in logs, pages or error messages.
- **FR-007**: All dashboard pages other than setup, sign-in and static assets MUST require a valid session; unauthenticated requests MUST go to sign-in and return to the requested page afterwards.
- **FR-008**: Sessions MUST expire after 14 days of inactivity, be revocable by sign-out, and use a cookie that scripts cannot read and that is only sent to the dashboard's own site.
- **FR-009**: Sign-in failures MUST show one generic message and MUST be rate limited per email and per client address.
- **FR-010**: State-changing requests MUST be protected against cross-site submission.
- **FR-011**: The dashboard shell MUST consist of: an icon rail (organization/project switcher on top; Home, Editor, Autopilot, Assistant, Analytics, then a divider, then MCP and Settings; at the bottom Search, Inbox, Get help, profile menu), a section sidebar titled with the current area, and a main area with a header row (sidebar toggle, breadcrumb) and a centred content column about 1024px wide.
- **FR-012**: The rail entries Autopilot, Assistant and MCP MUST be hidden until an operator-configured provider enables them; the switcher, Search, Inbox and Get help MUST be present and open a small placeholder panel stating what they will do.
- **FR-013**: The dashboard MUST serve these addresses, each rendering its area's section sidebar, breadcrumb and an empty state: `/publishes` (sub-page Overview), `/publishes/previews`, `/editor`, `/analytics`, `/settings/account`, `/settings/personal/notifications`, `/settings/organization/general`, `/settings/organization/members`, `/settings/organization/api-keys`, `/settings/project/details`, `/settings/project/publishing`, `/settings/project/git-settings`. `/` MUST redirect to `/publishes`.
- **FR-014**: The profile menu MUST show the signed-in user's name and email and offer account settings and sign out.
- **FR-015**: `/settings/account` MUST let the user change their name and password (current password required).
- **FR-016**: The dashboard MUST follow the visual structure in `dashboard-ui.md` section 1: three dark surface steps (rail, sidebar, main), 1px low-contrast borders, 8px card radius, one warm accent reserved for in-progress status; and offer light and dark appearance following the system setting.
- **FR-017**: The dashboard MUST be fully keyboard operable with visible focus, and meet WCAG 2.1 AA contrast in both appearances.
- **FR-018**: Setup, sign-in and sign-out MUST work without JavaScript.
- **FR-019**: The server MUST NOT contact any outside service and MUST NOT send telemetry.
- **FR-020**: Startup problems (port in use, unwritable or incompatible data directory) MUST end with one readable message and a non-zero exit code.
- **FR-021**: The repository stack file MUST start the dashboard process with `openmint serve` and a readiness check, and the process MUST no longer be disabled.
- **FR-022**: The server MUST have no effect on `openmint build` or `openmint dev`; building a site MUST NOT require a running dashboard.

### Parity Contract *(mandatory unless Tier is OpenMint-specific)*

| ID | Identifier or rule | Kind | Type / accepted values | Default | Required behaviour | Source | Verified by |
|----|--------------------|------|------------------------|---------|--------------------|--------|-------------|
| PC-001 | Rail order: switcher; `Home`, `Editor`, `Autopilot`, `Assistant`, `Analytics`; divider; `MCP`, `Settings`; bottom `Search`, `Inbox`, `Get help`, profile | behaviour | fixed list | n/a | order and grouping as listed | `dashboard.md` 1.2, `dashboard-ui.md` 1 | rendered-page test of rail order |
| PC-002 | `/publishes` | path | route | n/a | Publishes area, sub-page `Overview` | `dashboard.md` 1.2 | request test |
| PC-003 | `/publishes/previews` | path | route | n/a | Publishes area, sub-page `Previews` | `dashboard.md` 1.2 | request test |
| PC-004 | `/editor` | path | route | n/a | Editor area | `dashboard.md` 1.2 | request test |
| PC-005 | `/analytics` | path | route | n/a | Analytics area | `dashboard.md` 1.2 | request test |
| PC-006 | `/settings/account` | path | route | n/a | Profile page | `dashboard.md` 1.2 | request test |
| PC-007 | `/settings/personal/notifications` | path | route | n/a | Notifications page | `dashboard.md` 1.2 | request test |
| PC-008 | `/settings/organization/general`, `/members`, `/api-keys` | path | routes | n/a | Organization settings pages | `dashboard.md` 1.2 | request test |
| PC-009 | `/settings/project/details`, `/publishing`, `/git-settings` | path | routes | n/a | Project settings pages | `dashboard.md` 1.2 | request test |
| PC-010 | Home opens Publishes | behaviour | n/a | n/a | `/` and the Home icon go to `/publishes` | `dashboard.md` 1.2 | request test |
| PC-011 | Header: sidebar toggle then breadcrumb `Publishes > Overview` form | behaviour | text | n/a | breadcrumb shows area then sub-page | `dashboard-ui.md` 1 | rendered-page test |
| PC-012 | Content column width | measurement | px | about 1024 | centred column | `dashboard-ui.md` 1 | layout check at 1376px viewport |
| PC-013 | Rail about 56px, sidebar about 280px | measurement | px | 56 / 280 | as stated | `dashboard-ui.md` 1 | layout check |
| PC-014 | Autopilot, Assistant, MCP hidden unless provider configured | behaviour | n/a | hidden | self-hosted mapping | `dashboard-ui.md` 1 | rendered-page test |

### Deviations from Mintlify *(mandatory, write "None" if there are none)*

| ID | What differs | Mintlify behaviour | OpenMint behaviour | Reason |
|----|--------------|--------------------|--------------------|--------|
| DV-001 | Sign-in method | Hosted sign-in with their account system | Local email and password accounts | self-hosting: no vendor identity service |
| DV-002 | Trial/billing banner and plan pages | Banner above the shell; usage page | Not present | self-hosting: no plans |
| DV-003 | Organization switcher contents | Lists the user's organizations, offers New project and Invite members | Shows the single organization; New project and Invite members are visible but disabled with a "coming in a later release" note | deferred: D02 and D05 |
| DV-004 | Settings routes not listed in FR-013 (`/settings/organization/access`, `audit-logs`, `skills`, `streaming`, `usage`, `/settings/project/editor`, `automations`, `export-docs`) | Present | Not served in this release | deferred: later specs; `usage` and `streaming` are hosted-only |
| DV-005 | Dashboard host | Separate hosted application origin | Same server and origin as the instance | self-hosting |

### Key Entities *(include if feature involves data)*

- **Instance**: the self-hosted installation; has a base address, a setup-complete state and a version.
- **User**: a person who can sign in; name, email, password (stored only as a hash), created time.
- **Organization**: the owning group of the instance; name; exactly one owner in this release.
- **Session**: a signed-in browser; belongs to a user; created, last used and expiry times; can be revoked.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A new operator goes from running `openmint serve` on an empty directory to a signed-in dashboard in under 2 minutes.
- **SC-002**: 100% of dashboard addresses return the sign-in page (or setup) with no dashboard content to an unauthenticated visitor.
- **SC-003**: Every one of the 14 Parity Contract rows passes its check, and required coverage reported by the parity check does not drop.
- **SC-004**: Each dashboard page is usable at window widths from 360px to 1920px with no horizontal scrolling of the content column.
- **SC-005**: After a server restart, 100% of existing accounts and active sessions continue to work.
- **SC-006**: Every interactive element on the shell can be reached and operated with the keyboard alone.
- **SC-007**: A side-by-side comparison with the reference screenshot shows the same zones, order and relative sizes of rail, sidebar, header and content column.

## Assumptions

- One organization and one project-less shell in this release: projects arrive with D02, so Publishes shows an empty state, not the project card.
- The single owner is the only user until member invitations (D05); roles are not enforced beyond "signed in".
- Email delivery is not configured; password reset by email is out of scope (an operator can reset via a documented server command in a later release).
- TLS is provided by a fronting proxy; the server speaks plain HTTP and marks cookies secure only when told it is behind HTTPS.
- Search, Inbox, Get help and the switcher are placeholders in this release.
- Light/dark colour values are chosen by OpenMint to meet contrast, informed by the dark layout observed in the reference screenshot; the light appearance of Mintlify's dashboard has not been observed.
- The storage engine and page-rendering approach are decided in the plan (constitution: Technical Constraints).
