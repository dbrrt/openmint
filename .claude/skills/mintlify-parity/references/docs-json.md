# docs.json field reference

Scope: the complete configuration surface of `docs.json`, the single site-config file (JSON, at the docs root) that drives theme, branding, chrome (navbar/footer/banner), API settings, SEO, integrations and global content behaviour. The `navigation` key is covered only at top-level shape here; see `references/navigation.md` for its internals.
Authority order: the published JSON Schema (types, enums, required, patterns, limits) beats the prose docs; prose supplies behaviour. Disagreements are flagged as **[docs vs schema]**. "Not stated" means the source gives no value.

Sources: organize/settings, organize/settings-api, organize/settings-appearance, organize/settings-integrations, organize/settings-reference, organize/settings-seo, organize/settings-structure (Mintlify public docs, llms-full export), plus the published `docs.json` JSON Schema (`https://mintlify.com/docs.json`).

## Contents

1. [File, validation and required keys](#1-file-validation-and-required-keys)
2. [Top-level key index](#2-top-level-key-index)
3. [`$schema`, `$ref` splitting, legacy mint.json](#3-schema-ref-splitting-legacy-mintjson)
4. [Identity: theme, version, name, description, public](#4-identity-theme-version-name-description-public)
5. [Colors](#5-colors)
6. [Logo and favicon](#6-logo-and-favicon)
7. [Appearance (light/dark mode)](#7-appearance-lightdark-mode)
8. [Fonts](#8-fonts)
9. [Icons and the icon value type](#9-icons-and-the-icon-value-type)
10. [Background](#10-background)
11. [Styling (eyebrows, LaTeX, code blocks)](#11-styling)
12. [Thumbnails (social previews)](#12-thumbnails)
13. [Navigation (top-level shape only)](#13-navigation-top-level-shape-only)
14. [Navbar](#14-navbar)
15. [Footer](#15-footer)
16. [Banner](#16-banner)
17. [Interaction](#17-interaction)
18. [Contextual menu](#18-contextual-menu)
19. [Redirects](#19-redirects)
20. [Errors (404)](#20-errors-404)
21. [Variables](#21-variables)
22. [Variations](#22-variations)
23. [Packages](#23-packages)
24. [Metadata](#24-metadata)
25. [Markdown export](#25-markdown-export)
26. [SEO](#26-seo)
27. [Search](#27-search)
28. [API](#28-api)
29. [Integrations](#29-integrations)
30. [Per-theme behaviour](#30-per-theme-behaviour)
31. [Examples](#31-examples)
32. [Gaps and conflicts for implementers](#32-gaps-and-conflicts-for-implementers)

---

## 1. File, validation and required keys

- Location: repository root; in a monorepo, the root of the docs directory. One file per site.
- Format: JSON (no comments). Schema `additionalProperties: false` at the root and in virtually every nested object: unknown keys are invalid. An OpenMint implementation should warn (or fail in strict mode) on unknown keys, but note the `$ref` key is the only key the schema lists for `$ref` blocks and is resolved before validation.
- **Required at the root: `theme`, `name`, `colors`, `navigation`.** Inside `colors`, `primary` is required. Everything else is optional.
- The schema is a union of 9 variants, one per theme. Each variant pins `theme` to a constant (`mint`, `maple`, `palm`, `willow`, `linden`, `almond`, `aspen`, `luma`, `sequoia`). The `mint` variant lists all 32 root properties. The other 8 variants list 32 properties as well, but all except `version`/`themeVersion` are references to the shared definitions; the effective property set is identical. So validation = "theme is one of 9 strings" + shared shape.
- Property order in the file is not significant.
- Nested required rules appear in each section below ("req" column). Several fields use `anyOf` string-or-object forms (logo, favicon, fonts, background.image, icon, codeblocks, api.openapi).

Root property list (32): `$schema`, `api`, `appearance`, `background`, `banner`, `colors`, `contextual`, `description`, `errors`, `favicon`, `fonts`, `footer`, `icons`, `integrations`, `interaction`, `logo`, `markdown`, `metadata`, `name`, `navbar`, `navigation`, `public`, `redirects`, `search`, `seo`, `styling`, `theme`, `themeVersion`, `thumbnails`, `variables`, `variations`, `version`.
Additionally documented in prose but **absent from the schema**: `packages` (see section 23) and `$ref` at any level (resolved pre-validation; the schema's root shows `$ref` only as a sibling key name).

## 2. Top-level key index

| Key | Type | Req | Default | Section |
| - | - | - | - | - |
| `$schema` | string (uri) | no | `https://mintlify.com/docs.json` | 3 |
| `theme` | enum string | **yes** | none | 4 |
| `version` | integer 1-2 | no | `1` | 4 |
| `themeVersion` | integer 1-2 (deprecated alias) | no | `1` | 4 |
| `name` | string, minLength 1 | **yes** | none | 4 |
| `description` | string | no | none | 4, 26 |
| `public` | boolean | no | not stated | 4 |
| `colors` | object | **yes** | none | 5 |
| `logo` | string or object | no | none | 6 |
| `favicon` | string or object | no | none | 6 |
| `appearance` | object | no | `default: system`, `strict: false` | 7 |
| `fonts` | object | no | theme default | 8 |
| `icons` | object | no | library `fontawesome` | 9 |
| `background` | object | no | tinted gray | 10 |
| `styling` | object | no | see section | 11 |
| `thumbnails` | object | no | see section | 12 |
| `navigation` | object | **yes** | none | 13 |
| `navbar` | object | no | none | 14 |
| `footer` | object | no | none | 15 |
| `banner` | object | no | none | 16 |
| `interaction` | object | no | theme default | 17 |
| `contextual` | object | no | none | 18 |
| `redirects` | array | no | none | 19 |
| `errors` | object | no | none | 20 |
| `variables` | object (string map) | no | none | 21 |
| `variations` | object | no | none | 22 |
| `packages` | object (docs only) | no | none | 23 |
| `metadata` | object | no | `timestamp: false` | 24 |
| `markdown` | object | no | `schema: true` | 25 |
| `seo` | object | no | see section | 26 |
| `search` | object | no | none | 27 |
| `api` | object | no | none | 28 |
| `integrations` | object | no | none | 29 |

## 3. `$schema`, `$ref` splitting, legacy mint.json

### `$schema`
Type string, format uri, schema default `https://mintlify.com/docs.json`. Editor-only: enables autocomplete/validation; no runtime effect. Must be tolerated (not rejected) by a loader. Recommended as the first key.

### `$ref` splitting (build-time include)
- A `$ref` key with a relative file path may appear in any object, anywhere in `docs.json`. The loader replaces that object by the content of the referenced JSON file before validating.
- Rules: target must be valid JSON; path must be relative and stay inside the project root (no `../../outside` traversal); nested `$ref`s inside referenced files resolve relative to *the referencing file*, not to `docs.json`; circular references are a build error.
- Sibling keys: if the target resolves to an **object**, sibling keys next to `$ref` are shallow-merged on top of the referenced content and win on conflict. If the target resolves to a **non-object** (e.g. an array), siblings are ignored.
- Merge depth (shallow vs deep) is not stated; treat as shallow key override.
- Example: `"navigation": { "$ref": "./config/navigation.json" }`; `"appearance": { "$ref": "./config/appearance.json", "strict": true }`.
- Extension requirement: documented as "a `.json` file".

### Legacy `mint.json`
- `mint.json` is deprecated and superseded by `docs.json`. Upgrade path (CLI-driven): install/update the CLI (`npm i -g mint`, or yarn/pnpm equivalents; `mint update` to refresh), run `mint dev` in the docs repo, which generates `docs.json` from the existing `mint.json`; review the output, then delete `mint.json`.
- The source does not describe the mint.json field mapping. An OpenMint converter would need that from elsewhere; not stated here.

## 4. Identity: theme, version, name, description, public

| Key | Type | Req | Default | Behaviour |
| - | - | - | - | - |
| `theme` | string, one of `mint`, `maple`, `palm`, `willow`, `linden`, `almond`, `aspen`, `sequoia`, `luma` | yes | none | Selects the layout theme (page chrome, nav layout, default fonts, background decorations). Schema models it as `const` per union variant. |
| `version` | integer, min 1, max 2 | no | `1` | Theme generation. Every theme has a version 2; unset means version 1 (the original look). Affects thumbnails, contextual default, fonts fallback (section 30). |
| `themeVersion` | integer, min 1, max 2 | no | `1` | Deprecated alias of `version`. Keeps working; if both are set, `version` wins. |
| `name` | string, minLength 1 | yes | none | Project/org/product name; used in the browser tab title and other places (also the default organization name in structured data, section 26). |
| `description` | string | no | none | Site overview for SEO and AI indexing (schema: "SEO and AEO"). Shown by search engines; AI tools use it to understand site purpose. |
| `public` | boolean | no | not stated | Schema: "whether the documentation is publicly accessible by default". Not described in any of the prose pages in scope. Relevant to access control; semantics for an auth layer are not stated. |

Note: `description` here is site-level; page-level `description` frontmatter is a separate mechanism (not in this file).

## 5. Colors

`colors` (object, required, `additionalProperties: false`).

| Key | Type | Req | Behaviour |
| - | - | - | - |
| `colors.primary` | hex string | yes | Main brand color; emphasis in light mode (varies by theme). If it is the only color given it is used for all color roles. |
| `colors.light` | hex string | no | Emphasis color in dark mode. Buttons use `primary` in light mode and `light` in dark mode. |
| `colors.dark` | hex string | no | Exposed to custom CSS as the variable `--primary-dark`. Not used by built-in buttons. |

Hex pattern (all three, and every color in this file unless stated): `^#([a-fA-F0-9]{6}|[a-fA-F0-9]{3})$` (3- or 6-digit, `#` required; no alpha form). **[docs vs schema]** The schema's own descriptions are inverted for `light`/`dark` ("used primary in dark mode" / "used primary in light mode"); the docs behaviour above is the intended one.

## 6. Logo and favicon

### `logo` (string | object)
- String form: one image path for both modes; schema `minLength: 3`.
- Object form (`additionalProperties: false`): `light` (string, **required**), `dark` (string, **required**), `href` (string, optional).
  - Path including file extension, e.g. `/logo/light.svg`. **[docs vs schema]** the schema's descriptions of which mode each file serves are muddled; docs: `light` is the file shown in light mode, `dark` in dark mode.
  - `href`: click target. Absolute URL, or relative path starting `/`. If absent: logo links to the first page of the current locale for internationalised sites, else to the homepage. (Schema type for href is a plain string "valid path or external link"; docs label it `uri`.)

### `favicon` (string | object)
- String: path with extension, e.g. `/favicon.svg`. Auto-resized to the needed favicon sizes (implementer must generate sizes/formats).
- Object: `light` and `dark`, both **required** strings, no other keys.

## 7. Appearance (light/dark mode)

| Key | Type | Default | Behaviour |
| - | - | - | - |
| `appearance.default` | `system` \| `light` \| `dark` | `system` | Initial mode. `system` follows the OS preference. |
| `appearance.strict` | boolean | `false` | `true` hides the mode toggle, locking users to `default`. |

Also feeds thumbnail appearance on v2 (section 12).

## 8. Fonts

`fonts` is a union of two object forms (both `additionalProperties: false`):

**Form A, single font** (applies everywhere):

| Key | Type | Req | Behaviour |
| - | - | - | - |
| `family` | string | **yes** | Family name. Any Google Fonts family loads automatically without `source`. |
| `weight` | number | no | e.g. 400/700; variable fonts accept fractional (e.g. 550). |
| `source` | string, minLength 1 | no | URL or local path (`/fonts/x.woff2`) for self-hosted fonts. Not needed for Google Fonts. Docs type it `uri`; schema is a plain non-empty string (local paths allowed). |
| `format` | `woff` \| `woff2` | conditional | Required when `source` is set (stated in docs and schema description; the schema does not enforce the dependency structurally). |

**Form B, split fonts**: `heading` (applies to h1-h6) and `body` (body text and rest of page). Each is a Form A object (so `family` required inside each). Neither is required; either may be given alone.

Rules: do not mix. If top-level `family` is set, `heading`/`body` are ignored. Default font varies by theme. Form B has no top-level `family`, so mixing is structurally impossible in the schema; the docs describe it as ignored.

## 9. Icons and the icon value type

### `icons.library`
`icons` object: `library` is **required** inside the object, enum `fontawesome` | `lucide` | `tabler`, default `fontawesome` (schema description and docs agree). Only one library per project; all bare icon names in docs and config must come from it. Per-icon escapes (any library): a URL to a hosted icon, a path to a file in the project, or the object form below.

### Icon value type (reused by tabs, anchors, dropdowns, versions, products, navbar links, contextual custom options, etc.)
`string | object`:
- string: icon name from the configured library; or one single emoji; or URL; or project path. Contextual custom options and navbar docs also mention inline SVG code as accepted in `icon`.
- object (`additionalProperties: false`): `name` (string, **required**), `style` (optional), `library` (optional).
  - `style` enum: `brands`, `duotone`, `light`, `regular`, `sharp-duotone-solid`, `sharp-light`, `sharp-regular`, `sharp-solid`, `sharp-thin`, `solid`, `thin`. Font Awesome styles; meaningless for lucide/tabler.
  - `library` enum: `fontawesome`, `lucide`, `tabler`. Overrides `icons.library` for this one icon.
- **[docs vs schema]** `contextual.options[].icon` is typed as plain `string` in the reference table but the schema reuses the full icon type (string or object).

## 10. Background

`background` object (all optional, `additionalProperties: false`). If no color is set the page background is a gray tinted with the primary color.

| Key | Type | Behaviour |
| - | - | - |
| `background.decoration` | `gradient` \| `grid` \| `windows` | Decorative pattern; theme-specific rendering. Which themes support which pattern is not stated. |
| `background.color.light` | hex | Light-mode page background. |
| `background.color.dark` | hex | Dark-mode page background. |
| `background.image` | string \| `{ light, dark }` | One image for both modes, or per-mode object (`light` and `dark` both **required** in object form). Docs say "path"; schema says "path or URL". |

`background.color` also drives thumbnail background when `thumbnails.surface` is `brand` (v1; section 12).

## 11. Styling

`styling` object, all optional, `additionalProperties: false`.

| Key | Type | Default | Behaviour |
| - | - | - | - |
| `styling.eyebrows` | `section` \| `breadcrumbs` | `section` | Label above the page title: current section name, or the full nav path. |
| `styling.latex` | boolean | auto-detected | Unset: stylesheets are loaded only if LaTeX is detected in content. `true` force-loads; `false` never loads (performance). |
| `styling.codeblocks` | `"system"` \| `"dark"` \| object | `"system"` | See below. |

### `styling.codeblocks` forms
- `"system"`: code block theme follows site light/dark mode.
- `"dark"`: always dark.
- object (`additionalProperties: false`):
  - `theme`: a Shiki theme name string (applied to both modes) **or** `{ "light": <name>, "dark": <name> }` (both required in object form).
  - `languages.custom`: array of strings; paths (relative to docs root) to JSON files each describing a custom Shiki language in TextMate grammar format.
- **[docs vs schema]** Docs also say `codeblocks` may be "a Shiki theme name string" directly. The schema only allows the two literals `system`/`dark` as strings; a bare theme name must be wrapped as `{ "theme": "dracula" }`. The schema (via a `not: {}` arm) forbids any other bare string.
- Shiki theme enum (schema, closed list of 59): `andromeeda`, `aurora-x`, `ayu-dark`, `catppuccin-frappe`, `catppuccin-latte`, `catppuccin-macchiato`, `catppuccin-mocha`, `dark-plus`, `dracula`, `dracula-soft`, `everforest-dark`, `everforest-light`, `github-dark`, `github-dark-default`, `github-dark-dimmed`, `github-dark-high-contrast`, `github-light`, `github-light-default`, `github-light-high-contrast`, `gruvbox-dark-hard`, `gruvbox-dark-medium`, `gruvbox-dark-soft`, `gruvbox-light-hard`, `gruvbox-light-medium`, `gruvbox-light-soft`, `houston`, `kanagawa-dragon`, `kanagawa-lotus`, `kanagawa-wave`, `laserwave`, `light-plus`, `material-theme`, `material-theme-darker`, `material-theme-lighter`, `material-theme-ocean`, `material-theme-palenight`, `min-dark`, `min-light`, `monokai`, `night-owl`, `nord`, `one-dark-pro`, `one-light`, `plastic`, `poimandres`, `red`, `rose-pine`, `rose-pine-dawn`, `rose-pine-moon`, `slack-dark`, `slack-ochin`, `snazzy-light`, `solarized-dark`, `solarized-light`, `synthwave-84`, `tokyo-night`, `vesper`, `vitesse-black`, `vitesse-dark`, `vitesse-light`, `css-variables`. (`css-variables` is Shiki's CSS-var theme, useful for fully custom CSS.)

## 12. Thumbnails

`thumbnails` generates the social-preview (og:image style) card for each page. Object, all optional, `additionalProperties: false`.

| Key | Type | Default | Behaviour |
| - | - | - | - |
| `thumbnails.preset` | `classic` \| `headline` \| `minimal` \| `ruled` \| `split` \| `sheet` \| `frame` | v1: none (original stacked layout); v2: `ruled` | Layout. v1 presets: `classic` (logo top-left, title+description below), `headline` (title/description on top, logo bottom-right), `minimal` (centered text, logo in bottom panel). v2 presets: `ruled` (logo + eyebrow above a rule, text at bottom, primary-color bar on bottom edge), `split` (text left, logo in primary-tinted panel right), `sheet` (logo on tinted top band, text on a sheet below), `frame` (primary-color border, logo+eyebrow top, text bottom). On v1, an unset or v2-only preset falls back to the original layout. On v2, v1 presets (`classic`, `headline`, `minimal`) and unknown values render as `ruled`. With any preset the eyebrow is always monospace. |
| `thumbnails.appearance` | `light` \| `dark` | site color scheme | v1: follows `colors`. v2: `appearance.default` if it is `light`/`dark`; else light; with a `thumbnails.background` image, light if the primary color is light else dark. |
| `thumbnails.surface` | `brand` \| `neutral` | `brand` | Only with a preset. `brand`: background and glow tinted with the primary hue (uses `background.color` if set). `neutral`: site background, no glow. **Ignored on v2.** |
| `thumbnails.background` | string | none | Relative path or absolute URL image. On presets it replaces the surface color/glow. On v2 it fills the card edge to edge and every layout drops decorative lines, bars, frame and tinted/raised panels, keeping text and logo positions. |
| `thumbnails.fonts.family` | string | | **Required** when `fonts` object present. Google Fonts name, or the name of your self-hosted font when `source` set. |
| `thumbnails.fonts.source` | string | | URL or path of font file. Failed load falls back to default font. |
| `thumbnails.fonts.format` | `woff` \| `ttf` \| `otf` | | Required with `source`. **`woff2` is not supported** for thumbnails (note: differs from site `fonts.format`, which allows `woff2` but not `ttf`/`otf`). |
| `thumbnails.eyebrow.source` | `group` \| `tab` \| `dropdown` \| `anchor` \| `language` \| `product` \| `version` \| `item` \| `none` | `group` | Navigation level whose name becomes the label; if the page is not inside that level, the group name is used. `none` hides it. |
| `thumbnails.eyebrow.style` | `plain` \| `bar` \| `pill` | per preset: `classic`=`bar`, `headline`=`pill`, `minimal`=`plain` | How the eyebrow is drawn on presets. Ignored on v2. |
| `thumbnails.eyebrow.color` | hex | derived from theme colors (schema: primary) | Eyebrow color on presets. |

Thumbnail font fallback on v2 when `thumbnails.fonts` unset: site `fonts.heading`/`fonts.body`, then the theme's own fonts (Almond, Linden, Willow), then Inter. Self-hosted `woff2` site fonts are replaced by Inter in thumbnails.

### Per-page and per-section overrides
- Page frontmatter key `thumbnail: { ... }`; and a `thumbnail` object on a navigation group, tab, anchor, dropdown, product, version, language or menu item.
- Override object keys (all optional, strict): `preset` (same enum), `appearance` (`light`|`dark`), `surface` (`neutral`|`brand`), `background` (string), `eyebrow` (string).
- In an override `eyebrow` is the **literal text** (not a source), `""` hides it; `background: ""` removes an inherited background. Eyebrow `source`/`style`/`color` are site-wide only. `surface` is ignored in overrides on v2.
- Resolution is per key: page frontmatter, then nearest navigation ancestor that sets the key, then `thumbnails`. Invalid override values are ignored and the next layer is used.

## 13. Navigation (top-level shape only)

`navigation` is **required**, an object. Schema: a union of 8 variants; each requires exactly one primary container key, and these are mutually exclusive roots:

| Container key (one required per variant) | Type |
| - | - |
| `products` | array of products |
| `languages` | array of languages |
| `versions` | array of versions |
| `tabs` | array of tabs |
| `dropdowns` | array of dropdowns |
| `anchors` | array of anchors |
| `groups` | array of groups |
| `pages` | array of strings or group objects |

Optional siblings allowed on every variant: `global` (object; see below), `directory` (`none` | `accordion` | `card`; layout for auto-listing children of group root pages, inherited recursively, descendants may override), and `graphql`, `mcp`, `sdk`. **[docs vs schema]** `graphql`, `mcp`, `sdk` appear in the schema but are defined as `not: {}` (never valid in this schema version) and are undocumented; do not implement.

Containers nest: the container hierarchy in the schema is products > languages > versions > tabs > dropdowns > anchors > groups > pages (each level may contain the levels below it; the exact permitted nestings are in `references/navigation.md`). Groups additionally take `boost` (number, search ranking multiplier inherited from nearest ancestor group; >1 promotes, 0-1 demotes) and `thumbnail` (section 12).

`navigation.global` (object, optional): navigation switchers shown on every page and locale. Keys: `tabs`, `anchors`, `dropdowns`, `languages`, `versions`, `products`. Each entry is an *external/link-only* item (does not own pages):

| Global array | Entry keys (req marked *) |
| - | - |
| `tabs` | `tab`*(string min 1), `icon`, `hidden`(bool), `href`*(string) |
| `anchors` | `anchor`*(min 1), `icon`, `color`{`light`,`dark` hex}, `hidden`, `href`* |
| `dropdowns` | `dropdown`*(min 1), `icon`, `description`, `color`{light,dark}, `hidden`, `href`* |
| `languages` | `language`*(code enum, see below), `default`(bool), `hidden`, `href`* |
| `versions` | `version`*(min 1), `icon`, `default`, `tag`, `hidden`, `href`* |
| `products` | `product`*, `description`, `icon`, `color`{light,dark}, `hidden`, `href`* |

Language codes (enum): `am ar bg bho bn ca cn cs da de el en es et fi fil fr fr-CA ga gu ha he hi hr hu id is it ja ja-JP jp kn ko lb lt lv ml mr mt nb nl no pl pt pt-BR ro ru sk sl sr sv sw ta te th tr uk uz vi zh zh-CN zh-Hans zh-Hant zh-TW`. Regional variants: any code except `cn`/`jp` plus an ISO 3166-1 alpha-2 region (`en-GB`, `es-MX`, `de-CH`) and `es-419`. ISO 639-1 plus `bho`, `fil` (639-2).

Per-language extras inside `navigation.languages[]`: besides `language`, `default`, `hidden`, each language entry may carry its own `banner`, `footer` and `navbar` objects (same shapes as sections 14-16) that replace the global ones for that locale.
Version entries in `navigation.versions[]`: `version`*, `default` (first entry is default if none flagged), `basePath` (folder holding that version's pages, `""` = site root; set distinct paths so links stay in-version), `tag` (badge text such as "Latest"), `icon`.

See `references/navigation.md` for page/group/tab semantics.

## 14. Navbar

`navbar` object (strict). Also usable per language (section 13).

### `navbar.links` (array)
Each item is one of three shapes:

| Variant | Keys | Req |
| - | - | - |
| GitHub | `type: "github"`, `href`, `label`, `icon` | `type`, `href` |
| Discord | `type: "discord"`, `href`, `label`, `icon` | `type`, `href` |
| Standard | `href`, `label`, `icon`, `type` (any string) | `href`, `label` |

Behaviour: `github` shows the repo's star count (href must be a GitHub repository URL); `discord` shows the server's online-user count (href must be a Discord invite URL). For these two, `label` is optional; if omitted it is generated from the live API data (an implementation must fetch counts, or hide them when offline/self-hosted). Standard links require `label`. `href`: absolute URL or relative path starting `/`. `icon`: icon value type (section 9).
**[docs vs schema]** Docs table says `type` is `github`|`discord` and omitted for standard links; the schema's standard variant accepts any string for `type`.

### `navbar.primary` (object; one of three)
| `type` | Required keys | Notes |
| - | - | - |
| `button` | `type`, `label`, `href` | standard CTA button |
| `github` | `type`, `href` (`label` optional) | repo link with star count |
| `discord` | `type`, `href` (`label` optional) | invite link with online count |

## 15. Footer

`footer` object (strict). Also per language.

- `footer.socials`: object; keys restricted to: `x`, `website`, `facebook`, `youtube`, `discord`, `slack`, `github`, `linkedin`, `instagram`, `hacker-news`, `medium`, `telegram`, `twitter`, `x-twitter`, `earth-americas`, `bluesky`, `threads`, `reddit`, `podcast`. Values must be valid URIs. Order of rendering not stated (assume key order).
- `footer.links`: array, **minItems 1, maxItems 4** (max 4 columns). Each column (strict): `header` (string, minLength 1, optional) and `items` (array, **required**, minItems 1) of `{ label (string, min 1, required), href (string, required) }`. Docs call href a URL; schema allows any string.

## 16. Banner

`banner` object, site-wide strip at top of every page. Also per language.

| Key | Type | Req | Default | Behaviour |
| - | - | - | - | - |
| `banner.content` | string, minLength 1 | **yes** (if `banner` present) | | Text; basic MDX inline formatting (links, bold, italic) only. No custom components. |
| `banner.dismissible` | boolean | no | `false` | Shows a dismiss control on the right. Persistence of dismissal not stated. |
| `banner.type` | `info` \| `warning` \| `critical` | no | `info` | `info`: primary brand color; `warning`: amber; `critical`: red. |
| `banner.color` | `{ light?, dark? }` hex | no | none | Custom background; overrides `type`. Text is always white, so choose dark enough backgrounds. A bare hex string is invalid. |

## 17. Interaction

`interaction.drilldown` (boolean, default: theme default). `true`: clicking a nav group navigates to its first page as it expands. `false`: only expand/collapse. Unset: groups navigate to first page except in the navigation menu on small screens.

## 18. Contextual menu

AI/page-actions menu. `contextual` object (strict); **`options` required** if the object is present. Only active on preview and production deployments (not local dev) in Mintlify.

| Key | Type | Req | Default | Behaviour |
| - | - | - | - | - |
| `contextual.options` | array of enum string or custom object | yes | none | The first entry is the default (primary) action. |
| `contextual.display` | `header` \| `toc` | no | `toc` on `willow` with `version: 2`, else `header` | `header`: menu in the page header; `toc`: in the table-of-contents sidebar. |

Built-in option values and actions: `copy` (copy page as Markdown), `view` (open page Markdown in a new tab), `assistant` (open AI assistant with page context), `download-pdf` (page as PDF), `download-spec` (OpenAPI specs: one file, or zip if many), `chatgpt`, `claude`, `perplexity`, `grok`, `aistudio` (send page to that tool), `devin` (send page to Devin), `windsurf` (open Devin Desktop with page context), `mcp` (copy MCP server URL), `add-mcp` (add MCP server to user config), `cursor`, `vscode`, `devin-mcp` (install docs MCP server in that tool). Several (`assistant`, the MCP ones, `download-pdf`) depend on hosted Mintlify features; an OpenMint build may omit or stub them.

Custom option (strict): `title`* string, `description`* string, `icon` (icon type), `href`* string **or** `{ base: string (req), query: [{ key, value }] }` (array of key/value pairs, both required). Placeholders in href/query values: `$page` (current page content), `$path` (current page path), `$mcp` (MCP server URL).

## 19. Redirects

`redirects`: array of objects (strict).

| Key | Type | Req | Default | Behaviour |
| - | - | - | - | - |
| `source` | string | yes | | Path to match, e.g. `/old-page`. |
| `destination` | string | yes | | Target path (or URL), e.g. `/new-page`. |
| `permanent` | boolean | no | `true` | `true` responds HTTP 308; `false` responds 307. |

Pattern/wildcard syntax, matching order and query-string handling are not stated on these pages.

## 20. Errors (404)

`errors` object (strict). Schema: `errors` requires the `404` key when `errors` is present.

| Key | Type | Default | Behaviour |
| - | - | - | - |
| `errors.404.redirect` | boolean | `true` when `errors.404` is set | `true`: unknown paths redirect to the home page. `false`: render a 404 page. If `errors.404` is not set at all, missing pages show the 404 page (no redirect). |
| `errors.404.title` | string | built-in | Custom 404 title. |
| `errors.404.description` | string | built-in | Custom description; MDX allowed (links, bold, italic, custom components). |

## 21. Variables

`variables`: object whose values are all strings (`additionalProperties: {type: string}`).

- Placeholder syntax in MDX content: `{{variableName}}`; replaced at build time.
- Names are case-sensitive; exact match required (`{{app-name}}` does not match `appName`). **[docs conflict on allowed characters]** settings-structure: letters, digits and hyphens; settings-reference: letters, digits, underscores, periods and hyphens. The schema does not restrict names. Accept the wider set.
- One value per name for the whole site (no per-page scoping).
- Undefined placeholder: build succeeds and the literal `{{name}}` text is rendered; `mint validate` is the tool that reports undefined variables.
- Values are sanitized against XSS.
- Scope: MDX page bodies and snippets only. Not applied to frontmatter (`title`, `description`), `docs.json` itself, OpenAPI spec files (`.yaml`/`.yml`/`.json`), or other static assets.

## 22. Variations

Schema-only (no prose in scope). `variations` object, strict, **`options` required**: array (minItems 1) of `{ id (string, min 1, required), label (string, min 1, required) }`, strict. "Variation options in display order. The first option is the default." Purpose per schema: a documentation content variation, with a stable identifier and a display label. How content selects a variation (frontmatter/components) is not stated here.

## 23. Packages

Documented in the settings reference but **not in the JSON Schema**. Enables importing components from npm packages in MDX pages/snippets ("third-party libraries"). Adding the key, even `{}`, turns the feature on. Requires `package-lock.json` or `pnpm-lock.yaml` beside `docs.json`.

| Key | Type | Default | Behaviour |
| - | - | - | - |
| `packages.css` | array of string | none | Compiled CSS files shipped by packages, as paths inside installed packages (e.g. `@acme/ui/dist/styles.css`). |
| `packages.provider` | string | none | Path to a snippet exporting a `Provider` component that wraps each package component (e.g. `/snippets/provider.jsx`). |
| `packages.registries` | object (scope -> URL) | none | npm registry URL per scope, e.g. `{ "@acme": "https://npm.acme.com/" }`. |
| `packages.ssr` | boolean | `true` | Render package components to HTML at deploy time. |

Because the schema forbids unknown root keys, a strict validator based on the published schema will reject `packages`; an OpenMint schema should add it.

## 24. Metadata

`metadata.timestamp` (boolean, default `false`). When on, every page shows a last-modified date. Source of the date: for Git-backed projects, the date of the last commit touching the page's source file; falls back to the latest deployment time if no commit date is available. Per-page override via frontmatter: docs reference both `lastUpdatedDate` (overrides the computed date) and `timestamp` (toggles display) in different pages; precisely which is authoritative is **ambiguous** (see section 32). Frontmatter itself is out of scope here.

## 25. Markdown export

`markdown` controls the Markdown served to AI tools/agents (page `.md` variants, `llms.txt`, `llms-full.txt`).

| Key | Type | Default | Behaviour |
| - | - | - | - |
| `markdown.schema` | boolean | `true` | Include the relevant OpenAPI/AsyncAPI spec fragment in the Markdown of API reference pages. |
| `markdown.instructions` | string or array of strings | none | Custom agent instructions appended to the Markdown of every page and to `llms.txt` and `llms-full.txt`; arrays are joined with line breaks (schema: "rendered as separate lines"). Added in addition to the platform's default guidance. Content is arbitrary; sanitise accordingly. |

## 26. SEO

`description` (root, string) feeds meta description and AI indexing. `seo` object (strict):

| Key | Type | Default | Behaviour |
| - | - | - | - |
| `seo.indexing` | `navigable` \| `all` | `navigable` | `navigable`: only pages listed in `navigation` are indexable; `all`: every page, including those not in navigation. (Implementation: emit `noindex`/exclude from sitemap for unlisted pages in `navigable` mode.) |
| `seo.metatags` | object, string values minLength 1 | none | Key/value meta tags added to every page, e.g. `og:site_name`, `twitter:card`. |
| `seo.paths` | array of `{ path, metatags }` (both required) | none | Folder-scoped meta tags. `path`: folder relative to docs root, minLength 1, no leading/trailing slash (e.g. `guides/v2`); each path appears once. `metatags`: string values, non-empty. |
| `seo.organization` | object (strict) | derived | Publisher entity in JSON-LD structured data on every page. Keys: `id` (uri; default `<site origin>/#organization`), `name` (min 1; default site `name`), `legalName` (min 1), `url` (uri), `logo` (uri; default the docs logo), `sameAs` (array of uri). If omitted entirely, derived from site name, logo and URL. |
| `seo.trailingSlash` | boolean | `false` | Use trailing-slash URLs in canonical tags, `og:url`, sitemap, and generated internal links. Does **not** change page routing. |

Meta-tag precedence (low to high): `seo.metatags` < matching `seo.paths` entries (longer path beats shorter when several match) < page frontmatter. `seo.paths` match URL paths, so a translated tree needs its own entries (`guides/v1` does not cover `es/guides/v1`). A `canonical` key inside `seo.paths[].metatags` is ignored; set canonical site-wide in `seo.metatags` or per page in frontmatter.

## 27. Search

`search.prompt` (string, no default): placeholder text of the empty search bar. Ranking is influenced by `navigation.groups[].boost` (section 13). Search index/engine behaviour is not specified in this config.

## 28. API

`api` object (strict). Controls OpenAPI/AsyncAPI-generated pages, the playground and example code.

### Spec sources

| Key | Type | Behaviour |
| - | - | - |
| `api.openapi` | string \| array \| object | One of: (a) a path or URL (minLength 1); (b) an array whose items are each a string or an object; (c) a single object. |
| `api.asyncapi` | string \| array \| object | (a) path/URL (minLength 1); (b) array of strings; (c) object `{ source, directory }`. |

`openapi` object form (strict): `source` (string min 1, **required**), `directory` (string; folder to search for spec files, **no leading slash**), `slug` (`summary` \| `operationId`, schema-only: what the last segment of generated endpoint slugs derives from; `summary` default kebab-cases the operation summary; `operationId` kebab-cases operationId and falls back to summary; directory and tag folders unaffected), `overlays` (array of path/URL strings, OpenAPI Overlay documents applied in order; an empty array disables all overlays for that spec, including auto-discovered ones).
`asyncapi` object form (strict): `source` (required), `directory`.
Specs may be local paths (relative to the docs root) or absolute URLs. Array items in `openapi` may mix strings and objects.

### Playground, params, display

| Key | Type | Default | Behaviour |
| - | - | - | - |
| `api.playground.display` | `interactive` \| `simple` \| `none` \| `auth` | `interactive` | `interactive`: full request builder; `simple`: no request builder; `none`: hidden; `auth`: shown only to authenticated users. |
| `api.playground.proxy` | boolean | `true` | Route playground requests through a proxy server (works around CORS). |
| `api.playground.credentials` | boolean | `false` | When `proxy` is `false`, send cookies/auth headers on cross-origin requests. No effect when `proxy` is `true`. |
| `api.params.expanded` | `all` \| `closed` | `closed` | Expand all parameters by default. |
| `api.params.post` | array of string | none | OpenAPI field keys rendered as "post pills" next to every parameter name (reference pages and playground). Rendering per key: string value renders verbatim; `true` renders the key name; `false`, `null`, empty string render nothing; number renders stringified; array of strings/numbers renders one pill per element; objects and other types are skipped. Use for `nullable`, `x-internal`, vendor extensions. |
| `api.optional` | `collapsed` \| `expanded` \| `static` | `collapsed` | Optional request-field display in the playground (required fields always first): `collapsed` hides them behind an expand control per section; `expanded` shows them with the collapse control still available; `static` always shows them after required ones with no control. |
| `api.url` | `full` | none | `full`: always show the complete base URL in the endpoint header. Unset: shown only when more than one base URL exists (server selector). |

### Examples

| Key | Type | Default | Behaviour |
| - | - | - | - |
| `api.examples.languages` | array of string | none | Languages for autogenerated snippets (language list and aliases live on the code-examples page, out of scope). |
| `api.examples.defaults` | `required` \| `all` | `all` | Whether generated examples include optional parameters. |
| `api.examples.prefill` | boolean | `false` | Prefill playground fields with spec example values. |
| `api.examples.autogenerate` | boolean | `true` | Generate snippets from the spec. `false`: only hand-written samples appear (OpenAPI `x-codeSamples`, or `<RequestExample>` in MDX). |

### MDX-defined API pages

| Key | Type | Behaviour |
| - | - | - |
| `api.mdx.auth.method` | `bearer` \| `basic` \| `key` \| `cobo` | Auth scheme for requests from MDX-defined endpoints. (`cobo` is a vendor-specific value, no explanation in source.) |
| `api.mdx.auth.name` | string | Auth parameter name (header/key name). |
| `api.mdx.server` | string (uri) \| array of strings (uri) | Base URL(s) prepended to relative paths in page-level `api` frontmatter; unused when frontmatter holds a full URL. |

## 29. Integrations

`integrations` object (strict; unknown integration keys rejected). Each child is an object with the fields below. All integrations are client-side script injections or config values, so an OpenMint build can implement them as script/tag injection. No defaults other than those listed.

### Analytics
| Key | Fields (req*) | Constraints / defaults |
| - | - | - |
| `adobe` | `launchUrl`* | string uri |
| `amplitude` | `apiKey`* | string |
| `clarity` | `projectId`* | string |
| `fathom` | `siteId`* | string |
| `ga4` | `measurementId`* | string, pattern `^G` (must begin with `G`) |
| `gtm` | `tagId`* | string, pattern `^G` per schema and docs. **[docs vs schema]** GTM container IDs normally start `GTM-`; the published pattern is only `^G`, which still matches. |
| `heap` | `appId`* | string |
| `hightouch` | `writeKey`*, `apiHost` | strings |
| `hotjar` | `hjid`*, `hjsv`* | strings (site ID, script version) |
| `logrocket` | `appId`* | string |
| `mixpanel` | `projectToken`*, `region`, `options` | `region` enum `us` \| `eu` \| `in`, default `us`; `options` free-form object passed to the Mixpanel SDK init (e.g. `record_sessions_percent`, `record_heatmap_data`) |
| `pirsch` | `id`* | string |
| `plausible` | `domain`*, `server` | `server` only when self-hosting |
| `posthog` | `apiKey`*, `apiHost`, `sessionRecording`, `cookieless` | `apiKey` pattern `^phc_`; `apiHost` uri (required in practice for self-hosted PostHog); `sessionRecording` boolean default `true`; `cookieless` enum `always` \| `on_reject` (docs type it plain string; schema enum) - requires cookieless mode enabled in the PostHog project |
| `segment` | `key`*, `cdnUrl` | `cdnUrl` default `https://cdn.segment.com`; docs: must be HTTPS with no query/fragment (schema only says uri) |

### Chat and support
| Key | Fields | Constraints |
| - | - | - |
| `frontchat` | `snippetId`* | string, minLength 6 |
| `intercom` | `appId`* | string, minLength 6 |

### Data enrichment
| Key | Fields | Constraints |
| - | - | - |
| `clearbit` | `publicApiKey`* | string |
| `koala` | `publicApiKey`* | string, schema minLength 2 (not stated in docs) |

### Privacy / consent
| Key | Fields | Constraints / defaults |
| - | - | - |
| `onetrust` | `domainScript`*, `categoryId`, `scriptSource` | `domainScript` min 1; `categoryId` min 1, default `C0002` (the category gating analytics); `scriptSource` uri, default `https://cdn.cookielaw.org/scripttemplates/otSDKStub.js`. **Configuring OneTrust suppresses the built-in consent banner.** |
| `transcend` | `bundleId`*, `analyticsPurpose` | `bundleId` pattern `^[a-zA-Z0-9_-]+$`; `analyticsPurpose` string, min 1, max 100, default `Analytics` (the purpose that gates analytics and feedback) |

### Platform settings
| Key | Fields | Behaviour |
| - | - | - |
| `telemetry.enabled` | boolean | Mintlify telemetry on/off. **`false` also disables the on-page feedback features** (they are hidden). Default not stated. |
| `cookies.key`, `cookies.value` | strings | Cookie key name and value for the site's cookie setting; purpose beyond that not stated. |

Interplay: consent managers (`onetrust`, `transcend`) gate analytics scripts and feedback. Self-hosting note: telemetry and feedback are Mintlify-platform features; an OpenMint build decides its own equivalents.

## 30. Per-theme behaviour

Themes: `mint`, `maple`, `palm`, `willow`, `linden`, `almond`, `aspen`, `sequoia`, `luma`. The config *schema* is identical across all themes; differences are only in rendering. Documented differences:

| Setting | Theme/version-dependent behaviour |
| - | - |
| `fonts` | Default font varies by theme. Almond, Linden and Willow have their own theme fonts (used as thumbnail fallback on v2). |
| `background.decoration` | `gradient`, `grid`, `windows` are "decorative patterns for your theme"; per-theme availability not stated. |
| `colors.*` | "Colors appear differently across themes"; primary emphasis varies by theme. |
| `contextual.display` | Default `toc` on `willow` + `version: 2`; `header` everywhere else. |
| `interaction.drilldown` | Default is theme-dependent (values not stated). |
| `thumbnails.*` | Presets depend on `version` (1 vs 2), not on theme name. |
| `version` | Every theme supports 2. Omitted = 1. |

Everything else is theme-independent as far as the source says. An OpenMint theme system needs per-theme defaults for: font family, decoration support, drilldown default, contextual placement.

## 31. Examples

Minimum valid `docs.json` (the four required keys; `$schema` optional but recommended):

```json
{
  "$schema": "https://mintlify.com/docs.json",
  "theme": "mint",
  "name": "Acme",
  "colors": { "primary": "#0D9373" },
  "navigation": { "pages": ["index"] }
}
```

Fuller example (original, exercising most sections):

```json
{
  "$schema": "https://mintlify.com/docs.json",
  "theme": "maple",
  "version": 2,
  "name": "Acme Platform",
  "description": "Developer documentation for the Acme platform and API.",
  "colors": { "primary": "#2563EB", "light": "#60A5FA", "dark": "#1D4ED8" },
  "logo": { "light": "/logo/acme-light.svg", "dark": "/logo/acme-dark.svg", "href": "https://acme.example" },
  "favicon": "/favicon.svg",
  "appearance": { "default": "system", "strict": false },
  "fonts": { "heading": { "family": "Sora", "weight": 600 }, "body": { "family": "Inter" } },
  "icons": { "library": "lucide" },
  "background": { "decoration": "grid", "color": { "light": "#FAFAFA", "dark": "#0B0F19" } },
  "styling": {
    "eyebrows": "breadcrumbs",
    "latex": false,
    "codeblocks": { "theme": { "light": "github-light", "dark": "github-dark" } }
  },
  "thumbnails": { "preset": "split", "eyebrow": { "source": "tab" } },
  "navigation": {
    "tabs": [
      { "tab": "Guides", "groups": [ { "group": "Start", "pages": ["index", "quickstart"] } ] },
      { "tab": "API", "openapi": "openapi/v1.yaml" }
    ],
    "global": { "anchors": [ { "anchor": "Status", "icon": "activity", "href": "https://status.acme.example" } ] }
  },
  "navbar": {
    "links": [ { "type": "github", "href": "https://github.com/acme/platform" }, { "label": "Blog", "href": "https://acme.example/blog" } ],
    "primary": { "type": "button", "label": "Sign up", "href": "https://acme.example/signup" }
  },
  "footer": {
    "socials": { "x": "https://x.com/acme", "github": "https://github.com/acme" },
    "links": [ { "header": "Company", "items": [ { "label": "About", "href": "https://acme.example/about" } ] } ]
  },
  "banner": { "content": "Acme v2 is out. [Read the changelog](/changelog)", "type": "info", "dismissible": true },
  "interaction": { "drilldown": true },
  "contextual": { "options": ["copy", "view", "claude", "chatgpt"], "display": "header" },
  "redirects": [ { "source": "/docs/start", "destination": "/quickstart" } ],
  "errors": { "404": { "redirect": false, "title": "Not found", "description": "That page moved. [Go home](/)." } },
  "variables": { "api-url": "https://api.acme.example", "sdk-version": "2.1.0" },
  "metadata": { "timestamp": true },
  "markdown": { "schema": true, "instructions": "Prefer the Acme CLI over raw HTTP calls." },
  "seo": { "indexing": "navigable", "metatags": { "og:site_name": "Acme Docs" }, "trailingSlash": false },
  "search": { "prompt": "Search Acme docs..." },
  "api": {
    "openapi": "openapi/v1.yaml",
    "playground": { "display": "interactive", "proxy": true },
    "params": { "expanded": "closed", "post": ["nullable"] },
    "examples": { "languages": ["curl", "python"], "defaults": "required", "autogenerate": true }
  },
  "integrations": { "plausible": { "domain": "docs.acme.example" } }
}
```

(The `tabs` entry with `openapi` illustrates a navigation-level spec reference; its legality is defined in `references/navigation.md`.)

## 32. Gaps and conflicts for implementers

1. **`packages`** is documented but missing from the schema; schema `additionalProperties: false` would reject it.
2. **`navigation.graphql|mcp|sdk`** exist as keys but are `not: {}` (always invalid) and undocumented.
3. **`public`**: schema only; no semantics in the prose.
4. **`variations`**: schema only; selection mechanism undocumented here.
5. **`codeblocks`** bare theme-name string: docs allow, schema does not (wrap in `{theme}`).
6. **`colors.light`/`dark`** schema descriptions are inverted versus the docs; follow the docs.
7. **Variable-name charset** differs between two docs pages; schema has no restriction.
8. **Timestamp frontmatter key** is named `lastUpdatedDate` in one page and `timestamp` in others.
9. **Redirect matching** semantics (wildcards, params, query strings, order, loops) not stated.
10. **mint.json field mapping** not stated, only the CLI upgrade procedure.
11. **`interaction.drilldown`** per-theme defaults not stated.
12. **`api.examples.languages`** valid values are on another page (not in scope).
13. **`api.mdx.auth.method: cobo`** unexplained.
14. **Hex patterns** forbid 8-digit/alpha and named colors everywhere colors are validated.
15. Several docs types say `uri` where schema is a plain string (logo.href, fonts.source, footer link href, navigation href); accept relative paths and absolute URLs.
16. `integrations.gtm.tagId` pattern `^G` is looser than real GTM IDs (`GTM-...`); `ga4` pattern `^G` likewise.
17. Defaults for `integrations.telemetry.enabled`, `banner` dismissal persistence, `public` are not stated.
