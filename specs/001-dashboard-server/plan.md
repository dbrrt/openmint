# Implementation Plan: Dashboard Server (D01)

**Branch**: `001-dashboard-server` (spec directory only; no git branch) | **Date**: 2026-12-19 | **Spec**: [spec.md](./spec.md)

**Note**: This template is filled in by the `/speckit-plan` command; its definition describes the execution workflow.

## Summary

Add `openmint serve`: one process that keeps its state in a data directory, claims the instance through first-run setup, protects every page behind a cookie session, and renders the dashboard shell (icon rail, section sidebar, header with breadcrumb, 12 routes with empty states) as server-rendered HTML with embedded CSS and a little optional script. State for this release is four small records (instance, organization, user, session) in an atomic-write JSON store behind a narrow interface; password hashing and randomness come from the Zig standard library. The `dashboard` entry in `process-compose.yaml` is enabled. `openmint build` and `dev` do not change.

## Technical Context

<!--
  Repository defaults are pre-filled. Keep them unless this feature has a
  reason to differ, and state the reason in Complexity Tracking.
-->

**Language/Version**: Zig 0.16 (see `build.zig.zon`)

**Primary Dependencies**: Zig standard library only (`std.http.Server`, `std.crypto.pwhash.argon2`, `std.crypto.hash.sha2`, `std.Io` randomness). No new dependency.

**Storage**: data directory holding `state.json`, `sessions.json` (each written to a temp file then renamed) and a `LOCK` file; see research.md R1

**Testing**: `zig build test` (unit tests beside the code, fixture sites and golden output for parity rows); `scripts/parity_check.py` from the `mintlify-parity` skill for identifier coverage

**Target Platform**: Linux, macOS and Windows as a single static binary; generated sites run in current evergreen browsers with no build step

**Project Type**: CLI plus static site generator; `openmint serve` adds the self-hosted server

**Performance Goals**: any dashboard page responds in under 100 ms with one user; sign-in (password hash) under 1 s

**Constraints**: static output must work from any file host with no server; no network access at build time unless the feature is about fetching; no telemetry

**Scale/Scope**: 14 Parity Contract rows; setup, sign-in, 12 shell pages; up to a few dozen sessions

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Before research: all pass. After design: all pass, with one item recorded in Complexity Tracking (state engine decision deferred to D02).

<!--
  Answer every gate from `.specify/memory/constitution.md`. A "no" needs an
  entry in Complexity Tracking or a Deviation in the spec, otherwise the plan
  does not pass.
-->

| Gate (constitution principle) | Pass? | Evidence |
|-------------------------------|-------|----------|
| I. Parity: every Parity Contract row in the spec is mapped in "Parity Design" below, and no behaviour is planned that the references do not support | Pass | All 14 PC rows are mapped in Parity Design; nothing beyond `dashboard.md`/`dashboard-ui.md` except the OpenMint-specific setup and local accounts (the spec's tier says so). |
| I. Parity: every planned difference from Mintlify is listed under Deviations in the spec | Pass | DV-001 to DV-005 cover every difference found; the plan adds none. |
| II. Clean room: nothing is copied from Mintlify's code, stylesheets, bundles, fonts or artwork; only public identifiers, documented behaviour and measured layout values are used | Pass | Layout values come from the user's screenshot and public docs; the stylesheet is written fresh; no Mintlify code or assets. |
| III. Self-hosted: the feature works with no account at, or request to, any vendor service; no telemetry | Pass | No outbound requests, no telemetry (FR-019); loopback by default. |
| IV. Static first: the output of `openmint build` stays complete and correct without the server; server behaviour is additive | Pass | `build` and `dev` are untouched; the server is a separate command and separate files (FR-022). |
| V. Tested: each Parity Contract row has a named fixture or test; `zig build test` and the parity check are part of the tasks | Pass | Each PC row has a request or rendered-page test planned; `zig build test` and `parity_check.py` are in the Parity Verification phase. |
| VI. Themes are data: no theme-specific markup; public `data-*` hooks and CSS variables keep their names | Pass | Not applicable to the dashboard: it has its own small stylesheet and does not use the published-site `data-layout-item` hooks. |
| VII. Accessible and fast: keyboard operation, visible focus, reduced-motion and contrast are covered for new interface elements; no new blocking script | Pass | Keyboard, focus, contrast in two appearances and no-JS paths are requirements (FR-017, FR-018) and get tests. |

## Parity Design

<!--
  The bridge from the spec's Parity Contract to code. Phase 0 research for this
  project is mostly reading: the reference sections named in the spec, then the
  upstream text (scripts/upstream_page.py) for anything they leave open.
-->

### Contract mapping

| Contract rows | Where it is implemented | Emitted markup / output (hooks, attributes, files) | Fixture or test |
|---------------|-------------------------|-----------------------------------------------------|-----------------|
| PC-001, PC-011, PC-013, PC-014 | `src/dashboard/shell.zig` (rail, sidebar, header) | rail `<nav aria-label="Areas">` in fixed order; `aria-current="page"` on current items; `<nav aria-label="Breadcrumb">` | `test` blocks assert order, current marker, hidden AI entries |
| PC-002 to PC-010 | `src/dashboard/routes.zig` (route table) | one page per route with section title and empty state | test iterates the table and requests every route through the handler |
| PC-012, PC-013 | `src/dashboard/assets.zig` (embedded CSS) | custom properties `--rail-width: 56px`, `--sidebar-width: 280px`, `--content-width: 1024px` | test asserts the values; manual 1376px check in quickstart.md |

### Open questions resolved

| Question the references left open | Evidence consulted | Decision | Recorded as |
|-----------------------------------|--------------------|----------|-------------|
| Light-mode look of the dashboard | none observed (the screenshot is dark) | OpenMint's own light palette meeting AA contrast | Assumption in spec |
| Sidebar rows for Editor, Analytics and Settings | `dashboard-ui.md` section 8 lists them as unverified | rows follow the route table (see contracts/http-routes.md) | Assumption; verify when someone can sign in |
| Sign-in method | none (hosted only) | local email and password | DV-001 |

### Inventory updates

Add a `dashboard_routes` category to `assets/surface.json` (the 12 paths in FR-013 plus `/`) so `parity_check.py` can track them. `serve` is OpenMint-specific and stays out of `cli_commands`.


## Project Structure

### Documentation (this feature)

```text
###-feature]/
├── plan.md              # This file (/speckit-plan command output)
├── research.md          # Phase 0 output (/speckit-plan command)
├── data-model.md        # Phase 1 output (/speckit-plan command)
├── quickstart.md        # Phase 1 output (/speckit-plan command)
├── contracts/           # Phase 1 output (/speckit-plan command)
└── tasks.md             # Phase 2 output (/speckit-tasks command - NOT created by /speckit-plan)
```

### Source Code (repository root)
<!--
  The repository is one Zig module with flat files under src/. Replace the tree
  with the files this feature touches or adds; keep new files flat unless a
  directory is justified in Structure Decision.
-->

```text
src/
├── main.zig         # CLI entry and command dispatch
├── config.zig       # docs.json parsing and validation
├── document.zig     # page and navigation model
├── markdown.zig     # MDX/Markdown and components to HTML
├── highlight.zig    # code highlighting
├── openapi.zig      # API reference pages
├── style.zig        # stylesheet and client script
├── icons.zig        # icon sets
├── pipeline.zig     # build, search index, llms outputs, redirects, link check
├── server.zig       # dev server
├── cli_serve.zig    # NEW: `serve` command wiring (flags, startup errors)
└── dashboard/       # NEW
    ├── http.zig     # request helpers, cookies, form bodies, responses
    ├── store.zig    # data directory, lock, atomic JSON files
    ├── auth.zig     # password hash, sessions, CSRF token, rate limiter
    ├── routes.zig   # route table and handlers
    ├── shell.zig    # HTML for rail, sidebar, header, empty states
    ├── pages.zig    # setup, sign-in, account pages
    └── assets.zig   # embedded stylesheet and small script

tests/
└── (none: tests are `test` blocks beside the code; the end-to-end smoke steps are in quickstart.md)

docs/                      # sample site used for manual checks
```

**Structure Decision**: a `src/dashboard/` directory is justified because the server adds eight files with one owner; `main.zig` only dispatches `serve` to `cli_serve.zig`. Existing generator files stay flat and untouched except `root.zig` (exports) and `main.zig` (usage text and dispatch).

## Complexity Tracking

> **Fill ONLY if Constitution Check has violations that must be justified**

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| The constitution says the state engine is decided in this plan; D01 decides only a JSON-file store | D01 holds four small records; an embedded SQL engine needs about 9 MB of vendored C source and a C compile step, with no relational data yet | Choosing SQLite now adds that weight before it pays off. `store.zig` is a narrow interface so D02 can swap the engine and import these files. Recommend a PATCH amendment: "engine decided in the first feature that needs relational data" |
| `src/dashboard/` subdirectory against the flat-files layout | eight cohesive files | flat names would clutter `src/` |
