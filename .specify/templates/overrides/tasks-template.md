---

description: "Task list template for feature implementation"
---

# Tasks: [FEATURE NAME]

**Input**: Design documents from `/specs/[###-feature-name]/`

**Prerequisites**: plan.md (required), spec.md (required for user stories), research.md, data-model.md, contracts/

**Tests**: Parity tests are REQUIRED in this project: every Parity Contract row in spec.md (PC-xxx) must be covered by a fixture or test task, written before the implementation it checks (constitution principle V). Other tests are optional unless the spec asks for them.

**Parity**: Before generating tasks, load the `mintlify-parity` skill. Each implementation task names the contract rows it satisfies, e.g. `(PC-004, PC-005)`. The final phase is always Parity Verification.

**Organization**: Tasks are grouped by user story to enable independent implementation and testing of each story.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies)
- **[Story]**: Which user story this task belongs to (e.g., US1, US2, US3)
- Include exact file paths in descriptions

## Path Conventions

- Zig sources are flat files in `src/` (one module); unit tests live beside the code in `test` blocks
- Fixture sites and expected output live in `tests/fixtures/[feature]/`
- The sample site in `docs/` is for manual checks, not for assertions
- Adjust to the structure recorded in plan.md

<!--
  ============================================================================
  IMPORTANT: The tasks below are SAMPLE TASKS for illustration purposes only.

  The /speckit-tasks command MUST replace these with actual tasks based on:
  - User stories from spec.md (with their priorities P1, P2, P3...)
  - Feature requirements from plan.md
  - Entities from data-model.md
  - Endpoints from contracts/
  - Parity Contract rows from spec.md and their mapping in plan.md (Parity Design)

  Tasks MUST be organized by user story so each story can be:
  - Implemented independently
  - Tested independently
  - Delivered as an MVP increment

  DO NOT keep these sample tasks in the generated tasks.md file.
  ============================================================================
-->

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Project initialization and basic structure

- [ ] T001 Read the reference sections listed in spec.md (Parity Scope) and note any row whose behaviour is still unclear
- [ ] T002 Record the current baseline: `zig build test` and `parity_check.py --category [categories]` output in the feature's quickstart.md
- [ ] T003 [P] Create fixture site skeleton in tests/fixtures/[feature]/

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Core infrastructure that MUST be complete before ANY user story can be implemented

**⚠️ CRITICAL**: No user story work can begin until this phase is complete

Examples of foundational tasks (adjust based on your project):

- [ ] T004 Extend the config or document model with the fields every story needs in src/config.zig
- [ ] T005 [P] Add validation errors that name the key path and accepted values
- [ ] T006 [P] Add shared render helpers (hooks, attributes) used by all stories in src/markdown.zig

**Checkpoint**: Foundation ready - user story implementation can now begin in parallel

---

## Phase 3: User Story 1 - [Title] (Priority: P1) 🎯 MVP

**Goal**: [Brief description of what this story delivers]

**Independent Test**: [How to verify this story works on its own]

### Parity tests for User Story 1 (REQUIRED for its contract rows) ⚠️

> **NOTE: Write these tests FIRST, ensure they FAIL before implementation**

- [ ] T010 [P] [US1] Fixture and expected output for [identifier] (PC-001, PC-002) in tests/fixtures/[feature]/[case]/
- [ ] T011 [P] [US1] Test asserting emitted hooks and attributes for [component/region] (PC-003) in src/[file].zig

### Implementation for User Story 1

- [ ] T012 [P] [US1] Parse [keys/props] with documented types and defaults (PC-001, PC-002) in src/config.zig
- [ ] T013 [US1] Render [component/region] with its public hooks (PC-003) in src/markdown.zig (depends on T012)
- [ ] T014 [US1] Add styles and client behaviour for [interaction] (PC-004) in src/style.zig
- [ ] T015 [US1] Add validation and error messages for invalid input (PC-005)

**Checkpoint**: At this point, User Story 1 should be fully functional and testable independently

---

## Phase 4: User Story 2 - [Title] (Priority: P2)

**Goal**: [Brief description of what this story delivers]

**Independent Test**: [How to verify this story works on its own]

### Parity tests for User Story 2 (REQUIRED for its contract rows) ⚠️

- [ ] T018 [P] [US2] Fixture and expected output for [identifier] (PC-0xx) in tests/fixtures/[feature]/[case]/

### Implementation for User Story 2

- [ ] T020 [P] [US2] Implement [behaviour] (PC-0xx) in src/[file].zig
- [ ] T021 [US2] Integrate with User Story 1 output (if needed)

**Checkpoint**: At this point, User Stories 1 AND 2 should both work independently

---

## Phase 5: User Story 3 - [Title] (Priority: P3)

**Goal**: [Brief description of what this story delivers]

**Independent Test**: [How to verify this story works on its own]

### Parity tests for User Story 3 (REQUIRED for its contract rows) ⚠️

- [ ] T024 [P] [US3] Fixture and expected output for [identifier] (PC-0xx) in tests/fixtures/[feature]/[case]/

### Implementation for User Story 3

- [ ] T026 [P] [US3] Implement [behaviour] (PC-0xx) in src/[file].zig

**Checkpoint**: All user stories should now be independently functional

---

[Add more user story phases as needed, following the same pattern]

---

## Phase N-1: Polish & Cross-Cutting Concerns

**Purpose**: Improvements that affect multiple user stories

- [ ] TXXX [P] Add the new feature to the sample site in docs/ so it can be seen with `openmint dev`
- [ ] TXXX Code cleanup and refactoring
- [ ] TXXX Accessibility pass on new interface elements: keyboard, focus, contrast, reduced motion
- [ ] TXXX Run quickstart.md validation

---

## Phase N: Parity Verification (REQUIRED, always last)

**Purpose**: Prove the feature matches the Parity Contract and leave the inventory current

- [ ] TXXX Run `zig build test`; all tests pass
- [ ] TXXX Run `python3 .claude/skills/mintlify-parity/scripts/parity_check.py --category [categories] --missing`; every identifier in this feature's scope is found, and required coverage has not dropped from the baseline recorded in T002
- [ ] TXXX Walk the Parity Contract table in spec.md row by row and tick each against its fixture or test; a row with no passing check is not done
- [ ] TXXX Build the fixture site and compare against a Mintlify reference for the visible rows (layout values in `references/theming.md` section 21, or a live reference site) in light and dark mode
- [ ] TXXX Update the Deviations table in spec.md with every difference found; add newly discovered public identifiers to `assets/surface.json` and the matching reference file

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
- **User Story 2 (P2)**: Can start after Foundational (Phase 2) - May integrate with US1 but should be independently testable
- **User Story 3 (P3)**: Can start after Foundational (Phase 2) - May integrate with US1/US2 but should be independently testable

### Within Each User Story

- Parity fixtures and tests MUST be written and FAIL before implementation
- Parsing and model before rendering
- Rendering before styles and client behaviour
- Core implementation before integration
- Story complete before moving to next priority

### Parallel Opportunities

- All Setup tasks marked [P] can run in parallel
- All Foundational tasks marked [P] can run in parallel (within Phase 2)
- Once Foundational phase completes, all user stories can start in parallel (if team capacity allows)
- All tests for a user story marked [P] can run in parallel
- Models within a story marked [P] can run in parallel
- Different user stories can be worked on in parallel by different team members

---

## Parallel Example: User Story 1

```bash
# Launch all parity fixtures for User Story 1 together:
Task: "Fixture and expected output for [identifier] in tests/fixtures/[feature]/[case]/"
Task: "Test asserting emitted hooks and attributes for [component/region] in src/[file].zig"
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
5. Each story adds value without breaking previous stories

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
- Commit after each task or logical group
- Stop at any checkpoint to validate story independently
- Avoid: vague tasks, same file conflicts, cross-story dependencies that break independence
