# Feature Specification: page visibility, search ranking, AI and SEO outputs (A03, A09, A10, A11)

**Feature Branch**: `007-visibility-search-discovery` (not created; work stays on `main` until the user asks for a branch)

**Created**: 2026-12-25

**Status**: Implemented, open points under Deviations

**Input**: User description: "Continue with next logical waves"

## Parity Scope

**Roadmap entries**: the rest of A03, A09, A10 and A11 that a static build can do

**References read**: `pages.md` sections 1, 2, 4, 5, 8, 12; `navigation.md` sections 5 and 9; `ai-search-seo.md` sections 1, 4 and 5

**Tier**: required

## User Scenarios & Testing

### User Story 1 - A hidden page stays hidden (Priority: P1)

An author writes `hidden: true` or `noindex: true`. The page keeps its address and disappears from every list the setting covers.

**Acceptance Scenarios**: one page or group per row of the matrix in `pages.md` section 4, checked in the sidebar, `search.json`, `sitemap.xml`, `llms.txt`, `llms-full.txt` and the robots tag.

### User Story 2 - Search finds text, best match first (Priority: P1)

A reader searches for words that are only in the body of a page and gets that page. Pages with the words in the title come first; `boost` reorders results inside one match group only.

### User Story 3 - Crawlers and agents get complete files (Priority: P2)

A site with a canonical address gets a sitemap, canonical and Open Graph tags, structured data and language alternates. Files the author wrote (`robots.txt`, `llms.txt`, `sitemap.xml`, `skill.md`) are served as they are.

## Parity Contract

| ID | Name | Rule | Source | Check |
| - | - | - | - | - |
| PC-001 | frontmatter `hidden` | out of navigation, search, sitemap, `llms*.txt`; robots `noindex` | pages 4 | unit test |
| PC-002 | frontmatter `noindex` | stays in navigation; otherwise as `hidden` | pages 4 | unit test |
| PC-003 | frontmatter `searchable: false` | out of search only | pages 4 | unit test |
| PC-004 | `hidden` on a group, tab, version, language, product, dropdown | removes it and its pages, as PC-001 | navigation 9 | unit test |
| PC-005 | `searchable: true` on a hidden group or tab | pages stay in search, sitemap and `llms.txt`; no `noindex` | navigation 9 | unit test |
| PC-006 | `seo.indexing: "all"` | hidden and unlisted pages are included everywhere | seo 5.8 | unit test |
| PC-007 | page not in navigation | built at its address, left out of the lists, no `noindex` tag | pages 4 | unit test |
| PC-008 | `boost` on a page or group | multiplies the score; nearest setting wins; never crosses a match group | search 4.3 | unit test and browser |
| PC-009 | `keywords` | found by search, not a title match; `keywords` meta tag | pages 2 | unit test |
| PC-010 | match groups | title; then section heading or exact phrase; then the rest | search 4.3 | browser |
| PC-011 | `hideFooterPagination`, `hideApiMarker` | no previous/next links; no method badge | pages 2 | unit test |
| PC-012 | `related` | list of paths, URLs or `Title: link`; `false` hides it | pages 12 | unit test |
| PC-013 | `.mintignore` and default ignores | not published, not a page, links to it are broken | pages 5 | unit test |
| PC-014 | `/llms.txt` | title, description, agent instructions, `## Docs`, `## OpenAPI Specs`, `## Optional`; links end in `.md`; description cut at 300 characters; default language and version | ai 1.2 | unit test |
| PC-015 | `/llms-full.txt` | every listed page: title, source, description, body; note above 100 KB | ai 1.3 | unit test |
| PC-016 | `/.well-known/llms.txt`, `/.well-known/llms-full.txt` | same content | ai 1.1 | unit test |
| PC-017 | `markdown.instructions` | quoted `## Agent Instructions` in `.md` pages and both files | ai 1.6 | unit test |
| PC-018 | author's `llms.txt`, `llms-full.txt`, `sitemap.xml`, `robots.txt`, `skill.md` | win over the generated file | ai 1.4 | unit test |
| PC-019 | `.mintlify/skills/<name>/SKILL.md`, `skill.md` | `/.well-known/agent-skills/` and `/.well-known/skills/` with their indexes, `sha256:` digest | ai 1.8 | unit test |
| PC-020 | `/sitemap.xml` | listed pages, absolute addresses | ai 1.10 | unit test |
| PC-021 | `/robots.txt` | `Content-Signal` line and the sitemap | ai 1.10 | unit test |
| PC-022 | default meta tags | table of section 5.2 | seo 5.2 | unit test |
| PC-023 | `seo.metatags` < `seo.paths` < frontmatter | longer path wins; `canonical` in `seo.paths` is ignored | seo 5.1 | unit test |
| PC-024 | JSON-LD | one `@graph`; none on `noindex` pages; `seo.organization` | seo 5.5 | unit test |
| PC-025 | `hreflang` | one alternate per language that has the page | seo 5 | unit test |

## Deviations

| ID | What | Mintlify | OpenMint | Reason |
| - | - | - | - | - |
| DV-001 | site address | known to the host | `seo.metatags.canonical`; without it there is no sitemap, canonical link, `og:url`, `hreflang` or JSON-LD | a static build does not know where it will be served, and these need absolute addresses |
| DV-002 | links in `llms*.txt` | absolute | absolute when the address is known, else root-relative | as DV-001 |
| DV-003 | trailing slash | off by default | always | pages are folders with an `index.html`, so the address without a slash is a redirect on most hosts |
| DV-004 | generated `og:image` | a PNG per page | only the image an author sets; `twitter:card` is `summary` without one | needs a rasteriser; deferred |
| DV-005 | generated `skill.md` | written by a hosted model | only the author's files | no model in a build |
| DV-006 | `related` in automatic mode | dashboard switch | only pages with `related` have the section | there is no switch to read |
| DV-007 | `llms.txt` above 100,000 characters | split into `/_llms/` | one file | deferred |
| DV-008 | agent card, MCP documents, API catalog | served | not written | nothing answers behind them on a static host; D13 |
| DV-009 | discovery headers, `Accept` negotiation | sent by the edge | a `<link rel="alternate" type="text/markdown">` in the page | a static host sends its own headers |
| DV-010 | attribution line in Markdown | present | absent | the output is the author's |
| DV-011 | explicit `noindex: true` with `seo.indexing: "all"` | upstream text is ambiguous | `noindex` wins | the page says it does not want to be listed |
| DV-012 | frontmatter `structuredData` | merged into the graph | ignored | needs nested YAML; deferred |
| DV-013 | search | semantic and keyword | keyword | no service to call |
