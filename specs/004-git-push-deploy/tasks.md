# Tasks: Git Push to Deploy (D04)

## Phase 1: Setup

- [X] T001 Record the D04 parity baseline in specs/004-git-push-deploy/quickstart.md
- [X] T002 Create src/dashboard/hooks.zig

## Phase 2: Foundational

- [X] T003 Store repository URL, branch, content directory, token, and webhook secret on the project in src/dashboard/projects.zig, citing data-model.md `Project.git_url`, `Project.branch`, `Project.content_dir`, `Project.token`, and `Project.webhook_secret`

## Phase 3: User Story 1 - Connect a repository and see the webhook (Priority: P1)

- [X] T004 [US1] Render and save `/settings/project/git-settings` (PC-001, PC-002, PC-003, PC-005) in src/dashboard/pages.zig and src/dashboard/routes.zig

## Phase 4: User Story 2 - Deploy when the deployment branch is pushed (Priority: P1)

- [X] T005 [US2] Verify the webhook secret and deploy only the deployment branch (PC-002, PC-004, PC-007) in src/dashboard/hooks.zig and src/dashboard/routes.zig
- [X] T006 [US2] Fetch with the stored token and keep the token out of logs in src/dashboard/projects.zig

## Phase 5: User Story 3 - Queue a push that arrives during a build (Priority: P2)

- [X] T007 [US3] Queue one later trigger and start it when the running build finishes (PC-006) in src/dashboard/projects.zig

## Phase 6: Parity Verification

- [X] T008 Run `zig build test` and `parity_check.py`
- [X] T009 Walk PC-001 to PC-007 and update the D04 baseline in spec-roadmap.md
