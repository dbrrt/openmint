# Implementation Plan: `omint`, a CLI and terminal UI (A14)

**Spec**: [spec.md](spec.md) | **Status**: implemented on `main`

## Summary

`omint` is a second executable over the same library as `openmint`. The checks are plain functions that return findings. The commands print them, and the terminal UI shows them in tables.

| File | Job |
|---|---|
| `src/omint.zig`, `src/cli.zig`, `src/cli_args.zig` | start, commands, flag tables |
| `src/project.zig` | one built site with its sources and positions |
| `src/lint.zig`, `src/links.zig`, `src/a11y.zig` | rules and fixes, links, contrast and alt text |
| `src/glob.zig`, `src/archive.zig` | `--files` and `.mintignore` patterns, zip output |
| `src/tui.zig` | terminal UI |
| `src/server.zig` | preview server, shared by `dev` and the UI |
| `packaging/release.sh`, `.github/workflows/` | archives, CI and release |

## Constitution Check

- I Parity: flags, defaults and exit codes from `cli.md`; differences listed as DV-001 to DV-014.
- II Clean room: public names and documented behaviour only.
- III Self-hosted: no account, telemetry or update check.
- IV Static first: `build` and `export` output is deterministic and needs no server.
- V Tested: see Parity Design.
- VI Themes: not affected.
- VII Accessible: every action has a key, and state is written in words as well as colour.

## Parity Design

| Contract rows | Where | Checked by |
|---|---|---|
| PC-001 to PC-004 | `cli.zig`, `server.zig` | server and argument tests |
| PC-010 to PC-016 | `lint.zig`, `glob.zig` | tests in both files |
| PC-020, PC-021 | `links.zig` | tests there |
| PC-030 | `a11y.zig` | tests there |
| PC-040, PC-050, PC-060 | `cli.zig`, `starter.zig`, `archive.zig` | tests there |

## Complexity Tracking

| Addition | Why | Simpler option rejected because |
|---|---|---|
| Dependency `zigtui`, pinned to a commit | the user asked for it; terminal input, layout and widgets | the standard library has no terminal UI |
| Second executable | `omint` carries the Mintlify command words; `openmint` stays as it is | aliases would change `openmint validate` for existing scripts |

`zigtui` still publishes its module under the name `zui`. `build.zig` maps it, so a rename touches two lines.
