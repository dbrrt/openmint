# Tasks: Complete `docs.json` configuration (A01)

## Phase 1: Tests first and loader

- [x] T001 `src/docs_ref.zig` with tests for PC-130..133 (basic, siblings on object and array, nested, cycle, escape, missing, invalid JSON, wrong extension)
- [x] T002 `src/docs_schema.zig` rule tables and tests for PC-001..127
- [x] T003 Defaults table and `get` with tests (FR-007, PC-081 computed default)

## Phase 2: Integration

- [x] T004 `config.parseValue` runs validation, `Config.raw` and `Config.get` (FR-003, FR-007)
- [x] T005 Remove the old ad-hoc "missing name / colors.primary / navigation" diagnostics (now from the rules)
- [x] T006 `version` wins over `themeVersion`
- [x] T007 `pipeline.build` loads through `docs_ref` (FR-002)
- [x] T008 `pipeline.discover` returns `MintJsonOnly`; `main.zig` prints the migration message (FR-010)
- [x] T009 Update dashboard test fixtures that omitted the required `theme` (DV-007)

## Phase 3: Parity Verification

- [x] T010 `zig build test` and `zig build` pass
- [x] T011 `openmint validate docs` and a fresh `openmint init` site give no diagnostics
- [x] T012 CLI checks: `$ref` split builds; `mint.json` only stops with the message; a broken config reports path and accepted values for every mistake
- [x] T013 Reconcile key paths with `schema_keys.py --paths` (see plan)
- [x] T014 `parity_check.py`: docs_json_keys 84 to 135 of 139, required total 226 to 295 of 507
- [ ] T015 Add a `mint.json` test in `pipeline.zig` using a temp directory (PC-134 is only checked by hand)
- [ ] T016 Fixture files under a `tests/` directory for the invalid-config families (the tests are currently inline)
- [x] T017 Update the "Baseline" line of A01 in `references/spec-roadmap.md`
