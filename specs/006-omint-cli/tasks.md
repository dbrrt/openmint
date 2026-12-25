# Tasks: `omint`, a CLI and terminal UI (A14)

## Phase 1: Checks

- [x] T001 Patterns and `.mintignore` in `glob.zig` with tests (PC-010)
- [x] T002 Rules, selection and fixes in `lint.zig` with a test per rule (PC-011, PC-012, PC-015)
- [x] T003 Links, anchors, redirects and `--links-to` in `links.zig` with tests (PC-020, PC-021)
- [x] T004 Contrast and alternative text in `a11y.zig` with tests (PC-030)

## Phase 2: Commands

- [x] T005 Flag tables and commands with exit codes (FR-001, FR-002, PC-013, PC-014, PC-040, PC-060)
- [x] T006 Preview server with port fallback and clean stop (PC-001 to PC-004)
- [x] T007 Zip archive (PC-050)

## Phase 3: Terminal UI

- [x] T008 Views, keys, prompt, filter and dialogs in `tui.zig` with harness tests
- [x] T009 Editor, preview server and rebuild on change, checked in a real terminal

## Phase 4: Release

- [x] T010 `packaging/release.sh` for x86_64 and aarch64
- [ ] T011 Run the CI and release workflows on GitHub (both run on pull requests; publishing needs the first tag)
- [ ] T012 Start the aarch64 binary on an aarch64 machine (the `try` job of the release workflow)

## Phase 5: Parity Verification

- [x] T013 `zig build test`, `zig fmt --check`
- [x] T014 `omint validate` and `omint broken-links` on `docs` and `examples/almond`
- [x] T015 `parity_check.py`: cli_commands 3 to 9 of 13, required total 437 to 443 of 507
- [x] T016 Update the A14 baseline in `references/spec-roadmap.md`
