# Tasks: Projects and Site Serving (D02)

**Input**: Design documents from `/specs/002-projects-serving/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/

**Tests**: Parity tests are REQUIRED. Each implementation task cites its PC rows. The final phase is Parity Verification.

## Phase 1: Setup

- [X] T001 Read the D02 reference sections and record the 34% parity baseline in specs/002-projects-serving/quickstart.md
- [X] T002 [P] Create src/dashboard/projects.zig and src/dashboard/sites.zig

## Phase 2: Foundational

- [X] T003 Write failing tests for project records, citing data-model.md `Project.slug`, `Project.name`, `Project.source`, `Project.local_path`, `Project.git_url`, `Project.branch`, `Project.content_dir`, `Project.live_deployment_id`, `Project.created_at`, `Project.id`, `Deployment.id`, `Deployment.project_id`, `Deployment.status`, `Deployment.artifact_path`, `Deployment.error`, and `Deployment.created_at` in src/dashboard/projects.zig
- [X] T004 Persist projects and deployments in `projects.json` from src/dashboard/store.zig and src/dashboard/projects.zig, citing those same data-model.md fields

## Phase 3: User Story 1 - Create a project and publish its first build (Priority: P1)

- [X] T005 [P] [US1] Tests for slug rules, local-path discovery, and Git branch default `main` (PC-002, PC-003) in src/dashboard/projects.zig
- [X] T006 [US1] Create a project and build it with `pipeline.build` / `pipeline.emit` (PC-002, PC-003, PC-004) in src/dashboard/projects.zig
- [X] T007 [US1] Add GET/POST `/projects/new` and enable **New project** in src/dashboard/routes.zig, src/dashboard/pages.zig, and src/dashboard/shell.zig

## Phase 4: User Story 2 - Serve the live artifact (Priority: P1)

- [X] T008 [P] [US2] Request tests for `/sites/<slug>/`, redirects, 404, and `.md` (PC-001, PC-005, PC-006, PC-007) in src/dashboard/sites.zig
- [X] T009 [US2] Serve the live artifact publicly and compare bytes with `openmint build` (PC-001, PC-008) in src/dashboard/sites.zig and src/dashboard/routes.zig

## Phase 5: User Story 3 - Keep the previous site live when a build fails (Priority: P2)

- [X] T010 [US3] Test that a failed rebuild leaves the previous live artifact served (PC-004) in src/dashboard/projects.zig
- [X] T011 [US3] Flip `live_deployment_id` only after success and show the failure on Publishes in src/dashboard/projects.zig and src/dashboard/routes.zig

## Phase 6: Polish

- [X] T012 Confirm `openmint build` and `openmint dev` still work without the dashboard
- [X] T013 Run specs/002-projects-serving/quickstart.md

## Phase 7: Parity Verification

- [X] T014 Run `zig build test`
- [X] T015 Run `parity_check.py`; required coverage has not dropped from 34%
- [X] T016 Walk PC-001 to PC-008 against their tests
- [X] T017 Update the D02 Baseline line in .claude/skills/mintlify-parity/references/spec-roadmap.md

## Dependencies

- Setup, then Foundational, then US1, then US2, then US3, then verification.
- US2 needs a successful build from US1. US3 needs a live artifact from US2.

## Implementation Strategy

MVP is User Story 1 plus User Story 2: create a project and serve its build. User Story 3 keeps that site live across a failed rebuild.
