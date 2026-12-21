# Tasks: Publishes Overview (D03)

**Input**: `/specs/003-publishes-overview/`

## Phase 1: Setup

- [X] T001 Record the D03 parity baseline in specs/003-publishes-overview/quickstart.md
- [X] T002 Create src/dashboard/publishes.zig

## Phase 2: Foundational

- [X] T003 Extend deployment records with update text, commit, author, status, log, failed pages, and skipped paths in src/dashboard/projects.zig
- [X] T004 Run dashboard builds in the background and append log lines while they run in src/dashboard/projects.zig

## Phase 3: User Story 1 - See the project and its publishes (Priority: P1)

- [X] T005 [P] [US1] Rendered-page tests for the project card, columns, and pagination (PC-001, PC-002, PC-003, PC-005, PC-006, PC-008) in src/dashboard/publishes.zig
- [X] T006 [US1] Render the project card and publishes table on `/publishes` (PC-001, PC-002, PC-003, PC-005, PC-006) in src/dashboard/publishes.zig and src/dashboard/routes.zig

## Phase 4: User Story 2 - Trigger a manual update and watch it (Priority: P1)

- [X] T007 [US2] **Manual update** starts one background build and the log grows while it runs (PC-004, PC-007, PC-012) in src/dashboard/routes.zig and src/dashboard/projects.zig

## Phase 5: User Story 3 - Inspect a deployment (Priority: P2)

- [X] T008 [US3] Detail view shows commit, author, capped failed pages, skipped paths, and the log (PC-009, PC-010, PC-011, PC-012) in src/dashboard/publishes.zig

## Phase 6: Parity Verification

- [X] T009 Run `zig build test` and `parity_check.py`
- [X] T010 Walk PC-001 to PC-012 and update the D03 baseline in spec-roadmap.md
