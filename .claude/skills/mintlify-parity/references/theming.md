# Theming and customization

Scope: how a site's look is configured and extended: theme and theme version, colour model, appearance modes, background, styling options, icon library, fonts, logo/favicon, thumbnails, custom CSS/JS, and the selectors exposed for custom CSS.
Sources: /customize/themes, /customize/fonts, /customize/custom-scripts, /customize/upgrade-theme, /organize/settings-appearance (plus the `packages`/code-theme overlap with /create/code and /customize/third-party-libraries).

## Contents

1. Settings overview
2. Themes and versions
3. Theme version 2 upgrade: what changes
4. Colour model
5. Appearance modes
6. Background
7. `styling`
8. Icons
9. Fonts
10. Logo and favicon
11. Thumbnails
12. Custom CSS
13. Custom JavaScript and runtime API
14. Tailwind and `className`
15. Per-page `<style>`
16. Selectors: layout regions (`data-layout-item`)
17. Selectors: components (`data-component-item`)
18. Other hooks: data attributes and CSS variables
19. Version 1 -> 2 selector map
20. Gaps and ambiguities
21. Observed theme anatomy

---

## 1. Settings overview (all in `docs.json`)

| Key | Type | Required | Default | Notes |
| - | - | - | - | - |
| `theme` | enum | yes | none | `mint`, `maple`, `palm`, `willow`, `linden`, `almond`, `aspen`, `sequoia`, `luma` |
| `version` | number `1` or `2` | no | `1` when unset | `themeVersion` is a deprecated alias; if both set, `version` wins |
| `name` | string | yes | none | project name; browser tab title and other places |
| `colors` | object | yes | none | `primary` required; `light`, `dark` optional |
| `logo` | string or object | no | none | see section 10 |
| `favicon` | string or object | no | none | see section 10 |
| `appearance` | object | no | `{default:"system", strict:false}` | section 5 |
| `fonts` | object | no | theme-dependent | section 9 |
| `icons` | object | no | `library` = `fontawesome` | section 8 |
| `background` | object | no | none | section 6 |
| `styling` | object | no | see section 7 | |
| `thumbnails` | object | no | see section 11 | |
| `packages` | object | no | off | npm packages feature (see markdown-and-code.md) |

Schema URL used by the examples: `https://mintlify.com/docs.json` (`$schema`).

Example (fictional):

```json
{
  "$schema": "https://mintlify.com/docs.json",
  "theme": "maple", "version": 2, "name": "Acme",
  "colors": { "primary": "#3B82F6", "light": "#93C5FD", "dark": "#1D4ED8" },
  "logo": { "light": "/logo/light.svg", "dark": "/logo/dark.svg" },
  "appearance": { "default": "system" },
  "fonts": { "family": "Inter" },
  "icons": { "library": "lucide" },
  "background": { "decoration": "gradient" }
}
```

---

## 2. Themes and versions

Every theme exists in two versions. Version 2 has a new layout, navigation, search, assistant and components. New sites use v2; a site with no `version` is v1. v1 sites remain supported but new features target v2 only.

| `theme` | Documented character / layout |
| - | - |
| `mint` | classic layout: tabs in the top bar, navigation sidebar, table of contents |
| `maple` | modern, clean look aimed at AI and SaaS products |
| `palm` | full-width layout with navigation and settings in the sidebar, for large product docs |
| `willow` | content on a card, serif headings, focused reading |
| `linden` | monospace type and a guide-lined navigation tree, retro terminal feel |
| `almond` | content in a floating card beside the sidebar |
| `aspen` | structured layout with logo, tabs and sidebar aligned, for complex navigation |
| `sequoia` | blueprint grid, square corners, hairline dividers, numbered table of contents |
| `luma` | soft, rounded navigation with centred tabs |

Default font varies per theme; which fonts each theme ships is not stated except that almond, linden and willow have their own theme fonts (used as thumbnail fallbacks).

Implementer note: themes are largely layout-and-chrome presets over shared tokens (`--primary*`, `--gray-*`, `--sidebar-width` etc.); the same DOM hook attributes (section 16-17) apply to all v2 themes.

---

## 3. Theme version 2: what changes

| Area | v2 behaviour |
| - | - |
| Layout | one layout for every page: sticky navbar, sidebar, table of contents. Search and assistant are centred in the navbar; mode toggle at the navbar end |
| Assistant | floating panel over the page (page stays usable) plus an "assistant bar" at the page bottom |
| Components | redesigned; some props/components removed |
| Page modes | `wide`, `center`, `frame` removed (pages fall back to default layout); `custom` and `assistant` unchanged |
| Thumbnails | v2 presets; `classic`, `headline`, `minimal` map to `ruled`; `thumbnails.surface` and `thumbnails.eyebrow.style` ignored |
| Selectors | v1 ids/classes, `data-component-part`, `data-search-item` are NOT rendered; replaced by `data-layout-item` / `data-component-item` |
| Brand colours | navbar CTA and banner use `colors.primary` in light mode and `colors.light` in dark mode; `colors.dark` does not colour them |
| Page background | with no `background.color`, a gray tinted by the primary colour |
| Links | external links open in new tab with arrow icon |
| Mermaid | colours come from the theme; `%%{init}%%` themes and `themeVariables` ignored |
| Code options | `lines="false"` / `wrap="false"` turn the option off (v1: turned on) |

### Removed components (v2 renders only their children, or nothing for `ApiPlayground` and `Popup*`)

| Removed | Replacement | Auto-fixed by `mint upgrade` |
| - | - | - |
| `<Tip>` | `<Check>` or another callout | yes (rename to `<Check>`) |
| `<CardGroup>` | `<Columns>` (same `cols`) | yes |
| `<Tile>` | `<Card>` with `img` and `href` | no |
| `<View>` | `<Tabs>` or `<CodeGroup>` | no |
| `<GitHub>`, `<GitHub.Repo>` | `<Card icon="github" href=...>` | no |
| `<SnippetGroup>` | `<CodeGroup>` | no |
| `<Param>` | `<ParamField>` | no |
| `<ApiPlayground>` | generate from OpenAPI/AsyncAPI spec | no |
| `<Popup>`, `<PopupTrigger>`, `<PopupContent>` | `twoslash` code block | no |

### Removed props

| Component | Removed | Instead |
| - | - | - |
| Callouts | `color` | style `[data-component-item="alert"]` |
| `<Badge>` | `shape`, `stroke`, `disabled` | drop; badge colour `purple` becomes `violet` (v1 does not accept `violet`) |
| `<Card>` | `arrow` | use `cta` |
| `<Tooltip>` | `cta`, `href` | link the trigger text or adjacent text |
| `<Prompt>` | `icon`, `iconType` | drop |
| `<Mermaid>` | `placement` | drop (controls live in the diagram header) |
| `<Color.Item>` | separate `light`/`dark` in `value` | one colour per item |

### Upgrade tooling (`mint upgrade`)

- Requires the CLI (`mint update` first) and a clean git working tree in the folder holding `docs.json`; refuses otherwise.
- Applies one-to-one fixes (`CardGroup` -> `Columns`, `Tip` -> `Check`, badge `purple` -> `violet`), sets `version`, removes `themeVersion`, leaves `theme` alone.
- Prints a report with file and line of remaining manual work, and lists v1 selectors found in custom `.css`/`.js` files (not `<style>` tags, inline scripts, JSX snippets, Tailwind selectors, or selectors depending on v1 DOM structure).
- `--agent claude|codex|cursor|gemini` hands remaining items to a coding agent. Re-running shows what is outstanding. `mint dev` warns about unsupported components.
- Without CLI: set `version: 2` manually or in the editor (Site settings -> Styling -> Theme version); no auto-fixes.
- Rollback: revert with git; do not just set `version` back to 1.

### Page-mode replacements via CSS (v2)

Use the page path in `html[data-current-path='/your-page']` (`/` for home).

| Old mode | CSS |
| - | - |
| wide | `[data-layout-item='layout']` { `--container-column: 54rem; --rail-width: 0px;` } and `[data-rail='toc']` { `display:none` } |
| center | layout: `--container-column: 48rem; --sidebar-width: 0px; --rail-width: 0px;` and hide `:is([data-layout-item='sidebar'], [data-rail='toc'])` |
| frame | layout: `--rail-width: 0px;` hide `:is([data-rail='toc'], [data-layout-item='page-header'], [data-layout-item='pagination'])`; article: `width:auto; margin-inline:0; padding: 0 var(--spacing-gutter)` |

---

## 4. Colour model

| Key | Format | Role |
| - | - | - |
| `colors.primary` | hex `#RRGGBB`, required | main emphasis colour in light mode (use varies by theme). If it is the only colour given, it is used for all colour roles |
| `colors.light` | hex | emphasis colour in dark mode |
| `colors.dark` | hex | exposed to CSS as `--primary-dark`; buttons use `primary` in light mode and `light` in dark mode |
| `background.color.light` / `.dark` | hex | page background per mode |

Derivation facts stated:

- Without `background.color`, the page background is a gray tinted with the primary colour (v2).
- Navbar CTA and banner: `primary` (light mode), `light` (dark mode).
- Thumbnail tints and eyebrow colour derive from `colors` (and from `background.color` for `surface: "brand"`).
- Exact algorithm that generates the gray scale or light/dark variants from `primary` is not stated.

CSS variables guaranteed in both versions (each holds three space-separated RGB numbers; use as `rgb(var(--primary))`):

`--primary`, `--primary-light`, `--primary-dark`, `--tooltip-foreground`, `--background-light`, `--background-dark`, `--gray-50` through `--gray-950`.

Measured on the aspen and luma demos (2026-12-23): each gray is a neutral step (250, 245, 229, 212, 163, 115, 82, 64, 38, 23, 10 for 50 to 950) mixed with 3% of `--primary`, to within one unit per channel. `--background-light` is 255 255 255 and `--background-dark` about 11 plus 1% of `--primary`, unless `background.color` sets them. `--container-column` is 45rem and `--spacing-gutter` 2rem on the root; `--sidebar-width` and `--rail-width` are not set there.

Other documented variables: `--sidebar-width` (desktop sidebar width; content, header and footer adapt), `--container-column`, `--rail-width`, `--spacing-gutter` (layout internals referenced by the page-mode recipes), and the `--mint-*` code-colour variables (see markdown-and-code.md).

Mapping hint: `--primary` <- `colors.primary`; `--primary-light` <- `colors.light`; `--primary-dark` <- `colors.dark` (inferred from names and the `colors.dark` note; confirm with observed anatomy).

---

## 5. Appearance modes

| Key | Values | Default | Behaviour |
| - | - | - | - |
| `appearance.default` | `system`, `light`, `dark` | `system` | initial mode; `system` follows the OS preference |
| `appearance.strict` | boolean | `false` | `true` hides the light/dark toggle so the mode cannot be switched |

- With `strict: true` plus `default: "dark"`, the site is permanently dark.
- The toggle is the `theme-toggle` layout item, at the end of the navbar in v2.
- Dark styling is applied with a `dark` class-style variant (Tailwind `dark:` utilities work in page content).
- Whether a reader's manual choice persists, and where, is not stated.

---

## 6. Background

| Key | Type | Notes |
| - | - | - |
| `background.decoration` | `gradient` \| `grid` \| `windows` | decorative pattern; look is theme-dependent |
| `background.color` | `{light, dark}` hex | solid colour per mode |
| `background.image` | string, or `{light, dark}` (both required in object form) | root-relative path; rendered into `[data-layout-item="background-image"]` |

Images referenced here go through the image optimizer (see markdown-and-code.md section 9).

---

## 7. `styling`

| Key | Values | Default | Behaviour |
| - | - | - | - |
| `styling.eyebrows` | `section` \| `breadcrumbs` | `section` | label above the page title: section name, or the full navigation path |
| `styling.latex` | boolean | auto-detect | `true` force-loads LaTeX CSS, `false` never loads it |
| `styling.codeblocks` | `"system"` \| `"dark"` \| Shiki theme name \| object | `"system"` | object forms: `{theme: "<name>"}`, `{theme: {light, dark}}`, `{languages: {custom: [paths]}}`; `"css-variables"` theme enables `--mint-*` variables |

---

## 8. Icons

`icons.library`: `fontawesome` | `lucide` | `tabler`; default `fontawesome`. One library per project; every icon name in the docs must come from it. Any single icon may instead be an external URL or a path to a file in the project, regardless of library. Icon usage is the DOM hook `[data-component-item="icon"]`.

---

## 9. Fonts

Two mutually exclusive shapes. If `fonts.family` is set, `heading` and `body` are ignored.

| Key | Type | Notes |
| - | - | - |
| `fonts.family` | string | required for the single-font shape (e.g. a Google Fonts family name) |
| `fonts.weight` | number | e.g. 400, 700; variable fonts allow fractional weights such as 550 |
| `fonts.source` | string (uri) | hosted URL or project path (e.g. `/fonts/X.woff2`); omit for Google Fonts |
| `fonts.format` | `"woff"` \| `"woff2"` | required whenever `source` is set |
| `fonts.heading` | object | `family` (required), `weight`, `source`, `format` |
| `fonts.body` | object | `family` (required), `weight`, `source`, `format` |

Behaviour:

- Google Fonts: giving a family name alone loads it automatically.
- Local: files live in the project (e.g. a `fonts/` folder), referenced from project root with a leading slash.
- Hosted: any URL as `source`.
- One `@font-face`-style declaration per config object; separate weights of one family require separate configs only through the heading/body split (no multi-weight list is documented).
- Code font setting: not documented (no `mono` key).
- Thumbnails have their own `thumbnails.fonts` (see section 11).

---

## 10. Logo and favicon

| Key | Type | Notes |
| - | - | - |
| `logo` | string path, or object | |
| `logo.light` | string, required in object form | file path with extension, shown in light mode |
| `logo.dark` | string, required in object form | dark mode |
| `logo.href` | string (uri) | click target; absolute URL or `/`-rooted path. Default: first page of the selected locale (i18n sites) or the homepage |
| `favicon` | string path, or object | auto-resized to the needed sizes |
| `favicon.light` / `favicon.dark` | string, required in object form | per-mode favicon |

---

## 11. Thumbnails (social/preview images)

| Key | Values | Default / note |
| - | - | - |
| `thumbnails.preset` | v1: `classic`, `headline`, `minimal`; v2: `ruled`, `split`, `sheet`, `frame` | v1 unset or v2 preset on v1 = original layout; v2 unset = `ruled`; v1 presets on v2 map to `ruled` |
| `thumbnails.appearance` | `light` \| `dark` | unset: site colour scheme; v2 uses `appearance.default` if light/dark, otherwise light (or, with a background image, light when primary is light) |
| `thumbnails.surface` | `brand` \| `neutral` | `brand`; presets only; ignored on v2 |
| `thumbnails.background` | relative path or absolute URL | replaces colour and glow; on v2 fills the card and layouts drop decorative lines, bars, frame, panels |
| `thumbnails.fonts` | `{family (req), source, format}` | `format` is `woff` \| `ttf` \| `otf` (no `woff2`); falls back to default on failure; v2 fallback chain: site heading/body fonts, theme fonts (almond, linden, willow), then Inter |
| `thumbnails.eyebrow.source` | `group` (default), `tab`, `dropdown`, `anchor`, `language`, `product`, `version`, `item`, `none` | falls back to group name when page is not under that nav type |
| `thumbnails.eyebrow.style` | `plain` \| `bar` \| `pill` | defaults: classic `bar`, headline `pill`, minimal `plain`; ignored on v2 |
| `thumbnails.eyebrow.color` | hex | derived from theme colours when unset |

Preset layouts: classic (logo top-left, title and description below), headline (title and description top, logo bottom-right), minimal (centred text, logo in bottom panel), ruled (logo and eyebrow row above a rule, text at bottom, primary-colour bar along the bottom), split (text left, logo in primary-tinted panel right), sheet (logo on primary-tinted band, text on a sheet below), frame (primary-colour border, logo and eyebrow top, text bottom). With a preset the eyebrow is always monospace.

Per-page or per-section override: a `thumbnail` object in page frontmatter, or on a group, tab, anchor, dropdown, product, version, language or menu item in `docs.json`. Accepts `preset`, `appearance`, `surface`, `background`, `eyebrow` (literal text here; `""` hides it). `background: ""` clears an inherited image. Resolution per key: page frontmatter, nearest nav section setting it, then `docs.json` `thumbnails`; invalid values are skipped to the next layer. `surface` ignored in overrides on v2.

---

## 12. Custom CSS

| Aspect | Behaviour |
| - | - |
| Discovery | every `.css` file under the content directory (the folder containing `docs.json` and the MDX pages) is included on every page; no import or `docs.json` entry needed |
| Scope | global; class, id and element selectors usable in all MDX files via `className` |
| Load order | not stated (multiple files) |
| Stability warning | selectors for elements the platform renders may change; prefer `data-layout-item` and `data-component-item`, which are provided for custom CSS |
| Discovering hooks | inspect the element in the browser |

Single-page targeting: `<html data-current-path="...">` carries the current path.

| Selector | Matches |
| - | - |
| `html[data-current-path="/"]` | root page |
| `html[data-current-path="/quickstart"]` | one page |
| `html[data-current-path^="/api-reference/"]` | everything under a section |

Sidebar width: `:root { --sidebar-width: 20rem; }` (content, header and footer follow automatically).

---

## 13. Custom JavaScript and runtime API

| Aspect | Behaviour |
| - | - |
| Discovery | every `.js` file in the content directory is included on every page; cannot be page-scoped |
| Timing | runs after the page becomes interactive; multiple files run in no guaranteed order |
| Third-party scripts | create a `<script>` element from the JS file (`document.createElement`, set `src`, `async`, append to `document.head`) rather than raw `<script src>` in MDX |
| Navigation model | client-side page swaps without reload; code runs once per visit |

Events and APIs:

| Name | Detail |
| - | - |
| `mintlify:navigate` (event on `window`) | fires after each new page renders; `event.detail.path` (same format as `data-current-path`), `.search`, `.hash`. Does NOT fire on initial load, so call your handler once manually. Preferred over `MutationObserver` on `body`; for click tracking use a single `document` listener |
| `window.mintlify.navigate(path, opts?)` | client-side navigation; `{ replace: true }` replaces the history entry. Fires `mintlify:navigate`. Subpath hosting: subpath auto-prefixed if absent (`/quickstart` and `/docs/quickstart` both reach `/docs/quickstart`). Other-domain URLs, paths outside the subpath, and calls before load fall back to a full page load |
| `window.mintlify.api.playground.setServerVariables(obj)` | object of string values prefilling OpenAPI server variables; each call replaces the previous runtime set; takes precedence over spec defaults and saved values; calls before client init queue; applies to open and future playgrounds for the page session; reset on full refresh. Not for secrets |
| `window.mintlify.api.playground.clearServerVariables()` | removes runtime values |
| `window.mintlify.user` | identified visitor object (same as the MDX `user` variable; reflects the `content` field of user data). `undefined` until resolved or when signed out. Anything in `content` is readable by client scripts |
| `mintlify:user` (event on `window`) | fires on resolve and on change; `event.detail` is the user object or `null` |

---

## 14. Tailwind and `className`

- Tailwind CSS v3 utilities are available in MDX (`w-full`, `aspect-video`, `rounded-xl`, `block`, `hidden`, `dark:hidden`, `dark:block`, ...).
- Variants supported: responsive (`sm:`, `md:`, `lg:`), state (`hover:`, `focus:`), `dark:`, data-attribute (`data-[state=open]:`), opacity modifiers (`bg-black/50`), `!` important, arbitrary values (`w-[450px]`, `bg-[#0f172a]`, `lg:w-[calc(100%-2rem)]`).
- CSS is generated only for class names found literally in page source (a template-literal-built name generates nothing).
- Built-in components accept `className` and merge it with their own classes. Exceptions that do NOT accept it: Banner, MDX, Visibility.
- Avoid `style` (layout shift).
- The web editor's live preview does not generate page-specific Tailwind CSS.

---

## 15. Per-page `<style>` block

```mdx
<style>{`
  .acme-note { border-left: 4px solid #0D9373; }
  @keyframes page-pulse { from { opacity: 1 } to { opacity: .3 } }
`}</style>
```

| Rule | Detail |
| - | - |
| Scoping | every selector is scoped to the page's content area; navigation, sidebar, other pages unaffected |
| Where it works | published site and web editor |
| Allowed at-rules | `@media`, `@supports`, `@container`; `@keyframes` only if the name starts with `page-` |
| Stripped | other at-rules (`@import`, `@font-face`); selectors beginning with a combinator (`>`, `+`, `~`) or using `&`; declarations loading resources (`url()`, `image-set()`); `position: fixed`; `!important` inside keyframes |
| Whole-block removal | if the content is not a plain template literal (any `${}` or variable) |
| Tag attributes | ignored |

---

## 16. Selectors: layout regions (`[data-layout-item="..."]`)

Use as attribute selectors, e.g. `[data-layout-item="sidebar"]`. Applies to theme v2. Names below are the exact attribute values.

### Page layout

| Value | Targets |
| - | - |
| `header` | sticky banner plus navbar |
| `banner` | announcement banner |
| `layout` | grid holding sidebar, content, right column |
| `content` | article column |
| `article` | the article; carries `data-page-href` (page path) and `data-page-title` |
| `page-header` | block above content: eyebrow, title, contextual menu, description. Contains `eyebrow`, `page-title`, `page-actions`, `page-description`, `narration-player` |
| `page-bar` | bar under navbar on small screens with section title and "On this page" button. Contains `page-bar-trigger`, `page-bar-popup` |
| `right-rail` | right column; attribute `data-rail` is `panel`, `examples` or `toc` |
| `table-of-contents` | the TOC; each heading entry is `table-of-contents-item` |
| `panel` | content from a `<Panel>` component |
| `background-image` | the `background.image` from `docs.json` |

### Navbar

| Value | Targets |
| - | - |
| `navbar` | the bar |
| `context-switcher` | product and version selector; menu `context-switcher-popup` |
| `search-entry` | button that opens search |
| `assistant-entry` | button that opens assistant |
| `assistant-search` | search plus assistant button group |
| `navbar-links` | links from `navbar.links` |
| `navbar-primary` | primary call-to-action button |
| `login`, `logout` | auth buttons on authenticated sites |
| `language-menu` | language selector; menu `language-menu-popup` |
| `more-menu` | overflow links; menu `more-menu-popup` |
| `theme-toggle` | light/dark button |
| `tabs` | row of tabs; each is `tabs-item`; also `tabs-more`, `tabs-item-popup`, `tabs-more-popup` |
| `mobile-nav` | navigation drawer on tablets, 752px to 1022px wide; button `mobile-nav-trigger` |
| `phone-nav` | navigation on phones, below 752px; button `phone-nav-trigger` |

### Sidebar

| Value | Targets |
| - | - |
| `sidebar` | the sidebar |
| `dropdown-switcher` | top card for `dropdowns`; menu `dropdown-switcher-popup` |
| `global-anchors` | list of global anchors |
| `sidebar-anchor` | an anchor row |
| `sidebar-group` | navigation group; its row is `sidebar-group-trigger` |
| `sidebar-item` | a page row |
| `sidebar-label` | title inside a page or group row |
| `sidebar-external-mark` | arrow on rows linking off-site |

Attribute hooks: `data-sidebar-section="anchors"` on the anchors list, `data-sidebar-section="items"` on the page tree.

### Page footer and site footer

| Value | Targets |
| - | - |
| `page-footer` | end-of-page block with feedback and pagination |
| `page-feedback` | feedback buttons; follow-up form `feedback-form` |
| `pagination` | previous/next; contains `pagination-previous`, `pagination-next` |
| `footer` | site footer; contains `footer-column`, `footer-link`, `footer-socials`, `footer-social`, `powered-by` |

### Search

| Value | Targets |
| - | - |
| `search` | search dialog |
| `search-input` | input |
| `search-result` | a result |
| `search-filter` | filter; menu `search-filter-popup` |
| `search-page` | full search page at `/search` |

Dialog parts also exposed under `data-component-item`: `command-popup`, `command-input`, `command-item`, `command-link-item`, `command-item-text`, `command-item-path`, `command-item-description`, `command-footer`. Matched text is wrapped in `mark` elements.

### Assistant

| Value | Targets |
| - | - |
| `assistant-sheet` | assistant panel |
| `assistant` | assistant content |
| `assistant-header` | panel header |
| `assistant-conversation` | messages |
| `assistant-composer` | box around the input; contains `assistant-input`, `assistant-send` |
| `assistant-clear`, `assistant-close` | clear / close buttons |
| `assistant-disclaimer` | disclaimer text |
| `assistant-contact-form` | contact form |
| `assistant-bar` | bottom-of-page bar; text input `assistant-bar-input` |
| `assistant-card` | card showing the answer above the bar |
| `assistant-open-panel`, `assistant-minimize` | "Open in side panel" / "Minimize" buttons in the card |
| `text-selection` | "Add to assistant" button shown when text is selected |

### 404

| Value | Targets |
| - | - |
| `not-found` | 404 page content |
| `not-found-suggestions` | suggested pages |

Where the source mixes "contains X" parts (e.g. `eyebrow`, `page-title`, `assistant-input`), those parts are also `data-layout-item` values unless listed under components.

---

## 17. Selectors: components (`[data-component-item="..."]`)

### Content components

| Value | Targets / parts |
| - | - |
| `accordion` | accordion or group; `data-variant` distinguishes. Parts: `accordion-item`, `accordion-trigger`, `accordion-title`, `accordion-description`, `accordion-panel` |
| `alert` | callout; `data-variant` = `info`, `success`, `warning`, `destructive`, `default` |
| `badge` | badge; text `badge-label` |
| `changelog` | group of `<Update>`; parts `changelog-month`, `changelog-entry`, `changelog-date`, `changelog-header`, `changelog-title`, `changelog-version`, `changelog-tags`, `changelog-body` |
| `code-block` | code block |
| `color-palette` | Color component; parts `color-palette-row`, `color-palette-title` |
| `frame` | Frame; parts `frame-content`, `frame-caption`, `frame-hint` |
| `icon` | icon |
| `mermaid` | Mermaid diagram |
| `prompt` | Prompt |
| `steps` | Steps; parts `steps-item`, `steps-marker`, `steps-title`, `steps-anchor` |
| `tabs` | Tabs; parts `tabs-list`, `tabs-tab`, `tabs-panel` |
| `tooltip-trigger` | text opening a tooltip; part `tooltip-trigger-icon`; popup is `tooltip-popup` |
| `tree` | file tree; parts `tree-item`, `tree-row`, `tree-label`, `tree-folder-icon`, `tree-file-icon` |

### Text, lists and tables

| Value | Targets / parts |
| - | - |
| `link` | link; parts `link-label`, `link-end-icon` |
| `list` | list; attribute `data-marker`; parts `list-item`, `list-marker` |
| `quote` | block quote; parts `quote-text`, `quote-attribution` |
| `highlight` | `<mark>`; attributes `data-color`, `data-background` |
| `docs-table` | table; parts `docs-table-scroller`, `docs-table-content` (the `<table>`), `docs-table-header-cell`, `docs-table-cell`, `docs-table-row-header` |
| `formula-inline`, `formula-block`, `formula-error` | math |

### Images and video

| Value | Targets |
| - | - |
| `image` | image wrapper; the `<img>` is `image-media` |
| `video` | video player; looping variant `video-loop` |
| `video-embed` | YouTube, Vimeo or Loom embed |

### API pages

| Value | Targets |
| - | - |
| `api-endpoint` | endpoint bar: method, URL, "Try it" button |
| `api-fields` | parameter and response field list; each item `api-field` |
| `api-examples` | request and response examples |

Note: the source lists parts like `tabs-item` (navbar) under layout and `tabs-list/tab/panel` (component) separately; `tabs` therefore exists in both namespaces with different parts.

---

## 18. Other hooks

| Hook | Where | Meaning |
| - | - | - |
| `data-current-path` | `<html>` | current path, e.g. `/quickstart` |
| `data-page-href`, `data-page-title` | `[data-layout-item="article"]` | page path and title |
| `data-rail` | right-rail | `panel` \| `examples` \| `toc` |
| `data-sidebar-section` | sidebar lists | `anchors` \| `items` |
| `data-variant` | accordion, alert | variant names above |
| `data-marker` | list | list marker kind |
| `data-color`, `data-background` | highlight | `<mark>` colours |
| `--sidebar-width`, `--container-column`, `--rail-width`, `--spacing-gutter` | layout CSS vars | layout sizing (the last three appear only in page-mode recipes) |
| `--primary`, `--primary-light`, `--primary-dark`, `--tooltip-foreground`, `--background-light`, `--background-dark`, `--gray-50`..`--gray-950` | colour vars | RGB triplets |
| `--mint-*` | code vars | for the `css-variables` code theme |
| `not-prose` | class | opt a custom block out of prose typography (used in a sample component) |

---

## 19. Version 1 -> 2 selector map

v1 ids and classes (and `data-component-part`, `data-search-item`) do not exist in v2. Equivalents:

| v1 | v2 |
| - | - |
| `#navbar` | `[data-layout-item="navbar"]` |
| `#sidebar` | `[data-layout-item="sidebar"]` |
| `#content-area` | `[data-layout-item="content"]` |
| `#table-of-contents` | `[data-layout-item="table-of-contents"]` |
| `#footer` | `[data-layout-item="footer"]` |
| `#banner` | `[data-layout-item="banner"]` |
| `#topbar-cta-button` | `[data-layout-item="navbar-primary"]` |
| `#search-input` | `[data-layout-item="search-input"]` |
| `#chat-assistant-sheet` | `[data-layout-item="assistant-sheet"]` |
| `.callout` | `[data-component-item="alert"]` |
| `.code-block` | `[data-component-item="code-block"]` |
| `.accordion` | `[data-component-item="accordion"]` |
| `.frame` | `[data-component-item="frame"]` |
| `blockquote` | `[data-component-item="quote"]` |

A mapped selector can match a different element than in v1 (inspect before reusing spacing or position rules; drop rules that only worked around the v1 layout). The complete v1 id/class list is not in these pages beyond this table; an OpenMint implementation that targets v2 only does not need v1 selectors.

---

## 20. Gaps and ambiguities

- Palette derivation (gray scale, hover states, light/dark variants from `primary`) is not specified.
- Load order of multiple custom CSS files, and ordering relative to theme CSS, is not stated.
- `--primary-light` / `--primary-dark` provenance is stated only for `dark` ("available as `--primary-dark`"); the `light` mapping is inferred.
- Which theme uses which default font is not stated.
- Whether `background.decoration` values have per-theme differences, and background image sizing/positioning, are not stated.
- Exact breakpoints are given only for navigation (752px and 1022px).
- Observed on the aspen demo (2026-12-23), not documented: `header` wraps `navbar`, and `tabs` sits inside `navbar`; `mobile-nav` is a 550px dialog, 16px from the window edges; `phone-nav` is placed inside `header` and covers the page below it; both exist only while open; a tab with a `menu` keeps the `tabs-item` hook and opens a 288px `tabs-item-popup`; `page-bar-popup` is 300px wide; `page-footer` and `footer` follow `article` inside `layout`; the 404 page has no `layout`, `sidebar` or active tab.
- Not observed: whether products and versions share one `context-switcher`. OpenMint shows one for each.
- No documented selector for the code-block header, copy button or line-number gutter beyond the `code-block` root; no documented selector for headings or inline code.
- `styling.codeblocks` default is `"system"`; the dark/light Shiki themes used by `"system"` are not named.
- Appearance persistence and toggle storage are not stated.

---

## 21. Observed theme anatomy

Measured on 2026-12-19 from rendered pages, not from documentation. Sources: the nine public theme demos (`https://<theme>.mintlify.site/quickstart`, all theme version 2), one production Mintlify site still on version 1 (`docs.cdp.coinbase.com`, theme `aspen`), and `platform.claude.com/docs` (not a Mintlify site; a design reference the project owner likes). Viewport 1376px wide (1361px of layout), desktop only. Numbers are CSS pixels; `x..y` gives the horizontal extent. Treat them as targets for an original stylesheet, and re-measure before relying on any single value: demo sites change.

Nothing here is copied CSS. It is what the pages look like when measured, written down so OpenMint's own stylesheet can land in the same place.

### 21.1 What every v2 theme shares

Root element state (set on `<html>`, drives CSS, so OpenMint should emit the same attributes):

| Attribute | Values seen | Meaning |
| - | - | - |
| `data-docs-theme` | theme name | selects the theme preset |
| `data-theme-version` | `2` | theme generation |
| `data-tabs` | `on` \| `off` | whether a tab strip is rendered in the header |
| `data-has-toc`, `data-has-header`, `data-has-page-bar` | `true` | which regions the page has |
| `data-current-path` | `/quickstart` | current route |
| `data-theme-preference` | `system` \| `light` \| `dark` | the stored appearance choice; the resolved mode is the `dark` class on `<html>` |
| `data-banner-state` | `hidden` \| `visible` | banner shown or dismissed |
| `style="--header-height: Npx"` | per theme | measured header height, used for sticky offsets and scroll margins |

Version 1 pages additionally carry `data-assistant-state` and `data-page-mode` on `<html>` and put `data-docs-theme` on an inner wrapper.

Shared grid: sticky header on top, then `layout` holding `sidebar` (sticky, own scroll), `content` > `article`, and `right-rail` (sticky). The page scrolls as a whole; sidebar and right rail stick below the header.

Shared sizes (same in every theme unless the per-theme table says otherwise):

| Thing | Value |
| - | - |
| Sidebar width | 270-288px (`--sidebar-width`) |
| Article column | 657-720px (`--container-column: 45rem`), left edge 32-64px after the sidebar |
| Right rail | 240-304px wide; TOC inside it 208-254px |
| Body text | 15px, line height 24px; article text colour is a mid gray, headings and strong text near-black or near-white |
| Page title (`page-title`) | 32px weight 600, 40px line box, letter-spacing about -0.02em |
| `h2` | 24px weight 600 |
| Eyebrow (`eyebrow`, the group name above the title) | 13px |
| Page description | 15px, directly under the title |
| Page actions (`page-actions`, the copy-page split button) | 150 x 32px, right-aligned on the title row |
| Sidebar rows (`sidebar-item`) | 14px text in 32px-high rows, 8px side inset from the sidebar edge |
| Sidebar group label (`sidebar-label`) | 13px |
| Navbar controls (search, assistant, CTA, toggle) | 32px high, 14px weight 500 |
| TOC rows | 28px high |
| Code | 13px monospace weight 500; default family "Paper Mono" with a system mono fallback |
| Corner radius base | 6px (`--mint-border-radius`); everything derives from one base value |
| Hairline | 0.5px shadows are used as borders (`--hairline`) |
| Pagination | two links in a row at the article bottom, each half the column |
| Assistant bar | sticky input at the bottom of the content column ("Ask a question") |

Token architecture (worth copying as an idea, with OpenMint's own names): 12-step colour scales per hue (gray, brand, and status/accent hues) each with an alpha twin; semantic aliases on top (surface 0-3 and sunken, text base/strong/weak/on-brand, stroke base/weak/strong, alert surface/stroke/text/icon per status); one corner base from which all radii are computed; text styles as size + line-height + letter-spacing + weight bundles (13, 14, 15, h2, h4). The gray scale is tinted toward the brand hue, which is why each demo's "gray" background differs. The legacy public variables (`--primary`, `--primary-light`, `--primary-dark`, `--background-light`, `--background-dark`, `--gray-50` to `--gray-950`, `--tooltip-foreground`) are still emitted as RGB triplets in v2 because user CSS depends on them.

Colour mapping confirmed on the demos: `--primary` holds `colors.primary`, `--primary-light` holds `colors.light`, `--primary-dark` holds `colors.dark`. In dark mode the visible accent (active sidebar row, eyebrow, CTA) is the light variant.

### 21.2 Per-theme differences

| Theme | Header | Where tabs go | Search and assistant | Sidebar | Content and right rail | Type and corners | Active sidebar row |
| - | - | - | - | - | - | - | - |
| `mint` | 57px, one row, bottom hairline | not in the header on the demo (`data-tabs="off"`): top-level sections are icon rows at the top of the sidebar | joined button pair centred in the navbar (search 260px + assistant 137px) | 270px, no border, muted 13px labels | article 720px; rail 270px, plain TOC | Inter, 6px | brand tint at about 8% + brand text |
| `maple` | 64px, transparent; controls float in a bar over the content column | pill tabs inside that floating bar, active pill has a faint fill | compact search (144px) at the left of the floating bar | floating card: inset 12px from the window edge, 272px, own surface colour, 10px radius, shadow; logo and theme toggle live at its top | article 704px; TOC is a second floating card (240px, 10px radius, shadow) | Inter, 8px | solid dark-brand fill + brand text |
| `palm` | 105px = 56px navbar + 48px tab row | left-aligned row under the navbar; navbar links sit at the right end of the same row | joined pair centred in the navbar | 288px with a right border; strong 13px labels; theme toggle pinned at the sidebar bottom | full-width feel; article 705px; rail 304px | Inter, 6px | brand-tinted fill + brand text |
| `willow` | 48px, translucent | immediately right of the logo, uppercase monospace | assistant text button and a 32px search icon at the far right | 288px; uppercase monospace 12px labels; navbar links and CTA move to the sidebar bottom | content sits on a lighter card surface; article 657px; rail 272px | serif headings (Playfair Display, weight 400), Geist body, 6px | brand tint + brand text |
| `linden` | 89px = 48px navbar + 40px tab row, translucent | left-aligned row under the navbar | search right of centre (280px), assistant and CTA to its right | 288px; product and version switchers at the top; guide-lined tree; 13px text in 28px rows | article 689px; headings carry `#`/`##` markers; TOC shows depth markers | JetBrains Mono everywhere, 0px corners | dark-brand fill, text stays neutral |
| `almond` | 64px, nearly empty: only assistant and theme toggle at the right | none in the header (`data-tabs="off"`); a switcher card in the sidebar | search box inside the sidebar under the logo | 272px; logo at the top, navbar links and a full-width CTA at the bottom | content in a floating rounded card beside the sidebar; article 704px; rail 256px | Google Sans, 6px | brand-tinted fill + brand text |
| `aspen` | 105px = 56px navbar + 48px tab row; whole page inset 20px left and right | row under the navbar aligned with the logo and sidebar text | search centred (239px) with assistant beside it | 288px with a right border; 14px weight-500 labels | article 685px; rail 304px | Inter, 6px | brand tint at about 8% + brand text |
| `sequoia` | 98px = 48px navbar + 48px tab row, framed by vertical and horizontal hairlines | full-height tab cells (about 95 x 48px) under the navbar | joined pair centred | 288px; muted 13px labels | hairline rules with corner ticks around the page header; eyebrow is 11px uppercase monospace with wide tracking; TOC is numbered with an uppercase monospace title; footer spans the full width | Inter, title weight 500, 0px corners | brand text only, no fill |
| `luma` | 56px, translucent | centred in the navbar as pills; active pill has a raised surface and shadow | assistant button joined to a 32px search icon at the right | 270px, no border, muted labels | article 720px; title 36px and `h2` 28px (larger than the others); TOC has short rail marks | Inter, 6px | brand text only, no fill |

More measurements (2026-12-23, public demos):

- Logo height: 28px on `mint`, `aspen`, `sequoia`, `luma`; 24px on `maple`, `palm`, `almond`; 20px on `linden`; 16px on `willow`.
- Tab items are the text plus 14px on each side, 2px apart. `linden` uses 16px, `sequoia` 24px with a rule after each cell.
- At 1920px `sequoia` stops growing at 1600px and `aspen` at 1472px. The others keep the sidebar at the left edge and the rail at the right edge, with the article centred between them.
- `maple` hides navbar links behind a vertical "more" button until they fit. `luma` always does, and the theme button is not in its navbar.
- At 900px `maple` and `almond` show no tabs, `luma` moves them to a centred second row, `sequoia` keeps its cells, and `linden` replaces them with a breadcrumb bar.
- The active sidebar row has `aria-current="page"` and `data-active-nav-item="true"`; the active tab has `aria-current="true"` and an empty `data-active`.
- `sequoia` and `luma` ignore a dark system preference.

Implementation model this suggests: one DOM and one stylesheet, with each theme defined as data: a token preset (fonts, corner base, surfaces, hairline style) plus a handful of layout switches. The switches that actually vary are tabs placement (header row, header inline, header centred, sidebar), search placement (navbar centre, navbar right as icon, sidebar), sidebar style (flush, bordered, floating card), content style (flush, card), TOC style (plain, card, numbered, rail marks), where the CTA and navbar links go (navbar, sidebar bottom), where the theme toggle goes (navbar end, sidebar top, sidebar bottom), and active-row style (tint, solid, text only).

### 21.3 A production v1 site (aspen, heavily customised)

Useful because many live sites still look like this, and because it shows how far `fonts`, `colors` and custom CSS take a theme.

- Header 96px: a 56px row (logo left; pill-shaped search 228 x 36px and assistant 181 x 36px in the centre, fully rounded; text link, filled CTA and theme toggle right) and a 40px tab row with 14px weight-500 tabs.
- Sidebar 288px, sticky, starting 20px from the window edge. Group titles are 12px weight 600 with a leading icon; rows are 14px in 32px-high pills with 12px radius; nested rows indent 12px more; the active row is brand at 10% opacity with brand text. Group rows show a chevron at the right and a tag pill ("Beta") after the label.
- Content: 40px top padding, 88px left padding after the sidebar; article 553px at this viewport because the right column reserves 28rem. Eyebrow in brand colour, title 36px/40px weight 600, description 18px, body 16px/28px, `h2` 24px/32px, `h3` 20px/28px, links weight 600 with an underline.
- Components: callout 16px radius, 1px border, tinted fill, 16px 20px padding; card 20px 24px padding; accordion header 14px 20px padding; tables 14px text with 8px cell padding; pagination as two bordered cards (12px radius, 12px 16px padding); feedback buttons 12px radius.
- TOC 264px with a title row ("On this page"), 14px rows, active row in brand colour with a left rail mark.
- Sticky assistant input at the bottom of the content column; split "Copy page" button on the title row.
- v1 hooks present in the markup: ids `navbar`, `sidebar-content`, `navigation-items`, `content-container`, `content-area`, `header`, `page-title`, `page-context-menu`, `content`, `table-of-contents`, `pagination`, `feedback-thumbs-up`, `feedback-thumbs-down`, `footer`, `search-bar-entry`, `assistant-entry`, `topbar-cta-button`; classes `nav-tabs-item`, `sidebar-title`, `callout`, `toc`, `toc-item`, `mdx-content`; and `data-component-part` on component internals (`card-title`, `card-content`, `card-icon`, `callout-icon`, `callout-content`, `accordion-button`, `accordion-title`, `accordion-content`, `pagination-prev`, `pagination-next`, `pagination-title`). Sidebar rows are `<li>` elements with `id` equal to the page path and `data-title`; the active one has `data-active-nav-item`.

#### `almond` on theme version 1

Measured on a public production site at 1376px (2026-12-22). It differs from the v2 demo in 21.2.

- Header 56px on the chrome surface, no hairline: logo, then icon tabs, navbar links and the CTA on one row. The CTA fill is `--primary-dark` in both modes.
- Sidebar 272px on the chrome surface. The search field (38px high) sits above the groups; rows are 32px high, inset 16px, 12px radius. Nested groups start closed, with a chevron at the right. The theme switch is pinned at the bottom.
- Content is a card with 16px radius, a 1px border and an 8px gap at the right and bottom. It scrolls inside itself.
- Eyebrow 14px weight 600, title 36px/40px, description 18px/28px, body 16px/28px, `h2` 24px/32px. Cards have 16px radius and 20px 24px padding, with a 24px icon above the title.
- Grouped accordions share one 16px-radius border with rules between the rows.
- Hook names differ from v2: `topbar`, `side-panel`, `toc`, `toc-item`, `toc-item-link`.

### 21.4 Design reference: Claude platform docs (not Mintlify)

Recorded because the project owner named it as the look to learn from. It is a different product with its own design system, so use it for proportions and tone only, and do not reuse its fonts, logo or illustrations.

- Dark by default with two surface levels: chrome (header and sidebar) one step darker than the page.
- Header fixed, 56px, bottom border. Left: logo and product name. Then tabs as 28px-high pills with a leading icon, in two groups split by a thin vertical separator. Right: settings icon, a 224 x 28px search field with 8px radius and a keycap hint, and a small primary button.
- Sidebar fixed, 256px, right border. Group labels 12px in a muted colour; rows 13px in 29px-high rows with 8px radius and an optional leading icon; active row is a 15%-white fill; branches fold with a chevron at the row's right edge; a fold-all control sits on the first group label.
- Article: eyebrow, then a serif display title (40px/46px, weight 300), a muted 16px description, and an illustration to the right of the title block. Headings stay serif (about 20.6px and 16.9px, weight 600); body is 15-16px sans in a muted tone; links are a soft blue; inline code has a faint fill and 5px radius.
- Code blocks have a language tab strip (cURL, CLI, Python, TypeScript and so on) with the active language as a pill, and a copy button at the right.
- Right rail: a compact metadata card (label and value rows, one full-width button) above the TOC; TOC rows have a left rail and nest one level.
- Landing page: hero with a prompt-style input card beside the headline, then a four-column grid of cards with a coloured illustration header, a badge, a monospace identifier and two small stat columns.

What carries over to OpenMint theming: two-level chrome/page surfaces, pill tabs with icons and a group separator, per-row sidebar icons, serif display headings as a font option (already expressible through `fonts.heading`), and a slot above the TOC for a page-metadata card (expressible with `<Panel>` or a custom component).
