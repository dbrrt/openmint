# Tasks: Dashboard Server (D01)

**Input**: Design documents from `/specs/001-dashboard-server/`

**Prerequisites**: plan.md (required), spec.md (required for user stories), research.md, data-model.md, contracts/

**Tests**: Parity tests are REQUIRED in this project: every Parity Contract row in spec.md (PC-xxx) must be covered by a fixture or test task, written before the implementation it checks (constitution principle V). Other tests are optional unless the spec asks for them.

**Parity**: Before generating tasks, load the `mintlify-parity` skill. Each implementation task names the contract rows it satisfies, e.g. `(PC-004, PC-005)`. The final phase is always Parity Verification.

**Organization**: Tasks are grouped by user story to enable independent implementation and testing of each story.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies)
- **[Story]**: Which user story this task belongs to (e.g., US1, US2, US3)
- Include exact file paths in descriptions

## Path Conventions

- Zig sources are flat files in `src/` except the `src/dashboard/` directory justified in plan.md
- Unit tests live beside the code in `test` blocks
- Fixture sites and expected output live in `tests/fixtures/[feature]/`
- The sample site in `docs/` is for manual checks, not for assertions

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Project initialization and basic structure

- [X] T001 Read the reference sections listed in spec.md (Parity Scope) and note any row whose behaviour is still unclear
- [X] T002 Record the current baseline: `zig build test` and `parity_check.py` output in specs/001-dashboard-server/quickstart.md
- [X] T003 [P] Create the dashboard source directory skeleton named in plan.md under src/dashboard/ and src/cli_serve.zig

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Core infrastructure that MUST be complete before ANY user story can be implemented

**⚠️ CRITICAL**: No user story work can begin until this phase is complete

- [X] T004 Write failing tests for the data directory, LOCK file, atomic JSON replace, and format refusal in src/dashboard/store.zig, citing data-model.md `Instance.format`
- [X] T005 Implement the JSON store, LOCK, and atomic writes in src/dashboard/store.zig, citing data-model.md `Instance.format`, `Instance.id`, `Instance.setup_complete`, `Instance.secret`, `Instance.created_at`, `Instance.version`, `Organization.id`, `Organization.name`, `Organization.owner_user_id`, `User.id`, `User.name`, `User.email`, `User.password_hash`, `User.created_at`, `Session.token_hash`, `Session.user_id`, `Session.created_at`, `Session.last_seen_at`, and `Session.expires_at`
- [X] T006 [P] Write failing tests for password hashing, session token hashing, CSRF tokens, and the in-memory rate limiter in src/dashboard/auth.zig
- [X] T007 [P] Implement password hashing, session tokens, CSRF, and rate limiting in src/dashboard/auth.zig, citing data-model.md `User.password_hash` and `Session.token_hash`
- [X] T008 [P] Write failing tests for cookie parsing, form decoding, Origin/Referer checks, and HTML responses in src/dashboard/http.zig
- [X] T009 [P] Implement request helpers, cookies, form bodies, and responses in src/dashboard/http.zig
- [X] T010 Implement `openmint serve` flag parsing, data-directory checks, LOCK, bind, and one-line startup errors in src/cli_serve.zig and src/main.zig
- [X] T011 Export the dashboard and serve command from src/root.zig

**Checkpoint**: Foundation ready - user story implementation can now begin in parallel

---

## Phase 3: User Story 1 - Start the server and create the owner account (Priority: P1) 🎯 MVP

**Goal**: An operator can start `openmint serve` on an empty data directory, complete first-run setup, and land signed in.

**Independent Test**: Start the server on an empty data directory, open it, complete setup, and land on the Publishes page signed in.

### Tests for User Story 1 ⚠️

> **NOTE: Write these tests FIRST, ensure they FAIL before implementation**

- [X] T012 [P] [US1] Request tests for empty-instance redirects to `/setup`, setup validation, concurrent setup, and setup becoming unavailable in src/dashboard/routes.zig
- [X] T013 [P] [US1] Store tests that setup writes instance, organization, and owner in one atomic `state.json` rename in src/dashboard/store.zig, citing data-model.md `Instance.setup_complete`, `Organization.name`, `User.email`, and `User.password_hash`

### Implementation for User Story 1

- [X] T014 [US1] Render the first-run setup form and field errors in src/dashboard/pages.zig, citing data-model.md `User.name`, `User.email`, `User.password_hash`, and `Organization.name`
- [X] T015 [US1] Handle GET/POST `/setup`, create exactly one owner and organization, set the session cookie, and redirect to `/publishes` in src/dashboard/routes.zig
- [X] T016 [US1] Start the HTTP listener, print the listen address, and serve setup on an unclaimed instance in src/cli_serve.zig

**Checkpoint**: At this point, User Story 1 should be fully functional and testable independently

---

## Phase 4: User Story 2 - Sign in and out (Priority: P1)

**Goal**: A claimed instance requires sign-in, returns the user to the requested page, rate-limits failures, and signs out.

**Independent Test**: With a claimed instance, request any dashboard page while signed out and confirm sign-in is required; sign in, reach the page, sign out, and confirm access is gone.

### Tests for User Story 2 ⚠️

- [X] T017 [P] [US2] Request tests for unauthenticated redirects, generic sign-in failure, rate limiting, session expiry, CSRF/origin rejection, and sign-out in src/dashboard/routes.zig
- [X] T018 [P] [US2] Store tests that sessions persist across reload, expire after 14 days idle, and are revoked on sign-out in src/dashboard/store.zig, citing data-model.md `Session.token_hash`, `Session.last_seen_at`, and `Session.expires_at`

### Implementation for User Story 2

- [X] T019 [US2] Render the sign-in form, generic error, cookie-required message, and rate-limit response in src/dashboard/pages.zig
- [X] T020 [US2] Handle GET/POST `/sign-in`, POST `/sign-out`, session cookies, `next` return path, and unauthenticated redirects in src/dashboard/routes.zig
- [X] T021 [US2] Persist and reload sessions from `sessions.json` in src/dashboard/store.zig, citing data-model.md `Session.user_id`, `Session.created_at`, `Session.last_seen_at`, and `Session.expires_at`

**Checkpoint**: At this point, User Stories 1 AND 2 should both work independently

---

## Phase 5: User Story 3 - Navigate the dashboard shell (Priority: P2)

**Goal**: A signed-in user sees the rail, section sidebar, header breadcrumb, and empty states at the documented routes.

**Independent Test**: Sign in, click each rail icon and sidebar row, and confirm the address, section title, breadcrumb and highlighted rows match the route table.

### Parity tests for User Story 3 (REQUIRED for its contract rows) ⚠️

- [X] T022 [P] [US3] Rendered-page test of rail order, current markers, and hidden Autopilot/Assistant/MCP entries (PC-001, PC-014) in src/dashboard/shell.zig
- [X] T023 [P] [US3] Request tests for `/`, `/publishes`, `/publishes/previews`, `/editor`, `/analytics`, and the settings routes (PC-002, PC-003, PC-004, PC-005, PC-006, PC-007, PC-008, PC-009, PC-010) in src/dashboard/routes.zig
- [X] T024 [P] [US3] Rendered-page test of the header breadcrumb `Publishes > Overview` form (PC-011) in src/dashboard/shell.zig
- [X] T025 [P] [US3] Stylesheet test asserting `--rail-width: 56px`, `--sidebar-width: 280px`, and `--content-width: 1024px` (PC-012, PC-013) in src/dashboard/assets.zig

### Implementation for User Story 3

- [X] T026 [US3] Render the icon rail, section sidebar, header, breadcrumb, empty states, and placeholder panels (PC-001, PC-011, PC-014) in src/dashboard/shell.zig
- [X] T027 [US3] Serve the twelve signed-in routes, `/` redirect, in-shell 404, sidebar toggle cookie, and account profile/password forms (PC-002, PC-003, PC-004, PC-005, PC-006, PC-007, PC-008, PC-009, PC-010) in src/dashboard/routes.zig and src/dashboard/pages.zig, citing data-model.md `User.name` and `User.password_hash`
- [X] T028 [US3] Embed the dashboard stylesheet and small script, including layout measurements and light/dark tokens (PC-012, PC-013), in src/dashboard/assets.zig
- [X] T029 [US3] Serve `/_/app.css` and `/_/app.js` with immutable cache headers in src/dashboard/routes.zig

**Checkpoint**: All user stories should now be independently functional

---

## Phase 6: User Story 4 - Run the sample stack with one command (Priority: P3)

**Goal**: `process-compose up` starts the sample site and the dashboard together.

**Independent Test**: Enable the dashboard process, run the stack from a clean checkout, and see both the site and the dashboard setup page respond.

### Tests for User Story 4 ⚠️

- [X] T030 [P] [US4] Confirm process-compose.yaml starts `openmint serve` on port 4100 with a readiness probe and is no longer disabled

### Implementation for User Story 4

- [X] T031 [US4] Enable the dashboard process, set the serve command, and document the stack in process-compose.yaml and README.md

**Checkpoint**: The sample stack can start the dashboard

---

## Phase 7: Polish & Cross-Cutting Concerns

**Purpose**: Improvements that affect multiple user stories

- [X] T032 Document `openmint serve` in README.md and src/main.zig usage text
- [X] T033 Accessibility pass on dashboard pages: keyboard, visible focus, contrast tokens, reduced motion, and no-JS setup/sign-in/sign-out in src/dashboard/assets.zig and src/dashboard/pages.zig
- [X] T034 Confirm `openmint build` and `openmint dev` are unchanged and do not require the dashboard in src/main.zig and src/pipeline.zig
- [X] T035 Run the automated and first-run checks in specs/001-dashboard-server/quickstart.md

---

## Phase 8: Parity Verification (REQUIRED, always last)

**Purpose**: Prove the feature matches the Parity Contract and leave the inventory current

- [X] T036 Run `zig build test`; all tests pass
- [X] T037 Add the `dashboard_routes` category to .claude/skills/mintlify-parity/assets/surface.json and run `python3 .claude/skills/mintlify-parity/scripts/parity_check.py`; required coverage has not dropped from the 32% baseline recorded in T002
- [X] T038 Walk the Parity Contract table in spec.md row by row and tick each against its fixture or test; a row with no passing check is not done
- [X] T039 Check the shell layout at a 1376px viewport against PC-012 and PC-013 in light and dark mode
- [X] T040 Update the Deviations table in spec.md with every difference found; add newly discovered public identifiers to assets/surface.json and the matching reference file
- [X] T041 Update the D01 Baseline line in .claude/skills/mintlify-parity/references/spec-roadmap.md

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: No dependencies - can start immediately
- **Foundational (Phase 2)**: Depends on Setup completion - BLOCKS all user stories
- **User Stories (Phase 3+)**: All depend on Foundational phase completion
  - User stories can then proceed in parallel (if staffed)
  - Or sequentially in priority order (P1 → P2 → P3)
- **Polish**: Depends on all desired user stories being complete
- **Parity Verification (Final Phase)**: Depends on everything else; the feature is not complete until it passes

### User Story Dependencies

- **User Story 1 (P1)**: Can start after Foundational (Phase 2) - No dependencies on other stories
- **User Story 2 (P2)**: Can start after Foundational (Phase 2) - Integrates with US1 session creation but remains independently testable on a claimed instance
- **User Story 3 (P3)**: Can start after Foundational (Phase 2) - Needs a signed-in session from US1 or US2
- **User Story 4 (P3)**: Depends on US1 so `openmint serve` exists

### Within Each User Story

- Parity fixtures and tests MUST be written and FAIL before implementation
- Store and auth before routes
- Rendering before styles and client behaviour
- Core implementation before integration
- Story complete before moving to next priority

### Parallel Opportunities

- T003 can run with T001/T002
- T006/T007 and T008/T009 can run in parallel with store work after T004 starts
- Once Foundational phase completes, US1 and the US2 tests can start; US3 needs the shell files
- All tests for a user story marked [P] can run in parallel

---

## Parallel Example: User Story 3

```bash
# Launch all parity tests for User Story 3 together:
Task: "Rendered-page test of rail order (PC-001, PC-014) in src/dashboard/shell.zig"
Task: "Request tests for dashboard routes (PC-002 to PC-010) in src/dashboard/routes.zig"
Task: "Rendered-page test of the breadcrumb (PC-011) in src/dashboard/shell.zig"
Task: "Stylesheet test of layout measurements (PC-012, PC-013) in src/dashboard/assets.zig"
```

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Complete Phase 1: Setup
2. Complete Phase 2: Foundational (CRITICAL - blocks all stories)
3. Complete Phase 3: User Story 1
4. **STOP and VALIDATE**: Test User Story 1 independently
5. Deploy/demo if ready

### Incremental Delivery

1. Complete Setup + Foundational → Foundation ready
2. Add User Story 1 → Test independently → Deploy/Demo (MVP!)
3. Add User Story 2 → Test independently → Deploy/Demo
4. Add User Story 3 → Test independently → Deploy/Demo
5. Add User Story 4 → Test independently → Deploy/Demo
6. Each story adds value without breaking previous stories

### Parallel Team Strategy

With multiple developers:

1. Team completes Setup + Foundational together
2. Once Foundational is done:
   - Developer A: User Story 1
   - Developer B: User Story 2
   - Developer C: User Story 3
3. Stories complete and integrate independently

---

## Notes

- [P] tasks = different files, no dependencies
- [Story] label maps task to specific user story for traceability
- Each user story should be independently completable and testable
- Verify tests fail before implementing
- Every implementation task cites the PC rows it satisfies; every PC row is cited by at least one task
- Constrained fields from data-model.md are cited on the store, setup, sign-in, and account tasks that write them
- Commit after each task or logical group
- Stop at any checkpoint to validate story independently
- Avoid: vague tasks, same file conflicts, cross-story dependencies that break independence
