# Built-in MDX Components Catalogue

Scope: every built-in MDX component in the Mintlify-compatible authoring format, with exact prop names, types, enum values and defaults, plus the rendering and interaction behaviour an implementation must reproduce. Also covers the shared icon system and how right-panel components change page layout.
Where the public docs give no type or default, this file says "not stated". Identifiers (component names, prop names, enum values) are the compatibility surface; behaviour prose is a clean-room restatement.

Sources: components/accordions, components/badge, components/banner, components/callouts, components/cards, components/code-groups, components/color, components/columns, components/examples, components/expandables, components/fields, components/frames, components/icons, components/index, components/mdx, components/mermaid-diagrams, components/panel, components/prompt, components/responses, components/steps, components/tabs, components/tooltips, components/tree, components/update, components/visibility (all under `/docs/`).

## Table of contents

1. Summary table
2. Cross-cutting rules (className, markdown export, theme versions, removed components)
3. Icon system
4. Right-panel layout (Panel, RequestExample, ResponseExample)
5. Accordion / AccordionGroup
6. Badge
7. Banner (docs.json, not MDX)
8. Callouts (Note, Warning, Info, Check, Danger, Tip, Callout)
9. Card
10. Columns / Column (and CardGroup)
11. CodeGroup
12. Color / Color.Row / Color.Item
13. RequestExample / ResponseExample
14. Expandable
15. ParamField
16. ResponseField
17. Frame
18. Icon
19. MDX
20. Mermaid (code fence)
21. Panel
22. Prompt
23. Steps / Step
24. Tabs / Tab
25. Tooltip
26. Tree / FileTree / Tree.Folder / Tree.File
27. Update
28. Visibility
29. Page-wide synchronisation and anchor rules
30. Gaps, ambiguities, implementation notes

---

## 1. Summary table

| Component | Purpose | Container or leaf |
|---|---|---|
| `Accordion` | Collapsible section with title, optional icon/description | Container |
| `AccordionGroup` | Groups accordions; renders only `Accordion` children | Container |
| `Badge` | Inline label / status chip | Container (text only) |
| `Banner` (docs.json `banner`) | Site-wide dismissible announcement bar | Config object, not an MDX tag |
| `Note` `Warning` `Info` `Check` `Danger` (`Tip` on theme v1) | Typed callouts with preset icon and colour | Container |
| `Callout` | Generic callout with custom icon | Container |
| `Card` | Visual link/content container | Container |
| `Columns` | Responsive 1-4 column grid; styles child cards | Container |
| `Column` | Wrapper for arbitrary content inside `Columns` | Container |
| `CardGroup` | Older name of the card grid; removed in theme v2 (use `Columns`) | Container |
| `CodeGroup` | Tabbed (or dropdown) set of code blocks | Container |
| `Color` | Colour swatch palette | Container |
| `Color.Row` | Titled row of swatches (table variant) | Container |
| `Color.Item` | One swatch | Leaf |
| `RequestExample` | Code examples pinned in right panel | Container |
| `ResponseExample` | Response code pinned in right panel under request | Container |
| `Expandable` | Toggle for nested fields | Container |
| `ParamField` | API parameter docs (adds playground input) | Container |
| `ResponseField` | API response value docs | Container |
| `Frame` | Bordered wrapper with caption/hint for media | Container |
| `Icon` | Inline icon | Leaf |
| `MDX` | Compile its children as MDX (fragment) | Container, no wrapper element |
| Mermaid fence | Diagram from ```` ```mermaid ```` code block | Code fence, not a tag |
| `Panel` | Replaces right-hand panel (TOC) with custom content | Container |
| `Prompt` | Copyable AI prompt card | Container (text) |
| `Steps` | Numbered procedure | Container |
| `Step` | One step | Container |
| `Tabs` | Switchable panels | Container |
| `Tab` | One panel | Container |
| `Tooltip` | Hover/tap definition on a text trigger | Container (text or one link) |
| `Tree` / `FileTree` | File/folder tree (aliases) | Container |
| `Tree.Folder` | Folder node | Container |
| `Tree.File` | File node | Leaf |
| `Update` | Changelog entry with label, tags, RSS entry | Container |
| `Visibility` | Audience-conditional content | Container, no wrapper element |

Also referenced in the components index but specified on other pages (outside this file): `List`, `Table`, `Quote` (Markdown-formatting components), `Tile`, `View`, `GitHub` (removed in theme v2).

---

## 2. Cross-cutting rules

- **className**: every built-in component accepts `className`; the renderer merges it with the component's own classes (Tailwind classes including arbitrary values such as `w-[350px]`, and classes from a custom CSS file, must work). Exceptions: `Banner`, `MDX`, `Visibility` do not accept `className` (Banner is docs.json config; the other two render children without a wrapper element). Where `className` lands differs per component and is noted in each section (for example `Tab`: the content panel, not the tab label; `Frame`: the content inside, not the frame; `Tooltip`: the trigger).
- **Component-selector hook**: callouts expose `data-component-item="alert"` for custom CSS targeting. Other selector attributes are not stated on these pages.
- **Markdown page views** (`.md` URLs, `llms-full.txt`): components degrade to Markdown. Accordion becomes a blockquote opening with `[accordion]` plus its title; Card becomes a blockquote opening with `[card]` (title is a link when `href` is set); Tab becomes a blockquote opening with `[tab]` plus title; Step becomes a numbered bold title such as `**1. First step**` (honours `stepNumber`). Callouts become GitHub-style alert blockquotes (`[!NOTE]`, `[!WARNING]`, `[!TIP]`, `[!CAUTION]`; `Info` maps to NOTE, `Check` to TIP, `Danger` to CAUTION, `Warning` to WARNING, as seen in the rendered exports). Frame, Panel and others are not specified. Visibility has explicit rules (section 28).
- **Theme versions**: themes have versions 1 and 2. Theme v2 removes `<Tip>`, `<CardGroup>`, `<Tile>`, `<View>`, `<GitHub>`. Some props only apply on v1 (Callout `title` ignored on v1; Prompt on v1 shows only `description` and uses a different Cursor button; Mermaid `placement` is v1 editor-only). Implementers targeting v2 can skip the removed components; supporting `Tip` and `CardGroup` as aliases is a safe superset (not mandated).
- **Inline Markdown in string props**: `title` on Accordion, Card, Step, Tab and `title` on Color.Row accept inline Markdown (`**bold**`, `_italic_`, inline code). Frame `caption` accepts links, bold, italic, inline code only. Prompt `description` accepts links, bold, italic, inline code; other Markdown/HTML shows as plain text.
- **Blank-line rule**: block Markdown inside a JSX container parses as block content only if separated from the tags by blank lines (called out explicitly for `MDX`, `Tree`/`FileTree`, `CodeGroup`, `RequestExample`, `ResponseExample`, `Column`).

---

## 3. Icon system

### Libraries and resolution

`icons.library` in docs.json selects the library used to resolve bare icon names. Supported values named in these pages: `fontawesome`, `lucide`, `tabler`. The default library is not stated on these pages (see docs.json appearance settings spec).

An `icon` string value on components that take `icon` resolves, in this order of meaning:

| Form | Example | Notes |
|---|---|---|
| Library icon name | `rocket`, `circle-check` | Looked up in the library chosen by `icons.library` |
| Single emoji | a lightbulb or rocket emoji | A single emoji character only; no colour applied on `Icon` |
| External URL | `https://example.com/icon.png` | Externally hosted image |
| Project path | `/images/my-icon.svg` | File in the docs project |
| SVG in braces | `icon={<svg ...>...</svg>}` | JSX-compatible inline SVG; adjust `height`/`width`; (author flow: convert with an SVGR tool, copy the `<svg>` element, wrap in braces) |

The `Icon` component is stricter: `icon` accepts only library name or single emoji; custom images go through `src` (project path or URL). Tabs `icon` is documented as library icon, single emoji, URL, or relative path (SVG-in-braces is not listed for Tab).

The list of resolvers is the same on: Accordion, Badge, Callout, Card, Step (full list incl. SVG); Tab (list without SVG); Icon (`icon` + separate `src`).

### iconType (Font Awesome only; ignored for other libraries)

| Component(s) | Allowed values |
|---|---|
| Accordion, Badge, Callout, Card, Step | `regular`, `solid`, `light`, `thin`, `sharp-solid`, `sharp-regular`, `sharp-light`, `sharp-thin`, `sharp-duotone-solid`, `duotone`, `brands` |
| Icon, Tab | `regular`, `solid`, `light`, `thin`, `sharp-solid`, `duotone`, `brands` (shorter list as documented) |

The default style when `iconType` is omitted is not stated. A superset implementation should accept the longer list everywhere.

### Colour and size

Only `Card` (`color`, hex) and `Icon` (`color` hex, `size` number in px) take icon colour/size props. `Icon` without `color` inherits the surrounding text colour; colour is not applied to emoji. Badge alert colours (`info`, `success`, `warning`, `destructive`) bring their own icon.

---

## 4. Right-panel layout (Panel, RequestExample, ResponseExample)

- The default right column of a page holds the table of contents. If a page contains `Panel`, its contents replace the TOC in that column.
- `RequestExample` and `ResponseExample` render in the right column on desktop, stacked in that order (response beneath request), forming a two-column layout whose examples stay visible while the main column scrolls. The column width is fixed and not configurable.
- If a page also has a `Panel`, every `RequestExample` / `ResponseExample` on that page must be placed inside the `Panel`.
- Below a viewport width of 1324px, the panel is not a side column; its content appears after the page content. On mobile the example components render as ordinary inline code blocks that scroll with the page.
- Pages with frontmatter `mode: "custom"` have no right panel, so `Panel` content is not shown.
- On an OpenAPI endpoint page, `RequestExample`/`ResponseExample` replace the generated examples.
- For full-width examples, authors use a plain code block or `CodeGroup` in the main flow instead.
- Because the panel replaces the TOC, a page with a `Panel` has no TOC in that column (headings are not listed there; the page does not state any alternative).

---

## 5. Accordion / AccordionGroup

Behaviour: a collapsible section. Collapsed by default; the header (title, optional icon, optional description) is the toggle. Any content may be nested, including other components and code blocks. Opening an accordion updates the URL hash so the open section is deep-linkable; the hash target is the `id` prop, defaulting to the same value as `title`. (Whether load with a matching hash auto-opens the section is implied by "share direct links" but not stated explicitly; implement it.) Keyboard behaviour: not stated (use a native disclosure/button pattern).

`AccordionGroup` renders only `Accordion` children (other children are not rendered); each accordion in the group still toggles independently (multiple can be open). It accepts `className`.

### Accordion props

| prop | type | default | behaviour |
|---|---|---|---|
| `title` | string, required | none | Header text; inline Markdown supported |
| `description` | string | not stated | Detail line below the title in the collapsed preview |
| `defaultOpen` | boolean | `false` | Initial open state |
| `id` | string | same value as `title` | Anchor id for hash links |
| `icon` | string (or JSX SVG) | none | See icon system |
| `iconType` | string | not stated | Font Awesome style, see section 3 |
| `className` | string | none | Extra classes (also accepted by `AccordionGroup`) |

```mdx
<AccordionGroup>
  <Accordion title="Install Acme CLI" defaultOpen>Run `npm i -g acme`.</Accordion>
  <Accordion title="Troubleshooting" icon="wrench">See the Acme status page.</Accordion>
</AccordionGroup>
```

---

## 6. Badge

Behaviour: inline chip, usable inside running text or standalone. Alert colours include an icon automatically. Hover tooltip is mentioned in the page summary but no prop for it is documented (not stated).

| prop | type | default | behaviour |
|---|---|---|---|
| `color` | string | `gray` | One of `gray`, `violet`, `sky`, `teal`, `plum`, `crimson`, `info`, `success`, `warning`, `destructive` |
| `type` | string | `default` for `gray`/`violet`/`sky`/`teal`/`plum`/`crimson`; `color` for `info`/`success`/`warning`/`destructive` | `default` = neutral background with tinted icon; `color` = tinted background and text. Values: `default`, `color` |
| `size` | string | `inline` | `inline` (in text) or `base` (standalone) |
| `icon` | string | none | See icon system |
| `iconType` | string | not stated | Font Awesome style |
| `className` | string | none | Extra classes |

```mdx
Requires <Badge color="violet">Acme Pro</Badge>. <Badge icon="star" color="sky" size="base">New</Badge>
```

---

## 7. Banner

Not an MDX tag: configured by the `banner` key in docs.json and rendered above every page. Also allowed per language inside `navigation.languages[]`.

| prop | type | default | behaviour |
|---|---|---|---|
| `content` | string, required | none | Banner text; basic MDX formatting only (links, bold, italic); custom components unsupported |
| `dismissible` | boolean | `false` | When true a close button shows; once closed it stays hidden for that visitor until the banner content changes (persistence keyed to content) |
| `type` | string | `info` | `info` (announcements), `warning` (cautions, maintenance), `critical` (urgent) |
| `color` | object | none | Custom tint; overrides the colour implied by `type`; text uses a darker shade of the same hue |
| `color.light` | string (hex) | none | Light-mode colour; if only `dark` given, used for light mode too |
| `color.dark` | string (hex) | none | Dark-mode colour; if only `light` given, used for dark mode too |

Fallback order: language-specific `banner` for the current language first, else the global `banner`. Banner does not accept `className`.

```json
"banner": { "content": "Acme 2.0 is live. [Changelog](/changelog)", "type": "info", "dismissible": true }
```

---

## 8. Callouts

Components: `Note`, `Warning`, `Info`, `Check`, `Danger` (typed, preset icon and colour), `Callout` (generic, custom icon). `Tip` also exists on theme v1 (removed on v2); the callouts page does not describe it. Typed callouts without a `title` show their type name as a title, translated into the page language. Styling hook: `[data-component-item="alert"]`.

| prop | type | default | behaviour |
|---|---|---|---|
| `title` | string (plain text) | typed: type name localised; generic: none | Heading above content. Accepted by `Callout` and typed callouts. A generic `Callout` with `icon` and no title shows content beside the icon. Ignored on theme v1 |
| `icon` | string | preset for typed | Custom icon; documented for the generic `Callout` |
| `iconType` | string | not stated | Font Awesome style |
| `className` | string | none | Accepted by `Callout` and typed callouts |

Typed callouts have no documented props other than `title` and `className`. Children are Markdown/MDX.

```mdx
<Warning title="Back up first">Acme migrations are not reversible.</Warning>
<Callout icon="key" iconType="regular">Keep your Acme key secret.</Callout>
```

---

## 9. Card

Behaviour: a bordered container with optional icon or image, title, body and link.
- With `href` the whole card is clickable (navigates). With `cta` set, only the CTA link is clickable (card body is not). The CTA ends with an external-link arrow when `href` is an absolute URL, otherwise a chevron.
- `img` places an image at the top; a card with `img` does not show its `icon`. With `horizontal`, the image becomes a cropped thumbnail beside the text.
- `horizontal` gives a compact side-by-side layout.
- `variant` styles: `background` (default), `plain`, `separator`. `separator` needs a vertical (non-horizontal) card with an icon. Inside `Columns`, the card takes the variant set on `Columns`.

| prop | type | default | behaviour |
|---|---|---|---|
| `title` | string | not stated | Card title; inline Markdown; becomes a link if `href` |
| `icon` | string | none | See icon system; hidden if `img` set |
| `iconType` | string | not stated | Font Awesome style |
| `color` | string | not stated | Icon colour, hex (e.g. `#FF6B6B`) |
| `href` | string | none | Navigation target |
| `horizontal` | boolean | `false` | Compact horizontal layout |
| `img` | string | none | URL or local path; top of card (thumbnail if horizontal) |
| `cta` | string | none | Link text at card bottom; makes only that link clickable |
| `variant` | string | `background` | `background` \| `plain` \| `separator` |
| `className` | string | none | Extra classes |

```mdx
<Card title="Quickstart" icon="rocket" href="/quickstart" cta="Start building">
  Deploy your first Acme project in five minutes.
</Card>
```

---

## 10. Columns / Column (and CardGroup)

Behaviour: responsive grid. `Columns` is most often used for cards but any children work; `Column` wraps arbitrary content (text, code) so it flows as one grid cell. In a container narrower than 672px, at most two columns show per row. `CardGroup` is the legacy name for the card grid (theme v1 only; removed in v2); its props are not documented in this range, assume the same as `Columns`.

| prop | type | default | behaviour |
|---|---|---|---|
| `cols` | number | `2` | Columns per row, 1 to 4 |
| `joined` | boolean | `false` | Put the cards on one shared surface with dividers between them |
| `variant` | string | `background` | Style applied to every child card: `background`, `plain`, `separator`. A joined group always uses `background`. `separator` needs vertical cards with icons |
| `className` | string | none | Extra classes on the container |

`Column` has no documented props.

```mdx
<Columns cols={3} joined>
  <Card title="Auth" icon="key" />
  <Card title="Billing" icon="credit-card" />
  <Card title="Webhooks" icon="bell" />
</Columns>
```

---

## 11. CodeGroup

Behaviour: wraps two or more fenced code blocks into one tabbed widget. Each block's title (the text after the language on the fence info string) is the tab label; with no title the tab shows the language name. Styling inherits from docs.json `styling.codeblocks`.

Sync: code groups synchronise with other code groups and with `Tabs` on the same page when labels match exactly; choosing a label in one switches all matching ones. (Persistence across pages or reloads is not stated.)

| prop | type | default | behaviour |
|---|---|---|---|
| `dropdown` | boolean | `false` | Replace tabs with a language dropdown selector |
| `className` | string | none | Extra classes on the container |

Markup rule: put blank lines between the `<CodeGroup>` tag and the fences. Only code blocks are children.

````mdx
<CodeGroup>

```js acme.js
import acme from "acme";
```

```python acme.py
import acme
```

</CodeGroup>
````

---

## 12. Color

Display component for palettes.

### Color

| prop | type | default | behaviour |
|---|---|---|---|
| `variant` | string, required | none | `compact` (grid of name + value) or `table` (labelled rows) |
| `children` | `Color.Item` \| `Color.Row`, required | none | Items (compact) or rows (table) |
| `className` | string | none | Extra classes |

### Color.Row

| prop | type | default | behaviour |
|---|---|---|---|
| `title` | string | none | Row label; inline Markdown supported |
| `children` | `Color.Item`, required | none | Swatches in the row |

### Color.Item

| prop | type | default | behaviour |
|---|---|---|---|
| `name` | string | none | Label for the colour |
| `value` | string, required | none | Any CSS colour (hex, rgb, rgba, hsl, oklch...). Invalid value renders an empty tile |

```mdx
<Color variant="table">
  <Color.Row title="Brand">
    <Color.Item name="acme-500" value="#3B82F6" />
  </Color.Row>
</Color>
```

---

## 13. RequestExample / ResponseExample

Behaviour: like `CodeGroup` but the widget is pinned to the right panel (section 4). Multiple code blocks per component are allowed; every block must have a title (used as tab label). Response sits beneath request.

Both accept:

| prop | type | default | behaviour |
|---|---|---|---|
| `dropdown` | boolean | not stated (tabs) | Show a language dropdown instead of tabs |

`className` is not documented for these two (the global rule says all built-ins accept it). Blank lines required around fences.

````mdx
<RequestExample>

```bash Request
curl -X POST https://api.acme.test/v1/items
```

</RequestExample>
<ResponseExample>

```json Response
{ "ok": true }
```

</ResponseExample>
````

---

## 14. Expandable

Behaviour: a toggle for nested content, typically child `ResponseField`/`ParamField` entries. Closed by default. Toggle label is "Show" or "Hide" followed by `title`; with no `title` it shows a child count such as "Show 3 children". Outside a field, it renders as an accordion titled with its `title`.

| prop | type | default | behaviour |
|---|---|---|---|
| `title` | string | none | Name of the object shown in the toggle label |
| `defaultOpen` | boolean | `false` | Open on load |
| `className` | string | none | Extra classes |

```mdx
<ResponseField name="user" type="User">
  <Expandable title="properties">
    <ResponseField name="email" type="string">Primary email.</ResponseField>
  </Expandable>
</ResponseField>
```

---

## 15. ParamField

Documents a request parameter. Adding a `ParamField` also adds an input to the API playground. Children are the Markdown description. The location attribute is one of four mutually exclusive prop names whose value is the parameter name.

| prop | type | default | behaviour |
|---|---|---|---|
| `query` \| `path` \| `body` \| `header` | string | none | Parameter location; the value is the parameter name (e.g. `path="id"`) |
| `type` | string | not stated | Supports `number`, `string`, `boolean`, `object`; arrays via `[]` suffix (e.g. `string[]`) |
| `required` | boolean | not stated | Marks required |
| `deprecated` | boolean | not stated | Marks deprecated |
| `default` | any | none | Value populated when request value is empty |
| `placeholder` | string | none | Playground input placeholder |
| `pre` | string[] | none | Labels shown before the parameter name |
| `post` | string[] | none | Labels shown after the parameter name |
| `children` | string (Markdown) | none | Description |
| `className` | string | none | Extra classes |

Rendering (from the examples): name in bold, type in a code chip, a "required" marker when set, description below.

```mdx
<ParamField path="project_id" type="string" required>Acme project identifier.</ParamField>
```

---

## 16. ResponseField

Documents a returned value. Also used on ordinary pages to list types of anything.

| prop | type | default | behaviour |
|---|---|---|---|
| `name` | string, required | none | Name of the value |
| `type` | string, required | none | Any arbitrary string |
| `default` | string | none | Default value |
| `required` | boolean | not stated | Shows "required" beside the name |
| `deprecated` | boolean | not stated | Marks deprecated |
| `pre` | string[] | none | Labels before the name |
| `post` | string[] | none | Labels after the name |
| `className` | string | none | Extra classes |

Nesting: `Expandable` inside a `ResponseField` holds child fields; `ResponseField` may nest within `Expandable`.

```mdx
<ResponseField name="id" type="string" required>Unique Acme object id.</ResponseField>
```

---

## 17. Frame

Behaviour: wraps images, video or other visuals with consistent border/styling for visual separation. `caption` renders below the content; `hint` renders before (above) the frame. A frame around a single video, or a YouTube, Vimeo or Loom embed, renders as the video player with the caption under it. A `<video autoPlay>` without `controls` plays as a silent loop.

| prop | type | default | behaviour |
|---|---|---|---|
| `caption` | string | none | Text below content; links, bold, italic, inline code only (other Markdown shows as plain text) |
| `hint` | string | none | Text preceding the frame |
| `className` | string | none | Classes applied to the content inside the frame (not the outer frame) |

```mdx
<Frame caption="The Acme **dashboard**" hint="Home screen">
  <img src="/images/dashboard.png" alt="Acme dashboard" />
</Frame>
```

---

## 18. Icon

Inline icon, flows in paragraphs and headings. One of `icon` or `src` is required.

| prop | type | default | behaviour |
|---|---|---|---|
| `icon` | string | none | Library icon name (per `icons.library`) or single emoji |
| `src` | string | none | Project path or URL to a custom image, used instead of `icon` |
| `iconType` | string | not stated | Font Awesome: `regular`, `solid`, `light`, `thin`, `sharp-solid`, `duotone`, `brands` |
| `color` | string | inherits surrounding text colour | Hex; not applied to emoji |
| `size` | number | not stated | Pixels |
| `className` | string | none | Extra classes |

```mdx
Click <Icon icon="gear" iconType="solid" size={16} /> to open Acme settings.
```

---

## 19. MDX

Behaviour: compiles children as MDX in a fragment, so headings, fences, tables and components can sit inside JSX expressions and conditionals. Renders no wrapper element; accepts no `className`; no other props documented.

Rules:
- Typical use: `{cond ? (<MDX>...</MDX>) : (<MDX>...</MDX>)}`; only the active branch renders.
- Top-level block form is allowed; leave a blank line after the opening tag so content parses as block Markdown.
- Inside expressions the common leading indentation is stripped.
- Headings inside `<MDX>` appear in the table of contents, including headings in branches that do not render.
- Code fences and inline code inside `MDX` behave like page-root code: raw `<`, `>`, `{`, `}` need no escaping. Character references in fragment code decode (`&lt;` shows `<`; write `&amp;lt;` to show literal `&lt;`).
- Limits (build fails if exceeded): nesting depth 8; at most 500 `MDX` fragments expanded inside expressions per page.

---

## 20. Mermaid

Authored as a fenced code block with language `mermaid`, not a JSX tag. The info string accepts props.

| prop | type | default | behaviour |
|---|---|---|---|
| `title` | string | none | Shown in diagram header and full-screen view; accessible name for screen readers. Syntax `title="..."` |
| `actions` | boolean | `true` | Show or hide zoom and full-screen buttons. Syntax `actions={false}` |
| `className` | string | none | Extra classes on the diagram container |
| `placement` | not stated | not stated | Mentioned only as an editor-set property on theme v1 sites |

Behaviour:
- Renders all Mermaid diagram types.
- ELK layout supported: a first-line `%%{init: {'flowchart': {'defaultRenderer': 'elk'}}}%%` directive enables it.
- Controls: zoom buttons and full-screen view. Mouse/trackpad zoom requires holding Ctrl or Cmd while scrolling (or pinch); plain scroll scrolls the page.
- Full-screen view (editor): code beside live preview; zoom with toolbar, wheel, `+` / `-`; `0` resets view; `Esc` closes.
- Colours follow the site theme and switch with dark mode. Mermaid themes and `themeVariables` set via `%%{init}%%` have no effect (ignore them).

````mdx
```mermaid title="Deploy flow"
flowchart LR
  A[Push] --> B[Build] --> C[Deploy]
```
````

---

## 21. Panel

Container whose children replace the page's right-hand panel (TOC). See section 4 for layout rules. Contains any components; `RequestExample`/`ResponseExample` on the same page must be inside it.

| prop | type | default | behaviour |
|---|---|---|---|
| `className` | string | none | Extra classes on the panel container |

```mdx
<Panel>
  <Info>Acme rate limit is 100 requests per minute.</Info>
</Panel>
```

---

## 22. Prompt

Behaviour: a card showing an AI prompt that readers copy or open in an AI tool. Card text is the prompt body clamped to four lines with a "Show all" button (theme v2). Default action is Copy (copies `children` text to clipboard). The `cursor` action adds an "Open in" menu with Claude, ChatGPT and Cursor beside the copy button; the ChatGPT target opens with the prompt pre-filled but not sent. On theme v1 the card shows only `description` (not the prompt text), and `cursor` adds an "Open in Cursor" button instead of the menu.

| prop | type | default | behaviour |
|---|---|---|---|
| `description` | string, required | none | Text on the card; links, bold, italic, inline code; other Markdown/HTML as plain text |
| `children` | string, required | none | The prompt text itself (copied / opened); the example body is Markdown text |
| `actions` | array | `["copy"]` | Valid values `"copy"`, `"cursor"` |
| `className` | string | none | Extra classes |

```mdx
<Prompt description="Review an Acme config." actions={["copy", "cursor"]}>
Review my acme.yaml and list risky settings.
</Prompt>
```

---

## 23. Steps / Step

Behaviour: numbered sequential procedure. Step numbers derive from position unless overridden. Step titles can contain clickable links (relative links resolve from the current page). Each step has an anchor (see `id`, `noAnchor`) and its title takes part in the TOC navigation (per `id` description: "anchor linking and table of contents navigation"; exact heading levels in the TOC are not stated, though `titleSize` of `h2`/`h3`/`h4` suggests real heading semantics).

### Steps props

| prop | type | default | behaviour |
|---|---|---|---|
| `children` | `ReactElement<StepProps>[]`, required | none | `Step` components |
| `titleSize` | string | `p` | `p`, `h2`, `h3`, `h4` |
| `variant` | string | `timeline` | `timeline` (markers joined by a line) or `divided` (steps separated by lines, zero-padded numbers) |
| `marker` | string | `box` | Marker in a timeline: `box`, `circle`, `dot`, `number` |
| `line` | string | `solid` | Timeline connecting line: `solid`, `dashed` |
| `background` | boolean | not stated | Adds a background to a `divided` list |
| `start` | number | not stated | Number of the first step |
| `className` | string | none | Extra classes on container |

### Step props

| prop | type | default | behaviour |
|---|---|---|---|
| `title` | string, required | none | Primary text next to the indicator; inline Markdown; links clickable |
| `description` | string | none | Line of text under the title |
| `children` | string \| ReactNode | none | Step content |
| `icon` | string | none | Indicator icon; see icon system |
| `iconType` | string | not stated | Font Awesome style |
| `stepNumber` | number | position | Number shown on this step; later steps keep position-based numbers |
| `titleSize` | string | `p` | `p`, `h2`, `h3`, `h4` (per step) |
| `id` | string | not stated | Custom anchor id |
| `noAnchor` | boolean | `false` | Hide the anchor link for the step |
| `className` | string | none | Extra classes |

```mdx
<Steps variant="timeline" marker="circle">
  <Step title="Install">Run `npm i acme`.</Step>
  <Step title="Configure" description="Add your key">Create `acme.json`.</Step>
</Steps>
```

---

## 24. Tabs / Tab

Behaviour: switchable panels; one visible at a time. The tab bar is a row of tab labels (with optional icon); content of the active tab is shown below. Any components may appear inside a tab.

Sync: tabs with equal titles stay in sync across the page (select "JavaScript" in one group and all groups with a "JavaScript" tab follow). Tabs also sync with `CodeGroup`s whose labels match. Disable per group with `sync={false}`. Persistence beyond the page is not stated. Anchor: each tab has an id (`id` prop, default same value as `title`) for linking; hash behaviour on selection is not stated in detail.

Keyboard behaviour: not stated (implement standard tablist: arrow keys, Home/End).

### Tabs props

| prop | type | default | behaviour |
|---|---|---|---|
| `defaultTabIndex` | number | `0` | Zero-based initially selected tab |
| `sync` | boolean | `true` | Sync with same-titled tabs and code groups |
| `borderBottom` | boolean | not stated | Draws a divider under the tabs |
| `className` | string | none | Extra classes on container |

### Tab props

| prop | type | default | behaviour |
|---|---|---|---|
| `title` | string, required | none | Tab label; sync key; inline Markdown supported |
| `id` | string | same as `title` | Anchor id |
| `icon` | string | none | Library icon, emoji, URL, or relative path |
| `iconType` | string | not stated | Font Awesome only: `regular`, `solid`, `light`, `thin`, `sharp-solid`, `duotone`, `brands` |
| `className` | string | none | Classes on the content panel, not on the tab label |

```mdx
<Tabs>
  <Tab title="npm" icon="box">npm i acme</Tab>
  <Tab title="pnpm">pnpm add acme</Tab>
</Tabs>
```

---

## 25. Tooltip

Behaviour: contextual definition on hover (desktop) or tap (touch; tap toggles open/closed). A text trigger shows a dashed underline and an info icon after its last word. A tooltip holds only `headline` and `tip` text, so it cannot contain a link.
- If the only child is a link, the link is the trigger: keeps link styling, no info icon.
- If the trigger mixes plain text and a link, the tooltip does not render.

| prop | type | default | behaviour |
|---|---|---|---|
| `tip` | string, required | none | Tooltip body |
| `headline` | string | none | Text shown before the tip |
| `iconPosition` | string | `right` | Side of the info icon: `right`, `left`, `none` (hides icon) |
| `className` | string | none | Classes on the trigger |

```mdx
<Tooltip headline="SLA" tip="Service level agreement.">SLA</Tooltip> credits apply to Acme Pro.
```

---

## 26. Tree / FileTree / Tree.Folder / Tree.File

Behaviour: collapsible hierarchy for files and folders. `<Tree>` and `<FileTree>` are aliases and either tag works with either syntax.

Two authoring syntaxes:
1. Markdown list inside the tag (blank lines after opening tag and before closing tag). A trailing slash marks a folder; items with nested children are folders; folders with nested items expand by default. Names strip inline formatting (code, bold, italic).
2. Component syntax with `Tree.Folder` and `Tree.File` for per-folder control (`defaultOpen`, `openable`, `highlight`).

Highlight: `highlight` marks the active item, tinted with the site primary colour via the `--tree-highlight` CSS variable (overridable on the `Tree` root with `style`). Highlighting a folder also tints its descendants. Screen readers announce highlighted items as highlighted.

Keyboard (tree widget): Up/Down move through visible items; Right expands a closed folder or moves to the first child of an open one; Left collapses an open folder or moves to the parent; Home / End jump to first / last visible item; Enter or Space toggles a folder; `*` expands all sibling folders at the current level; typing characters jumps to items starting with them (type-ahead).

### Tree props

| prop | type | default | behaviour |
|---|---|---|---|
| `className` | string | none | Extra classes on container |
| `style` | object | not stated | Used in the docs to set `--tree-highlight` |

### Tree.Folder

| prop | type | default | behaviour |
|---|---|---|---|
| `name` | string, required | none | Folder label |
| `defaultOpen` | boolean | `false` | Initially expanded |
| `openable` | boolean | `true` | If false the folder is non-interactive |
| `highlight` | boolean | `false` | Mark as active item; tint descendants |

### Tree.File

| prop | type | default | behaviour |
|---|---|---|---|
| `name` | string, required | none | File label |
| `highlight` | boolean | `false` | Mark as active item |

```mdx
<Tree>
  <Tree.Folder name="src" defaultOpen>
    <Tree.File name="index.ts" highlight />
  </Tree.Folder>
  <Tree.File name="acme.config.ts" />
</Tree>
```

---

## 27. Update

Behaviour: one changelog entry. Layout: a date column (showing `label` exactly as written) beside a timeline; to its right the title or version, tags, and content. Entries that sit adjacent (separated only by blank lines) form one changelog. If every label in a changelog is a date, the changelog groups updates by month. Tags appear as badges in the title row and as filters in the changelog toolbar (search/filter toolbar specified on the changelog page). Each update has an anchor, derived from `label` by the same automatic heading-anchor rules (so labels should be unique) and generates an RSS feed entry.

RSS: entries are pure Markdown only (components, code blocks, inline code, raw HTML dropped). Without `rss`: updates with Markdown headings emit one entry per heading; updates without headings emit one entry titled by `label`. With `rss`, a single entry with the given title/description is emitted.

| prop | type | default | behaviour |
|---|---|---|---|
| `label` | string, required | none | Date/label in the date column; anchor source |
| `tags` | string[] | none | Badges and toolbar filters |
| `description` | string | none | If it looks like a version (`v2.4.0`, `1.2`) it shows as the version; otherwise it is the update title |
| `rss` | object | none | Custom RSS entry |
| `rss.title` | string | none | Entry title |
| `rss.description` | string | none | Entry description |
| `rss.date` | string | derived from Git history | Publication date e.g. `"2026-06-23"`; invalid dates are ignored (fallback to Git date). A self-hosted implementation without Git history needs another fallback (not stated) |
| `className` | string | not documented | Global rule applies |

```mdx
<Update label="2026-03-01" description="v1.4.0" tags={["API"]}>
  ## Batch endpoints
  Acme now supports batch create.
</Update>
```

---

## 28. Visibility

Behaviour: audience-conditional content; renders no wrapper element and accepts no `className`. `for` must be a static value; a computed value (variable, conditional expression) causes the content to be excluded from Markdown output.

| prop | type | default | behaviour |
|---|---|---|---|
| `for` | string \| object, required | none | Audience (see table) |

| `for` value | Web (HTML) | Markdown output (`.md`, `llms-full.txt`) |
|---|---|---|
| `"humans"` | shown | excluded |
| `"agents"` | hidden | included |
| `"signed-in"` | shown to readers with an active session | excluded |
| `"signed-out"` | shown to readers not signed in | included |
| `{ groups: [...] }` | shown to signed-in readers in at least one listed group | excluded |
| `{ groups: { includes: [...], excludes: [...] } }` | shown to readers matching `includes` and in no `excludes` group; at least one list required | excluded |

Group rules: `excludes` beats `includes`; an excludes-only rule renders for everyone outside the excluded groups, including signed-out readers; `groups: ["*"]` means every signed-in reader; `*` is not allowed in `excludes`. Markdown output is identical for all readers: `signed-in` and every `groups` rule are removed (even excludes-only), `signed-out` content is kept.

Other rules:
- Same rules apply to `<Visibility>` inside snippets and custom components.
- The assistant, MCP server, and search/page-content APIs follow the same sign-in and group rules as the site.
- On authenticated sites, `signed-in`/`groups` content is only sent to matching readers (absent from page source for others). With personalization and no authentication, hiding is client-side only and the content is still delivered to the browser (security caveat).
- Local preview (`mint dev`): every Visibility block is shown in a labelled frame whose header names the audience and where it appears; an invalid `for` shows header "Hidden." Deployed sites show no frames.
- Interactive/JS-built components produce little in Markdown output; pair `for="humans"` interactive content with a static `for="agents"` equivalent. Markdown output never includes component source or imported data.

```mdx
<Visibility for="humans"><Note>Click **Deploy** in the Acme console.</Note></Visibility>
<Visibility for="agents">Call `POST /v1/deploy`.</Visibility>
<Visibility for={{ groups: ["admin"] }}>Admin-only notes.</Visibility>
```

---

## 29. Page-wide synchronisation and anchor rules

| Concern | Rule |
|---|---|
| Tab / CodeGroup sync | Same-page; match by exact title/label; `Tabs sync={false}` opts out. `RequestExample`/`ResponseExample` sync participation not stated |
| Accordion anchor | `id` prop, default = `title`; hash updates on open |
| Tab anchor | `id` prop, default = `title` |
| Step anchor | `id` prop; `noAnchor` hides the anchor link; used in TOC navigation |
| Update anchor | Derived from `label` using the automatic heading-anchor ID rules (defined on the text-formatting page, not in this range) |
| TOC | Headings inside `MDX` fragments are listed (even in inactive branches); a `Panel` replaces the TOC column |
| Dark mode | Banner has distinct `color.light` / `color.dark`; Mermaid colours follow theme and dark mode; Tree highlight uses the primary colour; other components follow theme tokens (no per-component dark props) |

---

## 30. Gaps, ambiguities, implementation notes

- No keyboard behaviour is documented for Accordion, Tabs, Expandable, Prompt or Banner. Use WAI-ARIA disclosure/tablist patterns.
- Whether a URL hash on load auto-opens the matching Accordion/selects the matching Tab is implied, not specified.
- Persistence of tab/code-group selection across reloads or pages is not stated (only same-page sync is).
- `iconType` lists differ between pages (long list vs short list); the default FA style and default icon library are not stated here.
- `Tip` appears in the removed-components list (theme v2) but is not described on the callouts page; `Check` pairs with the TIP-style alert in Markdown export.
- `CardGroup` props are not documented in this range; the Columns page documents the replacement.
- The Prompt `actions` description says `"cursor"` adds an "Open in" menu with Claude, ChatGPT and Cursor; the `actions` valid values list only `copy` and `cursor`.
- `ParamField` `type`/`required`/`deprecated` defaults are not stated; the ParamField page says `type` supports four names but ResponseField accepts any string.
- `Update` RSS date fallback relies on Git history, which a self-hosted build may not have.
- Heading/TOC entries produced by `Steps` titles are not specified.
- `Badge` hover tooltip is mentioned in a page summary with no corresponding prop.
- `RequestExample`/`ResponseExample`: no `className` prop documented; default layout (tabs) inferred.
