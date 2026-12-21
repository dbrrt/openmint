# Implementation Plan: Publishes Overview (D03)

**Branch**: `003-publishes-overview` | **Date**: 2026-12-20 | **Spec**: [spec.md](./spec.md)

## Summary

Replace the short Publishes list with the observed overview: project card, publishes table, **Manual update**, and a deployment detail view. Builds started from the dashboard run in the background so the overview can show **Updating** and the log can grow while the build runs. D02 tests keep the synchronous build path.

## Technical Context

**Language/Version**: Zig 0.16

**Primary Dependencies**: Zig standard library only

**Storage**: extend `projects.json` deployment records with status, log, and issue lists

**Testing**: `zig build test`

**Target Platform**: Linux, macOS, Windows

**Project Type**: `openmint serve`

**Performance Goals**: overview renders in under 100 ms after a build has finished

**Constraints**: static site output unchanged

**Scale/Scope**: 12 Parity Contract rows

## Constitution Check

| Gate | Pass? | Evidence |
|------|-------|----------|
| I. Parity | Pass | PC-001 to PC-012 mapped; deviations DV-001 to DV-006 |
| II. Clean room | Pass | wireframe and stylesheet written fresh |
| III. Self-hosted | Pass | no outside service |
| IV. Static first | Pass | build pipeline unchanged except reading its diagnostics |
| V. Tested | Pass | rendered-page, detail, and log tests |
| VI. Themes are data | Pass | not applicable |
| VII. Accessible | Pass | table and detail work without JavaScript; log polling is optional |

## Parity Design

| Contract rows | Where | Test |
|---------------|-------|------|
| PC-001 to PC-009 | `src/dashboard/publishes.zig` | rendered overview |
| PC-004, PC-007, PC-012 | `src/dashboard/projects.zig` and log route | manual update and growing log |
| PC-010, PC-011 | deployment detail in `src/dashboard/publishes.zig` | partial failure and capped lists |

## Project Structure

```text
src/dashboard/publishes.zig   # overview, table, detail, log text
src/dashboard/projects.zig    # richer deployment records and background builds
```

## Complexity Tracking

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| Background build thread | the overview must show **Updating** and a growing log | a synchronous build finishes before the redirect returns |
