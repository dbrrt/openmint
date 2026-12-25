# Feature Specification: API reference pages (A08, OpenAPI part)

**Feature Branch**: `009-api-reference` (not created; work stays on `main` until the user asks for a branch). Number 008 is reserved for the dashboard feature D09.

**Created**: 2026-12-25

**Status**: Implemented, open points under Deviations

**Input**: User description: "Continue with next logical waves"

## Parity Scope

**Roadmap entries**: A08, OpenAPI pages; `openapi-check` of A14

**References read**: `api-reference.md` sections 1 to 8 and 12 to 16; `docs-json.md` section 28

**Tier**: required

## User Scenarios & Testing

### User Story 1 - An existing spec works unchanged (Priority: P1)

A team points a tab at its YAML file and gets the same pages at the same addresses as on Mintlify.

**Acceptance Scenarios**: `src/api_test.zig`, "a whole YAML file", "addresses from operationId in a folder of their own".

### User Story 2 - The author decides what is shown (Priority: P1)

An author lists single operations, writes pages around them, or hides them from inside the spec.

**Acceptance Scenarios**: `src/api_test.zig`, "listed operations are the only ones", "pages of the author show an operation".

### User Story 3 - Samples that run (Priority: P2)

A reader copies a sample in their language. It has the right address, headers and body format.

**Acceptance Scenarios**: `src/api_test.zig`, "samples follow the content type"; generated samples pass the parser of each language.

## Parity Contract

| ID | Name | Rule | Source | Check |
| - | - | - | - | - |
| PC-001 | file formats | JSON and YAML, 3.0 to 3.2; mistakes name their line | 2 | unit tests in `yaml.zig` |
| PC-002 | `openapi` string, array, object | first file of an array makes pages; `source`, `directory`, `slug` | 4 | `api_test` |
| PC-003 | whole-spec mode | all operations and webhooks, by first tag; no tag: `API Reference` | 5.1, 5.3 | `api_test` |
| PC-004 | listed mode | one listed operation turns generation off for the file | 5.1 | `api_test` |
| PC-005 | `"file METHOD /path"`, `"file webhook name"` | in `pages` and in frontmatter `openapi`; trailing slash ignored; methods upper case | 5.2, 7 | `api_test` |
| PC-006 | address | `/directory/tag/slug`, lower case; summary, else method and path; `-1`, `-2` on repeats | 6 | `api_test` |
| PC-007 | `slug: "operationId"` | kebab case | 6 | `api_test` |
| PC-008 | `x-hidden`, `x-excluded` | page without a sidebar entry; no page | 5.5 | `api_test` |
| PC-009 | `x-mint` `metadata`, `content`, `href` | frontmatter, MDX above the reference, whole address | 13 | `api_test` |
| PC-010 | `x-mint` `pre`, `post` | labels on parameters | 13 | `api_test` |
| PC-011 | `x-codeSamples`, `x-code-samples` | replace the generated sample of the same language | 13 | `api_test` |
| PC-012 | `x-group`, `x-displayName`, `summary` | tag label, in this order | 5.3 | `api_test` (`x-group`) |
| PC-013 | `x-default` | fills the playground, not the samples | 13 | by reading |
| PC-014 | `api.playground.display`, `playground` | `interactive`, `simple`, `none`; no server means `simple` | 2, 14 | `api_test` |
| PC-015 | `api.examples` | `languages`, `defaults`, `autogenerate` | 12 | `api_test` (`languages`) |
| PC-016 | `api.params.post` | labels from spec fields | 12 | by reading |
| PC-017 | `api: "METHOD url"` | endpoint line above hand-written content | 8 | `api_test` |
| PC-018 | Markdown of an endpoint | endpoint, text, and the part of the spec it needs; `markdown.schema: false` leaves the spec out | `ai-search-seo.md` 1.7 | `api_test` |
| PC-019 | spec at an `https` address | in `docs.json` and in frontmatter; no credentials; downloaded on every build, kept for five minutes by the preview server | 2 | `remote.zig`, `api_test` (refusal of `http`) |

## Deviations

| ID | What differs | Why |
| - | - | - |
| DV-001 | Swagger 2.0 files work; upstream leaves their pages blank. They are rewritten as OpenAPI 3.0 (`src/swagger.zig`) | asked for by the maintainer |
| DV-010 | No `--local-schema`: `http://` addresses are always refused. A redirect from `https` to `http` is followed | later spec |
| DV-002 | No overlays, AsyncAPI, GraphQL, SDK pages, `openapi-schema` | later specs |
| DV-003 | `x-mint.groups` is ignored and `auth` shows no playground | static sites have no signed-in readers |
| DV-004 | The 3.2 tag fields `parent` and `kind` are ignored | later spec |
| DV-005 | `?`, `#`, `%`, quotes, `<`, `>` and backslashes are also removed from addresses | they cannot be part of a static file's address |
| DV-006 | Upload bodies (multipart and binary) have a curl sample only | each library writes them differently |
| DV-007 | An operation without tags is directly under a group the author named, not in a second group `API Reference` | avoids a group that holds a single group |
| DV-008 | `api.mdx.server` and `api.mdx.auth` are not used; `api:` pages have no playground | later spec |
| DV-009 | The playground edits every body as JSON and turns it into a form when the API takes one; files cannot be attached | later spec |

## Assumptions

- The reference does not state the order of groups and pages. OpenMint follows the order of the file.
- YAML with several documents in one file, or with complex keys, is refused with a message.

## Success Criteria

- **SC-001**: `src/yaml.zig` gives the same values as `yq` on local YAML files. Result on 2026-12-25: of 700 sampled files 626 are equal, none differs, 12 are rejected by both, and 62 hold several documents and were not compared.
- **SC-002**: 30 local OpenAPI files of up to 2.3 MB are read. A file with 636 operations builds in under 3 seconds.
- **SC-003**: every generated sample parses. PHP was not checked: no PHP on the machine.
