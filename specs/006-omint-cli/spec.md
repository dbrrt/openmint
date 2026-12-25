# Feature Specification: `omint`, a CLI and terminal UI (A14)

**Feature Branch**: `006-omint-cli` (not created; work stays on `main` until the user asks for a branch)

**Created**: 2026-12-24

**Status**: Implemented, Parity Verification open

**Input**: User description: "I'd like to build a CLI similar to mintlify one, call it omint, it must be available as a terminal ui (with zigtui following k9s design) and prepare also the release (for now only linux)."

## Parity Scope

**Roadmap entry**: A14 CLI parity

**References read**: `references/cli.md` sections 1 to 6 and 10

**Surface area**: CLI

**Tier**: required, except the hosted commands of section 7

## User Scenarios & Testing

### User Story 1 - The commands an author already uses (Priority: P1)

An author replaces `mint` with `omint` in a terminal or a CI script. The commands, flags and exit codes for local work are the same.

**Independent Test**: run each command of the contract on a fixture site and compare output and exit code.

**Acceptance Scenarios**:

1. **Given** a site with no errors, **When** `omint validate` runs, **Then** it exits 0, also when there are warnings.
2. **Given** an unknown rule name, **When** `omint validate --disable nope` runs, **Then** nothing goes to stdout, `Error: ...` goes to stderr and the exit code is 2.
3. **Given** port 3000 is taken, **When** `omint dev` runs, **Then** it listens on the next free port.

---

### User Story 2 - A terminal UI in the style of k9s (Priority: P1)

An author types `omint` in the docs folder and sees pages, problems, links, files, redirects and logs in one screen, driven by the keys k9s users know.

**Independent Test**: drive the UI with the test harness and in a real terminal.

**Acceptance Scenarios**:

1. **Given** the pages view, **When** the author presses `e`, **Then** the editor opens, and the site is rebuilt after it closes.
2. **Given** any view, **When** the author types `:problems`, **Then** that view opens; `/text` filters it and `esc` goes back.
3. **Given** the UI, **When** the author presses `s`, **Then** a preview server starts, and it stops when the UI quits.
4. **Given** output that is not a terminal, **When** `omint` runs alone, **Then** it prints the help and does not draw.

---

### User Story 3 - A Linux release (Priority: P2)

A maintainer tags a version and gets static archives for x86_64 and aarch64 with checksums.

**Independent Test**: run `packaging/release.sh` and start the binary from the archive.

## Requirements

### Functional Requirements

- **FR-001**: Exit codes MUST be 0 (passed), 1 (problems found) and 2 (could not run) for every check command.
- **FR-002**: A flag or command that is known upstream but not supported MUST be refused with a message, never ignored silently.
- **FR-003**: Every action of the terminal UI except editing MUST also exist as a command.
- **FR-004**: The terminal UI MUST need no configuration, account or network access.
- **FR-005**: Release binaries MUST be static and MUST NOT depend on the host's C library.
- **FR-006**: `openmint` MUST keep its commands and behaviour.

### Parity Contract

| ID | Identifier or rule | Kind | Accepted values | Default | Required behaviour | Source | Verified by |
|----|--------------------|------|-----------------|---------|--------------------|--------|-------------|
| PC-001 | `dev --port` | flag | number | `3000` | next free port when taken | 4 | server tests |
| PC-002 | `dev --host` | flag | boolean | off | listen on the network | 4 | argument tests |
| PC-003 | `dev --no-open` | flag | boolean | off | do not open the browser | 4 | argument tests |
| PC-004 | `dev --disable-prefetch` | flag | boolean | off | accepted; nothing is prefetched | 4 | argument tests |
| PC-010 | `validate --files` | flag | paths, folders, globs | whole site | limits page checks; no match = exit 2 | 5.1 | lint and CLI tests |
| PC-011 | `validate --disable`, `--enable` | flag | rules, groups, `all` | all on | `parse-error` is always reported | 5.1 | lint tests |
| PC-012 | `validate --fix` | flag | boolean | off | up to 5 passes, then every rule once more | 5.1 | lint tests |
| PC-013 | `validate --format` | flag | `text`, `json` | `text` | `json` prints one report and nothing else on stdout | 5.1 | CLI tests |
| PC-014 | `validate --no-build` | flag | boolean | off | skips the rules that need a build | 5.1 | CLI tests |
| PC-015 | `parse-error`, `void-tags`, `duplicate-h1`, `unknown-component`, `removed-component`, `undefined-variable`, `missing-snippet`, `missing-file`, `foreign-syntax` | rule | n/a | on | per the rule table | 5.1 | lint tests, one per rule |
| PC-016 | `missing-nav-page`, `build-failed`, `openapi-spec`, `openapi-build` | rule | n/a | on | per the rule table | 5.1 | build diagnostics |
| PC-020 | `broken-links --files`, `--check-anchors`, `--check-redirects`, `--check-snippets` | flag | per the reference | off | per the reference | 5.2 | link tests |
| PC-021 | `broken-links --links-to` | flag | page path with optional `#section` | none | lists links to it, exit 0 | 5.2 | link tests |
| PC-030 | `a11y --skip-contrast`, `--skip-alt-text` | flag | boolean | off | skips that check | 5.3 | a11y tests |
| PC-040 | `new [directory] --name --theme --force` | command | nine theme names | current folder | a non-empty folder needs `--force` | 6.1 | CLI tests |
| PC-050 | `export --output` | flag | path | `export.zip` | zip of the static site | 6.6 | archive tests |
| PC-060 | `version` | command | n/a | n/a | prints the version | 6.7 | CLI tests |

### Deviations from Mintlify

| ID | What differs | Mintlify behaviour | OpenMint behaviour | Reason |
|----|--------------|--------------------|--------------------|--------|
| DV-001 | `format`, `og`, `migrate`, `upgrade`, `openapi-check` | implemented | explained as not available, exit 2 | deferred |
| DV-002 | hosted commands (`login`, `score`, `update`, ...) | need an account | explained, exit 2 | self-hosting |
| DV-003 | `--groups`, `--signed-in`, `--classic`, `--client-version` | mock readers, pick a client | not supported | no reader groups and one client |
| DV-004 | `--check-external`, `--local-schema`, `--disable-openapi`, `--template`, and `--base-path` on `dev` | supported | not supported | deferred |
| DV-005 | `dev` without `docs.json` | generates one from the folders | stops with a message | deferred |
| DV-006 | `export` and hidden pages | excluded | included | deferred; the export is the build output |
| DV-007 | rules `katex`, `import-error`, `package-import`, `url-collision` and the component property checks | reported | not reported | deferred |
| DV-008 | rules `broken-link`, `component`, `unknown-icon` | not in the list | reported by the build | OpenMint's build already finds them |
| DV-009 | `docs.json` warnings and the strict build | a warning fails as `build-failed` | stays a warning | spec 005 DV-002 |
| DV-010 | build after rule errors | skipped | its diagnostics are shown too | one run shows everything |
| DV-011 | `new --force` | may delete files | overwrites the starter files only | no data loss |
| DV-012 | exit code of `broken-links` and `a11y` with findings | not stated upstream | 1 | upstream ambiguity |
| DV-013 | relative and `#` links inside snippets | checked where rendered | not checked | deferred |
| DV-014 | `ui`, `build`, `serve`, and `--base-path` on `build` and `export` | do not exist | exist | OpenMint additions; a hosted site gets its folder from the host |

## Success Criteria

- **SC-001**: `parity_check.py --category cli_commands` reaches at least 9 of 13.
- **SC-002**: Every contract row has a passing test or a recorded manual check.
- **SC-003**: The terminal UI works at 90 by 20 characters and gives the terminal back on exit.
- **SC-004**: The release archive starts on Linux with no other package installed.

## Assumptions

- Only Linux is released for now, on request of the user.
- An image with `alt=""` is decorative and passes `a11y`.
- The version comes from `build.zig.zon`, and the release script refuses any other.
