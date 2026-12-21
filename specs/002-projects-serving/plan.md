# Implementation Plan: Projects and Site Serving (D02)

**Branch**: `002-projects-serving` (spec directory only; no git branch) | **Date**: 2026-12-20 | **Spec**: [spec.md](./spec.md)

## Summary

Add project creation from a local path or Git URL, build each project with the existing pipeline into `<data>/builds/<slug>/<deployment-id>/`, flip a live pointer only after success, and serve the live artifact at `/sites/<slug>/`. State stays in JSON (`projects.json`). `openmint build` does not change.

## Technical Context

**Language/Version**: Zig 0.16

**Primary Dependencies**: Zig standard library, plus the operator's `git` for Git URLs

**Storage**: `projects.json` beside the D01 files; artifacts under `builds/`

**Testing**: `zig build test`; byte comparison against `openmint build`

**Target Platform**: Linux, macOS, Windows

**Project Type**: CLI plus static site generator plus `openmint serve`

**Performance Goals**: sample site build and first serve in under 2 minutes

**Constraints**: static output unchanged; no telemetry

**Scale/Scope**: 8 Parity Contract rows; one create form; public site serving

## Constitution Check

| Gate | Pass? | Evidence |
|------|-------|----------|
| I. Parity | Pass | PC-001 to PC-008 mapped below; deviations DV-001 to DV-005 |
| II. Clean room | Pass | no Mintlify code or assets |
| III. Self-hosted | Pass | local path and Git URL only; no vendor API |
| IV. Static first | Pass | artifacts are the output of `pipeline.build` / `pipeline.emit` |
| V. Tested | Pass | byte comparison, failed-build, and route tests |
| VI. Themes are data | Pass | not applicable |
| VII. Accessible | Pass | create form works without JavaScript |

## Parity Design

| Contract rows | Where | Output | Test |
|---------------|-------|--------|------|
| PC-001, PC-005, PC-006, PC-007 | `src/dashboard/sites.zig` | `/sites/<slug>/` file responses | request tests |
| PC-002, PC-003, PC-004, PC-008 | `src/dashboard/projects.zig` | artifact directory and live pointer | build and byte-compare tests |

## Project Structure

```text
src/dashboard/
├── projects.zig   # project records, Git fetch, build, live pointer
└── sites.zig      # public /sites/<slug>/ serving
```

`store.zig` gains project load/save. `routes.zig` dispatches site requests before the dashboard session check and adds the create form. `shell.zig` enables **New project**.

## Complexity Tracking

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| JSON store kept instead of a database file | D02 still has a handful of records and file artifacts | SQLite adds a C dependency before queries need it |
| Depends on the `git` program | Git URLs must be fetched | writing a Git client is out of scope |
