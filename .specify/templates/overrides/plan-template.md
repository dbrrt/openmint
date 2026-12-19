# Implementation Plan: [FEATURE]

**Branch**: `[###-feature-name]` | **Date**: [DATE] | **Spec**: [spec.md](./spec.md)

**Note**: This template is filled in by the `/speckit-plan` command; its definition describes the execution workflow.

## Summary

[Extract from feature spec: primary requirement + technical approach from research]

## Technical Context

<!--
  Repository defaults are pre-filled. Keep them unless this feature has a
  reason to differ, and state the reason in Complexity Tracking.
-->

**Language/Version**: Zig 0.16 (see `build.zig.zon`)

**Primary Dependencies**: Zig standard library only. [Name any new dependency and why the standard library is not enough, or write "none"]

**Storage**: [static generator: files in the output directory | server features: SQLite file plus artifact directory under the data directory | N/A]

**Testing**: `zig build test` (unit tests beside the code, fixture sites and golden output for parity rows); `scripts/parity_check.py` from the `mintlify-parity` skill for identifier coverage

**Target Platform**: Linux, macOS and Windows as a single static binary; generated sites run in current evergreen browsers with no build step

**Project Type**: CLI plus static site generator; `openmint serve` adds the self-hosted server

**Performance Goals**: [e.g. full build of a 500-page site in under 2 s; dev rebuild under 200 ms; or NEEDS CLARIFICATION]

**Constraints**: static output must work from any file host with no server; no network access at build time unless the feature is about fetching; no telemetry

**Scale/Scope**: [number of Parity Contract rows covered; pages/screens touched]

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

<!--
  Answer every gate from `.specify/memory/constitution.md`. A "no" needs an
  entry in Complexity Tracking or a Deviation in the spec, otherwise the plan
  does not pass.
-->

| Gate (constitution principle) | Pass? | Evidence |
|-------------------------------|-------|----------|
| I. Parity: every Parity Contract row in the spec is mapped in "Parity Design" below, and no behaviour is planned that the references do not support | | |
| I. Parity: every planned difference from Mintlify is listed under Deviations in the spec | | |
| II. Clean room: nothing is copied from Mintlify's code, stylesheets, bundles, fonts or artwork; only public identifiers, documented behaviour and measured layout values are used | | |
| III. Self-hosted: the feature works with no account at, or request to, any vendor service; no telemetry | | |
| IV. Static first: the output of `openmint build` stays complete and correct without the server; server behaviour is additive | | |
| V. Tested: each Parity Contract row has a named fixture or test; `zig build test` and the parity check are part of the tasks | | |
| VI. Themes are data: no theme-specific markup; public `data-*` hooks and CSS variables keep their names | | |
| VII. Accessible and fast: keyboard operation, visible focus, reduced-motion and contrast are covered for new interface elements; no new blocking script | | |

## Parity Design

<!--
  The bridge from the spec's Parity Contract to code. Phase 0 research for this
  project is mostly reading: the reference sections named in the spec, then the
  upstream text (scripts/upstream_page.py) for anything they leave open.
-->

### Contract mapping

| Contract rows | Where it is implemented | Emitted markup / output (hooks, attributes, files) | Fixture or test |
|---------------|-------------------------|-----------------------------------------------------|-----------------|
| [PC-001 to PC-006] | [e.g. `src/markdown.zig` Tabs handler] | [e.g. `data-component-item="tabs"`, `tabs-list`, `tabs-tab`, `tabs-panel`] | [e.g. `tests/fixtures/tabs/` + golden HTML] |

### Open questions resolved

| Question the references left open | Evidence consulted | Decision | Recorded as |
|-----------------------------------|--------------------|----------|-------------|
| [e.g. tab id format for deep links] | [upstream page path, live reference site observation] | [choice] | [Assumption in spec / Deviation DV-00x] |

### Inventory updates

[List identifiers this feature adds that are not yet in the skill's `assets/surface.json`, or write "none". New public identifiers found upstream must be added there and to the matching reference file in the same change.]


## Project Structure

### Documentation (this feature)

```text
specs/[###-feature]/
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
└── [new files for this feature]

tests/
└── fixtures/[feature]/   # small sites and expected output for Parity Contract rows

docs/                      # sample site used for manual checks
```

**Structure Decision**: [Document the selected structure and reference the real
directories captured above]

## Complexity Tracking

> **Fill ONLY if Constitution Check has violations that must be justified**

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| [e.g. new dependency] | [current need] | [why the standard library is not enough] |
| [e.g. client-side framework in the dashboard] | [specific problem] | [why server-rendered HTML with small scripts is not enough] |
