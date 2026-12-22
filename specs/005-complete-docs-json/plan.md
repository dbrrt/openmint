# Implementation Plan: Complete `docs.json` configuration (A01)

**Spec**: [spec.md](spec.md) | **Status**: implemented on `main`, Parity Verification open

## Summary

Three layers, each in its own file, so later specs can read validated values
without touching parsing:

1. `src/docs_ref.zig`: `$ref` assembly through a reader callback (so tests use
   in-memory files and the pipeline uses the disk).
2. `src/docs_schema.zig`: a data table of rules (`Kind`) plus a defaults table.
   `validate` appends diagnostics in document order; `get(path)` returns the
   file's value, else the documented default.
3. `src/config.zig` / `src/pipeline.zig`: `parseValue` runs validation and keeps
   the assembled value in `Config.raw`; the pipeline loads through `docs_ref`;
   `discover` reports `error.MintJsonOnly`.

## Constitution Check

- I Parity: rules copied from `docs-json.md`; deviations DV-001..007 listed.
- II Clean-room: names and rules only; no upstream code or text copied.
- III Self-hosted: no network access while loading; telemetry key only stored.
- IV Static first: deterministic, no server involvement.
- V Tested: unit tests per Parity Contract family; `zig build test` passes.
- VI/VII: not affected.

## Parity Design

| Contract rows | Where | Checked by |
|---|---|---|
| PC-001..009 root | `root_kind` in `docs_schema.zig` | tests "minimum config", "required root keys", "enum errors", "version range", "unknown keys" |
| PC-010..023 | `colors`, `logo`, `favicon`, `appearance`, `fonts`, `icons`, `background` | tests "colors", "logo, favicon", "fonts forms", "icons library" |
| PC-030..040 | `styling`, `thumbnails`, icon type | tests "codeblocks forms", "thumbnails", "icon value type" |
| PC-050..056 | `navigation_kind` (top level only) | tests "navigation root", "navigation global, directory, versions, languages" |
| PC-070..081 | navbar, footer, banner, interaction, contextual | tests with those names |
| PC-090..095 | redirects, errors, variables, variations, packages | test "redirects errors variables variations packages" |
| PC-100..108 | metadata, markdown, seo, search | test "metadata markdown seo search" |
| PC-110..119 | `api_kind` | test "api" |
| PC-120..127 | `integrations_kind` | test "integrations" |
| PC-130..133 | `docs_ref.zig` | five `ref ...` tests |
| PC-134 | `pipeline.discover` | manual CLI check (no test yet) |
| PC-135 | diagnostic text | asserted in every error test |
| defaults (FR-007) | `defaults` table, `get` | test "defaults come from the table" |

Variant choice: for string-or-object (and similar) fields the validator tries
each variant whose JSON type matches and reports the one with the fewest
diagnostics; ties go to the first variant listed.

## Reconciliation with the published schema (SC-001)

`schema_keys.py ... --paths` gives 1231 paths. Every path outside `navigation.*`
is covered by a rule (the five `.*` wildcard entries are maps). 936 further
paths sit inside nested navigation containers and belong to A02.
