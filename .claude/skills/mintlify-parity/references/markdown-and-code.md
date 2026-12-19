# Markdown, code blocks and custom components (page body syntax)

Scope: everything an MDX page body may contain apart from the named built-in components (cards, tabs, callouts and so on, specified elsewhere): text, links, quotes, math, lists, tables, images, video, iframes, code fences and their meta options, and author-written React components.
Sources: /create/text, /create/code, /create/image-embeds, /create/list-table, /customize/react-components, /customize/third-party-libraries (skimmed).

## Contents

1. Headings and anchors
2. Inline text formatting
3. Links
4. Block quotes and `<Quote>`
5. Math
6. Breaks, rules, comments, escaping
7. Lists and `<List>`
8. Tables and `<Table>`
9. Images
10. Video and iframes
11. Code: inline and fenced
12. Fence meta options
13. Highlighter and theme configuration
14. `<CodeBlock>` component
15. Custom React components
16. Third-party npm packages
17. Gaps and ambiguities

---

## 1. Headings and anchors

- Pages render an H1 from frontmatter `title`. Body headings use `##` to `######`; body `#` is discouraged.
- Every heading gets an anchor id. The heading text itself is the link: click, or Enter when focused, writes the id into the URL and scrolls.
- If the heading contains a link, the heading text is not an anchor link.

### Generated id rules

| Rule | Detail |
| - | - |
| Case | letters lowercased; whitespace becomes `-` |
| camelCase | capitals inside a word are lowercased with no hyphen inserted (`OAuth` -> `oauth`) |
| Apostrophe | straight `'` becomes the typographic right single quote `’` and is kept in the id |
| Period | becomes `-` |
| Parentheses | removed |
| `/` and `&` | preserved |
| Duplicates | `-2`, `-3`, ... appended; the counter is page-wide, including headings nested in components such as tabs |
| Not GitHub slugging | non-ASCII is kept; callers building URLs must percent-encode it |

| Heading text | id |
| - | - |
| `Getting started` | `getting-started` |
| `Config.json options` | `config-json-options` |
| `What's new` | `what’s-new` |
| `Rate limits (per minute)` | `rate-limits-per-minute` |
| `Read/write access` | `read/write-access` |
| `Fees & billing` | `fees-&-billing` |
| second `Overview` | `overview-2` |

### Overrides

| Feature | Syntax | Notes |
| - | - | - |
| Custom id | `## Title {#my-id}` (any level 2-6) | replaces the generated id entirely |
| Disable anchor link | `<h2 noAnchor>Text</h2>` or `<Heading level={2} noAnchor>Text</Heading>` | text no longer links to itself |

---

## 2. Inline text formatting

| Style | Syntax |
| - | - |
| Bold | `**text**` |
| Italic | `_text_` (asterisk form also works) |
| Strikethrough | `~text~` (double-tilde form also appears in examples) |
| Combined | `**_text_**`, `**~~text~~**`, `*~~text~~*` |
| Superscript / subscript | `<sup>x</sup>`, `<sub>x</sub>` |
| Keyboard key | `<kbd>Enter</kbd>` is used in the source prose |

### `<mark>` highlight

| Attribute | Allowed values |
| - | - |
| `background` | `gray`, `red`, `orange`, `green`, `blue`, `violet`, `plum` |
| `color` | `red`, `orange`, `green`, `blue`, `violet`, `plum` |

- No attributes: orange highlight.
- Only `color`: coloured text, no highlight, and screen readers do not announce it as highlighted.
- Values outside the lists are ignored. All combinations meet 4.5:1 contrast in both modes.
- A `<mark>` alone on its own line does not render (it must sit inside a sentence).
- Rendered element carries `data-component-item="highlight"` with `data-color` and `data-background`.

---

## 3. Links

| Kind | Syntax | Behaviour |
| - | - | - |
| Internal, root-relative | `[Quickstart](/quickstart)` | no file extension; same tab; no arrow |
| Internal, file-relative | `[Errors](./errors.md)`, `[Setup](../guides/setup.mdx)` | resolved against the current file; `.md`/`.mdx` stripped. Works in Markdown links and in `href` of `<a>` and `<Card>` |
| In snippets | relative links resolve against the page that includes the snippet, not the snippet file | use root-relative paths in reusable snippets |
| External | URL starting `http`, `https` or `//` | opens in a new tab and shows a trailing arrow |
| `#`, `mailto:`, `tel:` | | same tab, no arrow |
| Override | `target` / `rel` on an `<a>` | wins over the default |
| Arrow placement | `<a href="..." iconPosition="left" \| "none">` | values `left`, `none`; default `right` |

Broken-link check: the CLI command `mint broken-links`.

Link markup exposes `data-component-item="link"` with parts `link-label` and `link-end-icon`.

---

## 4. Block quotes and `<Quote>`

- `>` lines make a quote; multi-paragraph quotes separate paragraphs with a bare `>` line.
- Attribution: the final line starts with `—`, `–` or `--`, placed directly after the text or after a bare `>` line. The line renders under the quote without the dash. A dash elsewhere is plain text.
- GitHub-style alert syntax (`> [!NOTE]`) is used throughout the source as callout shorthand (the callouts spec covers it).

`<Quote>` props:

| Prop | Type / values | Behaviour |
| - | - | - |
| `variant` | `rule` (default), `card`, `plain` | `card` and `plain` add curly quotation marks; unknown values fall back to `rule` |
| `author` | string | attribution under the quote; without it, a leading-dash last line is used |
| `img` | image path | avatar beside the author |
| `icon` | icon name | icon above the quote |

Markdown export turns `<Quote>` into a quote with a dash-prefixed author line. Quote DOM: `data-component-item="quote"` with `quote-text`, `quote-attribution`.

---

## 5. Math

| Form | Syntax |
| - | - |
| Inline | `$...$` (the source example wraps the expression in parentheses inside the dollars) |
| Block | `$$` on its own line, expression, `$$` on its own line |

- LaTeX stylesheets are loaded when usage is auto-detected. `docs.json` `styling.latex`: `true` forces loading, `false` suppresses it (performance), unset means auto-detect.
- DOM hooks: `formula-inline`, `formula-block`, `formula-error` (values of `data-component-item`). A parse failure renders the error variant.
- Renderer/engine (KaTeX vs MathJax) is not stated.

---

## 6. Breaks, rules, comments, escaping

| Feature | Syntax | Notes |
| - | - | - |
| Paragraph | blank line | |
| Forced break | `<br />` | |
| Horizontal rule | `---` or `<hr />` | |
| Comment | `{/* ... */}` (single or multi-line) | does not render. HTML `<!-- -->` comments are NOT supported in MDX prose |

Escaping in prose and JSX attributes (inside fenced code nothing needs escaping):

| Character | Ways |
| - | - |
| `{` `}` | backticks; `&#123;` `&#125;`; `{'{'}` |
| `<` | backticks; `&lt;`; `{'<'}` |
| backtick | `\`` |
| backslash | `\\` |

---

## 7. Lists and `<List>`

| Type | Syntax |
| - | - |
| Ordered | `1.` `2.` ... |
| Unordered | `-`, `*` or `+` |
| Nested | indent; markers cycle: bullets disc -> ring -> square; numbers `1.` -> `a.` -> `i.`; an ordered list inside a bulleted one restarts at `1.` |
| Task | `- [x] done`, `- [ ] todo` (read-only; checked items render dimmed) |

`<List>` wraps a Markdown list (blank line after the open tag and before the close tag, otherwise it will not parse as Markdown):

| Prop | Values | Notes |
| - | - | - |
| `marker` | `dot`, `number`, `box` (numbers in grey boxes) | nested lists of the same kind inherit; unknown values ignored |
| `start` | number | first number, top-level list only |

Markdown export drops the wrapper. DOM: `data-component-item="list"` with `data-marker`, parts `list-item`, `list-marker`.

---

## 8. Tables and `<Table>`

### Markdown (GFM) tables

- Header row, separator row of 3+ hyphens (the source examples also use `-` alone), pipes between cells; leading/trailing pipes recommended.
- A literal pipe in a cell must be `\|`, including inside inline code, or it splits columns and can fail preview/validation.
- Alignment through separator colons: `:--` left, `:-:` centre, `--:` right.
- Default sizing: equal width per column, minimum 120px per column, long words wrap. Tables wider than the page scroll horizontally.
- Rendered inside a scroller: `docs-table` (`docs-table-scroller`, `docs-table-content`, `docs-table-header-cell`, `docs-table-cell`, `docs-table-row-header`).

### HTML tables

| Condition | Result |
| - | - |
| Table tags carry only the attributes `colspan`, `rowspan`, `span`, `scope`, `headers`, `abbr`, all with string values (`colspan="2"`, not `colSpan={2}`) | gets the default docs table style |
| Any other attribute (`className`, `style`, `width`, `align`, ...) | renders as a plain native HTML table, unstyled |
| `<th>` in a body row that also has `<td>` | treated as a row header |

### Explicit column widths

Write an HTML table with `<colgroup>` and a width on every `<col>` (via `width` attr or inline style). If all cols have widths they are honoured and content wraps inside; if any col lacks one, all declared widths are ignored and columns size to content. A table using widths is a native table (no default style).

### `<Table>` component

```mdx
<Table variant="grid" layout="auto" aria-label="Acme regions">
  <Table.Header>
    <Table.Row>
      <Table.HeaderCell>Region</Table.HeaderCell>
      <Table.HeaderCell align="end">Limit</Table.HeaderCell>
    </Table.Row>
  </Table.Header>
  <Table.Body>
    <Table.Row>
      <Table.RowHeader>US</Table.RowHeader>
      <Table.Cell align="end" variant="subtle">1,000/min</Table.Cell>
    </Table.Row>
  </Table.Body>
</Table>
```

| Part | Props |
| - | - |
| `<Table>` | `variant`: `minimal` \| `grid`; `layout`: `equal` \| `auto`; `aria-label`: string |
| `<Table.Header>`, `<Table.Body>`, `<Table.Row>` | none |
| `<Table.HeaderCell>` | `align`: `start` \| `center` \| `end` |
| `<Table.RowHeader>` | `align`: `start` \| `center` \| `end` |
| `<Table.Cell>` | `align`: `start` \| `center` \| `end`; `variant`: `subtle` \| `strong` |

- To restyle a Markdown table, wrap it in `<Table variant="grid">` with blank lines around the table. Wrapping an HTML table does nothing: the wrapper is dropped.
- `<Table>` takes no column widths.
- Editor note: a `<Table>` with ragged rows, or cells using `colSpan`/`rowSpan`, stays an opaque MDX block in the visual editor. On theme version 2 the editor slash menu has a "Grid table" insert (grid variant, one header row, two body rows of three cells).

---

## 9. Images

### Markdown image

`![alt](/images/shot.png)`

- Paths are root-relative to the docs repo root. Relative (`./x.png`) paths are NOT supported. External absolute URLs are allowed.
- Max file size 20 MB (larger: host externally).
- Alt text expected for accessibility.
- Block vs inline: an image alone on its line (Markdown image alone in a paragraph, or an `<img>` on its own line) is wrapped in a figure and zooms on click. An image inside running text, a link, a heading or a table cell stays inline and does not zoom.
- DOM: `data-component-item="image"`, element `image-media`; framed images use the Frame component (`frame`, `frame-content`, `frame-caption`, `frame-hint`). Captions come from `<Frame caption>` (Frame spec is elsewhere; here only the DOM names are documented).

### `<img>` HTML/JSX properties

| Property | Values | Effect |
| - | - | - |
| `className` | Tailwind v3 classes | sizing and styling, e.g. `w-[400px] h-auto rounded-lg`; arbitrary values allowed |
| `style` | - | discouraged: causes layout shift |
| `noZoom` | boolean flag | disables click-to-zoom |
| `actions` | flag (= both), or `"copy"`, `"download"`, `"copy,download"` | hover/focus/touch overlay buttons to copy to clipboard or download |
| `actionsPlacement` | `bottom-center` (default), `bottom-left`, `bottom-right`, `top-center`, `top-left`, `top-right` | overlay position |
| `priority` | flag | eager load with high fetch priority. Default is lazy loading, unless `loading` or `decoding` is set on the tag |
| `width` / `height` | numbers | override the auto-detected intrinsic dimensions |

Zoom exclusions: images <= 64px, images inside text, decorative images with `aria-hidden` or the `pointer-events-none` class.
Link images: wrap in `<a href>`; click follows the link instead of zooming; pointer cursor applied automatically.

### Light/dark variants

Two `<img>` tags toggled with Tailwind: `className="block dark:hidden"` for light, `className="hidden dark:block"` for dark. (No dedicated single-tag variant syntax is documented.)

### Optimization pipeline (serving)

Applies to root-relative image paths used in Markdown, `<img>`, component `img`/`icon` props, and `docs.json` logo, background and favicon.

| Behaviour | Detail |
| - | - |
| Formats | AVIF or WebP when supported, original otherwise |
| Compression | recompress, strip metadata (EXIF) |
| Resizing | derived widths up to 2500px; never upscaled |
| Dimensions | intrinsic width/height injected to avoid layout shift |
| Cache | updated file is served at a new URL |
| Not optimized | GIF (keeps animation), SVG, ICO, absolute/external URLs, pages behind authentication |

SVG caveat: the hosted image CDN strips `foreignObject`, which truncates HTML-formatted text (common with draw.io exports); local dev renders differently. A self-hosted implementation need not copy the stripping but should know authors may have worked around it.

---

## 10. Video and iframes

### `<iframe>` (YouTube, Vimeo, Loom)

- Typical: `className="w-full aspect-video rounded-xl"`, `src`, `title`, `allow`, `allowFullScreen`.
- YouTube, Vimeo and Loom iframes render a poster with a play button (`video-embed`); the provider player loads only after click (YouTube thumbnail loads without referrer).
- Stays a plain, eagerly-loaded iframe if the URL contains `autoplay=1`, `controls=0` or `enablejsapi=1`, if `srcDoc` is used, or if positioned absolutely.
- Other iframes load lazily. Restrictions: `srcDoc` or relative `src` run in a sandbox without `allow-same-origin`; event-handler attributes (`onLoad`) are dropped; `fixed`/`sticky` in `style` ignored; `src` not `http`, `https` or relative -> not rendered.
- Wrap iframes in `<Frame>` to keep them inside the text column.

### `<video>` (self-hosted)

| Aspect | Behaviour |
| - | - |
| Player | replaced by the docs video player with own controls and shortcuts |
| Styling | `style` and classes are ignored except `aspect-*` classes; size via `width`/`height` or `aspect-video` |
| Captions | `<track kind="captions" src="/x.vtt" srcLang="en" label="English" default />` children |
| Autoplay | `autoPlay`; with `autoPlay` and no `controls` it becomes a silent loop (`video-loop`): plays only while >= 50% visible, paused for reduced-motion users, pause button on hover/focus |
| JSX attribute casing | `autoPlay`, `playsInline`, `allowFullScreen` |
| Fallback | include fallback text inside the element |

---

## 11. Code: inline and fenced

- Inline code: single backticks.
- Fenced block: three backticks, language, then meta. Blocks are copyable (copy button) and, when the AI assistant is enabled, readers can ask it to explain a block.
- A language must precede any other meta option. A fence with no language and the bare word `nocopy` renders plain text with no copy button.

### Meta option value syntax

- String/boolean values: `""`, `''` or unquoted (`icon=java`, `icon="java"`).
- Expression values (line lists): `{}`, `""` or `''` (`highlight={1-2,5}`, `focus=2,4,5`).
- Turn a boolean off with `="false"` (`lines="false"`, `wrap="false"`, `nocopy="false"`). On theme version 2 `false` disables the option; on version 1 these values wrongly enabled it.

---

## 12. Fence meta options

| Option | Syntax | Behaviour |
| - | - | - |
| Title | text after language: ` ```js Example title `; or `title="utils/hello.js"` | header label; may be multi-word or a path. Inside `<CodeGroup>` it becomes the tab label |
| Icon | `icon="square-js"` (quotes optional) | icon in header; names come from the configured icon library |
| Line numbers | `lines` | gutter numbers |
| Highlight | `highlight={1-2,5}`; shorthand brace form `{1,2,5}` also appears after the title | comma list of numbers and `a-b` ranges |
| Focus | `focus={2,4-5}` or `focus=2,4,5` | emphasises listed lines, de-emphasises others |
| Expandable | `expandable` | collapsed with expand/collapse control for long blocks |
| Wrap | `wrap` | soft-wrap long lines |
| No copy | `nocopy` (or `nocopy="false"` to force the button) | hides copy button. Inside CodeGroup it is per tab |
| Inline buttons | `inline` | buttons beside the code, aligned with line 1, no header. Only for blocks with no title, icon or `expandable`. The LAST lowercase `inline` token in the meta is the flag and is removed from the title |
| Twoslash | `twoslash` (JS/TS only) | hover type info and errors in-editor style |
| Diff | `// [!code ++]` / `// [!code --]` comment at end of line | see below |

### Diff markers

| Comment style | Languages (from source) | Added | Removed |
| - | - | - | - |
| `//` | JS, TS, Java, C, C++, Go, Rust | `// [!code ++]` | `// [!code --]` |
| `#` | Python, Ruby, Bash, YAML | `# [!code ++]` | `# [!code --]` |
| `<!-- -->` | HTML, XML | `<!-- [!code ++] -->` | `<!-- [!code --] -->` |
| `/* */` | CSS | `/* [!code ++] */` | `/* [!code --] */` |
| `--` | SQL, Lua | `-- [!code ++]` | `-- [!code --]` |

- Range form: `[!code ++:3]` marks the current line plus the next 2; `[!code --:5]` the current plus next 4.
- Added lines tint green, removed lines red. Copying the block omits removed lines.
- Diff does not require a `lines` option (examples pair them for readability).

### Ordering

Language first, then free-text title, then flags/properties in any order. Example combining everything: ` ```ts Acme client icon="square-js" lines highlight={2} expandable wrap `.

### Code + CodeGroup

- `<CodeGroup>` wraps several fences into tabs; each fence's title is the tab label; per-tab `nocopy` is honoured. Detailed CodeGroup props are outside these pages.

---

## 13. Highlighter and theme configuration

- Engine: Shiki; all Shiki languages are supported (names per Shiki's language list).
- `docs.json` -> `styling.codeblocks` (default `"system"`):

| Value | Meaning |
| - | - |
| `"system"` | follow site light/dark mode |
| `"dark"` | always dark |
| a Shiki theme name string | that theme for all blocks |
| `{ "theme": "dracula" }` | single Shiki theme, both modes |
| `{ "theme": { "light": "github-light", "dark": "github-dark" } }` | per-mode themes (both keys required) |
| `{ "languages": { "custom": ["/languages/acme.json"] } }` | extra TextMate-grammar JSON files for languages Shiki lacks; array allows several |

### `css-variables` theme

Set the theme to `"css-variables"` and define colours in custom CSS. Any `--mint-token-*` left undefined falls back to the block's text colour.

| Group | Variables |
| - | - |
| Base | `--mint-foreground`, `--mint-background` |
| Tokens | `--mint-token-constant`, `--mint-token-string`, `--mint-token-comment`, `--mint-token-keyword`, `--mint-token-parameter`, `--mint-token-function`, `--mint-token-string-expression`, `--mint-token-punctuation`, `--mint-token-link` |
| ANSI | `--mint-ansi-{black,red,green,yellow,blue,magenta,cyan,white}` and `--mint-ansi-bright-{same eight}`, each with a `-dim` twin, e.g. `--mint-ansi-red`, `--mint-ansi-red-dim`, `--mint-ansi-bright-cyan-dim` (32 variables) |

- DOM hook: `[data-component-item="code-block"]`.

---

## 14. `<CodeBlock>` component

For use inside custom React components; renders with the same chrome as a fence.

| Prop | Type | Notes |
| - | - | - |
| `language` | string | highlighting language |
| `filename` | string | header title |
| `icon` | string | header icon |
| `lines` | boolean | line numbers |
| `wrap` | boolean | soft wrap |
| `nocopy` | boolean | hide copy button |
| `expandable` | boolean | collapse long code |
| `inline` | boolean | buttons beside code; ignored when `filename`, `icon` or `expandable` set |
| `highlight` | string | stringified array, e.g. `"[1,3,4,5]"` |
| `focus` | string | stringified array, same format |

`children` holds the code string.

---

## 15. Custom React components

### Where code lives

- Inline in the page: `export const Counter = () => {...}` in the MDX, then `<Counter />`. It only works on that page.
- Reusable: `.jsx` or `.tsx` file anywhere in the project (convention: `snippets/`), named exports, imported by root-relative path:
  `import { ColorGenerator } from "/snippets/color-generator.jsx"`.
- Do not import one page from another: a page imported by another file becomes a snippet and disappears from the site.
- Snippets may be `.mdx` too; those are imported as content (`import MySnippet from "/snippets/my-snippet.mdx"`).

### Sandbox rules

| Rule | Detail |
| - | - |
| Hooks | `useState`, `useEffect`, `useRef`, `useCallback`, `useMemo`, `useContext`, `useReducer` are pre-injected; no import needed |
| Exports | named only; `export default` unsupported |
| Imports | each file declares its own; page imports do not flow into the snippets it imports |
| JSON | importing `.json` unsupported |
| Code splitting | `React.lazy` and dynamic `import()` unsupported; everything compiles into the page |
| npm | only via the packages feature (section 16); otherwise browser built-ins |
| Styling | Tailwind v3 classes in `className` (generated from class names found in page source, so write them in full, never assembled at runtime); `style` prop discouraged; `not-prose` available to opt out of prose styles |

### Rendering model

- Components imported by name from a snippet, and most inline `export`ed components, render client-side only (absent from server HTML; SEO, layout shift and flash caveats).
- Server-rendered exceptions: MDX snippets imported as content; and an inline-exported component that is a pure template (props placed into HTML elements / built-in components; no state, hooks, function calls, conditionals, event handlers or `style`) AND every usage passes only plain string attributes (e.g. `<HeroCard title="Quickstart" href="/quickstart" />`).
- Built-in components mostly render on the server; prefer them when content must be indexed or not shift.
- No lazy loading of component code. Defer expensive work (fetches, heavy compute) with conditional rendering until user interaction.

---

## 16. Third-party npm packages

Gated: stated as an enterprise-tier feature; unavailable on sites with authentication or personalization (such deployments fail).

| Step | Detail |
| - | - |
| Dependencies | `package.json` beside `docs.json`; only `dependencies` are installed (not dev/peer); must list `react` and `react-dom` |
| Lockfile | `pnpm-lock.yaml` v9 or `package-lock.json`; yarn and bun lockfiles unsupported; exact locked versions installed |
| Enable | `docs.json`: `"packages": {}` |
| Use | import from a package inside a snippet and export a named wrapper component, or import directly in MDX |
| Local preview | install deps, then `mint dev` |

Direct use rules: package components on their own line (not in paragraph, table cell, inline); pass only strings, numbers, booleans as props (wrap functions/arrays/objects/JSX in a snippet); Markdown inside renders as plain HTML (built-in components do not render inside).

`packages` keys:

| Key | Type | Purpose |
| - | - | - |
| `css` | string[] | stylesheet paths inside installed packages (compiled CSS only; no CSS modules; no remote fonts/images in them) |
| `provider` | string | path to a snippet exporting `Provider`; wraps each package component separately (no shared state) |
| `registries` | object | scope -> HTTPS registry URL on default port, publicly reachable without credentials. Unscoped packages use public npm |

Limits: registry versions/ranges/tags only (no git, `file:`, `link:`, `workspace:`, `npm:` aliases); no install scripts or native binaries; output <= 1,000 files, 8 MB per file, 40 MB total, 5 MB gzipped; each component must server-render within 3 s or it becomes browser-only; search, assistant and Markdown export read MDX source, not rendered output; web editor preview does not render package components. Demonstrated libraries: recharts, @paper-design/shaders-react, React Flow, Tiptap, Base UI, Motion. Remove `packages` and redeploy to disable.

---

## 17. Gaps and ambiguities

- Math engine and delimiters: only `$` and `$$` documented; the inline example uses `$( ... )$`.
- Strikethrough: table says `~text~`, combined examples use `~~`; implement both.
- Italic marker: `_text_` shown; asterisk italics also used in the source.
- Exact Shiki bundle/theme list not stated beyond "all Shiki languages/themes".
- Focus styling (blur amount) and highlight colours not stated.
- Which `highlight` brace shorthand (`{1,2,5}` after title) is canonical is not stated; the property form is.
- Whether `twoslash` needs project tsconfig, and what libs resolve, is not stated.
- Image caption mechanism is Frame-based; no caption syntax on plain Markdown images.
- No explicit documented default for `lines`, `wrap` etc. other than "off unless set".
