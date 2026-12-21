# Implementation Plan: Git Push to Deploy (D04)

**Branch**: `004-git-push-deploy` | **Date**: 2026-12-20 | **Spec**: [spec.md](./spec.md)

## Summary

Add Git settings, a per-project webhook at `/hooks/<slug>`, secret verification, token-authenticated fetch, and a one-deep queue for pushes that arrive during a build.

## Technical Context

**Language/Version**: Zig 0.16

**Primary Dependencies**: Zig standard library and the operator's `git`

**Storage**: extend project records in `projects.json`

**Testing**: `zig build test`

**Target Platform**: Linux, macOS, Windows

**Project Type**: `openmint serve`

**Performance Goals**: webhook acknowledgement in under 100 ms before the build runs

**Constraints**: token never logged

**Scale/Scope**: 7 Parity Contract rows

## Constitution Check

| Gate | Pass? | Evidence |
|------|-------|----------|
| I. Parity | Pass | PC-001 to PC-007 mapped; deviations DV-001 to DV-005 |
| II. Clean room | Pass | no Mintlify code |
| III. Self-hosted | Pass | operator installs the webhook; no vendor API |
| IV. Static first | Pass | deploy still runs the existing build pipeline |
| V. Tested | Pass | settings, signature, branch, and queue tests |
| VI. Themes are data | Pass | not applicable |
| VII. Accessible | Pass | settings form works without JavaScript |

## Parity Design

| Contract rows | Where | Test |
|---------------|-------|------|
| PC-001, PC-003, PC-005 | Git settings form and save handler | request test |
| PC-002, PC-004, PC-007 | `/hooks/<slug>` | signed webhook test |
| PC-006 | catalog queue flag | queue test |

## Project Structure

```text
src/dashboard/hooks.zig      # webhook verification and branch check
src/dashboard/projects.zig   # git settings, token fetch, queue
```

## Complexity Tracking

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| None | | |
