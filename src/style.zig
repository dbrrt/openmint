pub const css =
    \\:root {
    \\  --primary: #0D9373;
    \\  --primary-light: #3EE0A0;
    \\  --accent: var(--primary);
    \\  --accent-ink: #ffffff;
    \\  --radius: 12px;
    \\  --bg: #ffffff;
    \\  --bg-subtle: #f7f7f6;
    \\  --bg-mute: #f3f3f1;
    \\  --text: #18181b;
    \\  --muted: #71717a;
    \\  --border: #e7e5e4;
    \\  --sidebar: 280px;
    \\  --toc: 220px;
    \\  --top: 64px;
    \\  --shadow: 0 1px 2px rgba(24, 24, 27, 0.04), 0 8px 24px rgba(24, 24, 27, 0.04);
    \\  --code-bg: #16181d;
    \\  --code-fg: #e7e5e4;
    \\  --font: "Inter", ui-sans-serif, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
    \\  --font-heading: var(--font);
    \\  --mono: "JetBrains Mono", ui-monospace, "SFMono-Regular", Menlo, Consolas, monospace;
    \\  color-scheme: light;
    \\}
    \\:root[data-theme="dark"] {
    \\  --accent: var(--primary-light);
    \\  --accent-ink: #052e24;
    \\  --bg: #09090b;
    \\  --bg-subtle: #111113;
    \\  --bg-mute: #18181b;
    \\  --text: #fafafa;
    \\  --muted: #a1a1aa;
    \\  --border: #27272a;
    \\  --shadow: 0 1px 2px rgba(0, 0, 0, 0.4);
    \\  --code-bg: #111113;
    \\  --code-fg: #e7e5e4;
    \\  color-scheme: dark;
    \\}
    \\* { box-sizing: border-box; }
    \\html { scroll-behavior: smooth; }
    \\body {
    \\  margin: 0;
    \\  background: var(--bg);
    \\  color: var(--text);
    \\  font-family: var(--font);
    \\  font-size: 16px;
    \\  line-height: 1.65;
    \\  text-rendering: optimizeLegibility;
    \\}
    \\a { color: inherit; text-decoration: none; }
    \\button, input, textarea, select { font: inherit; color: inherit; }
    \\::selection { background: color-mix(in srgb, var(--accent) 28%, transparent); }
    \\.skip {
    \\  position: absolute; left: -999px; top: 0;
    \\}
    \\.skip:focus { left: 12px; top: 12px; z-index: 50; background: var(--bg); padding: 8px 12px; border-radius: 8px; }
    \\.banner {
    \\  display: flex; justify-content: center; align-items: center; gap: 12px;
    \\  padding: 8px 16px; font-size: 14px; text-align: center;
    \\  background: var(--accent); color: var(--accent-ink);
    \\}
    \\.banner.warning { background: #b45309; color: white; }
    \\.banner.critical { background: #b91c1c; color: white; }
    \\.banner a { text-decoration: underline; }
    \\.banner button { background: transparent; border: 0; color: inherit; cursor: pointer; }
    \\.frame-app { display: flex; min-height: 100vh; }
    \\.sidebar {
    \\  width: var(--sidebar); flex: none; position: sticky; top: 0; height: 100vh;
    \\  display: flex; flex-direction: column; border-right: 1px solid var(--border);
    \\  background: var(--bg); z-index: 30;
    \\}
    \\.brand {
    \\  display: flex; align-items: center; gap: 10px; height: var(--top);
    \\  padding: 0 18px; font-weight: 650; letter-spacing: -0.02em; flex: none;
    \\}
    \\.brand img { height: 26px; width: auto; }
    \\.mark {
    \\  width: 28px; height: 28px; border-radius: 8px; display: grid; place-items: center;
    \\  background: var(--accent); color: var(--accent-ink); font-size: 14px; font-weight: 700;
    \\}
    \\.side-scroll { overflow: auto; padding: 8px 12px 20px; flex: 1; }
    \\.switcher, .tab-row { display: flex; flex-direction: column; gap: 4px; margin-bottom: 12px; }
    \\.switcher select, .nav-anchor, .nav-link, .group-label {
    \\  width: 100%; border-radius: 8px; border: 1px solid transparent; background: transparent;
    \\  text-align: left; padding: 7px 10px; font-size: 14px; color: var(--text); cursor: pointer;
    \\}
    \\.switcher select { border-color: var(--border); background: var(--bg-subtle); }
    \\.tab-row { flex-direction: row; flex-wrap: wrap; }
    \\.tab-row a, .division-link {
    \\  border: 1px solid var(--border); border-radius: 999px; padding: 4px 10px; font-size: 13px; color: var(--muted);
    \\}
    \\.tab-row a.is-active, .division-link.is-active { color: var(--text); border-color: var(--accent); background: color-mix(in srgb, var(--accent) 12%, transparent); }
    \\.nav-anchor { display: flex; gap: 8px; align-items: center; color: var(--muted); font-weight: 550; }
    \\.nav-group { margin-top: 4px; }
    \\.group-label {
    \\  display: flex; align-items: center; gap: 8px; color: var(--muted); font-weight: 600; font-size: 13px;
    \\}
    \\.group-label .grow { flex: 1; }
    \\.nav-tag, .badge {
    \\  font-size: 11px; font-weight: 650; letter-spacing: 0.02em; border-radius: 999px;
    \\  padding: 1px 6px; background: color-mix(in srgb, var(--accent) 14%, transparent); color: var(--accent);
    \\}
    \\.nav-children { display: grid; gap: 1px; margin: 2px 0 8px; }
    \\.nav-children .nav-children { margin-left: 10px; }
    \\.nav-link { display: flex; align-items: center; gap: 8px; color: var(--muted); }
    \\.nav-link:hover, .group-label:hover, .nav-anchor:hover { background: var(--bg-mute); color: var(--text); }
    \\.nav-link.is-active { background: color-mix(in srgb, var(--accent) 14%, transparent); color: var(--text); font-weight: 600; }
    \\.nav-link .ico, .group-label .ico, .card-icon .ico, .callout-icon .ico { display: inline-flex; }
    \\.ico svg { width: 16px; height: 16px; display: block; }
    \\.side-foot { padding: 12px 16px 16px; display: flex; gap: 10px; border-top: 1px solid var(--border); }
    \\.side-foot a { color: var(--muted); font-size: 13px; }
    \\.side-foot a:hover { color: var(--text); }
    \\.main { min-width: 0; flex: 1; display: flex; flex-direction: column; }
    \\.topbar {
    \\  position: sticky; top: 0; z-index: 20; height: var(--top);
    \\  display: flex; align-items: center; gap: 10px; padding: 0 22px;
    \\  background: color-mix(in srgb, var(--bg) 86%, transparent); backdrop-filter: blur(12px);
    \\  border-bottom: 1px solid transparent;
    \\}
    \\.topbar .spacer { flex: 1; }
    \\.icon-btn, .search-btn, .cta {
    \\  border: 1px solid var(--border); background: var(--bg); border-radius: 10px; cursor: pointer;
    \\}
    \\.icon-btn { width: 36px; height: 36px; display: grid; place-items: center; }
    \\.icon-btn svg { width: 18px; height: 18px; }
    \\.search-btn {
    \\  display: flex; align-items: center; gap: 8px; min-width: min(280px, 36vw);
    \\  padding: 7px 10px; color: var(--muted); font-size: 14px;
    \\}
    \\.search-btn kbd, kbd {
    \\  font-family: var(--mono); font-size: 11px; border: 1px solid var(--border);
    \\  border-bottom-width: 2px; border-radius: 6px; padding: 1px 5px; color: var(--muted);
    \\}
    \\.nav-links { display: flex; gap: 14px; align-items: center; font-size: 14px; color: var(--muted); }
    \\.nav-links a:hover { color: var(--text); }
    \\.cta { background: var(--accent); color: var(--accent-ink); border-color: transparent; padding: 7px 12px; font-weight: 600; font-size: 14px; }
    \\.menu-btn { display: none; }
    \\.page {
    \\  display: grid; grid-template-columns: minmax(0, 1fr) var(--toc);
    \\  gap: 32px; width: min(1180px, calc(100% - 48px)); margin: 0 auto; padding: 28px 0 80px;
    \\}
    \\.page.no-toc { grid-template-columns: minmax(0, 1fr); width: min(1100px, calc(100% - 48px)); }
    \\.prose { min-width: 0; max-width: 760px; }
    \\.page.wide .prose, .page.no-toc .prose { max-width: none; }
    \\.eyebrow { margin: 0 0 8px; color: var(--accent); font-size: 13px; font-weight: 650; }
    \\.page-head h1, .prose h1, .api h1 {
    \\  font-family: var(--font-heading); font-size: 2.15rem; line-height: 1.15;
    \\  letter-spacing: -0.035em; font-weight: 650; margin: 0 0 12px;
    \\}
    \\.lede { margin: 0 0 8px; font-size: 1.125rem; color: var(--muted); }
    \\.updated { margin: 0 0 20px; color: var(--muted); font-size: 13px; }
    \\.prose h2, .api h2 {
    \\  font-family: var(--font-heading); font-size: 1.45rem; letter-spacing: -0.03em;
    \\  margin: 2.2rem 0 0.7rem; scroll-margin-top: 80px; font-weight: 640;
    \\}
    \\.prose h3 { font-size: 1.15rem; margin: 1.6rem 0 0.4rem; scroll-margin-top: 80px; }
    \\.prose p { margin: 0.8rem 0; }
    \\.prose a, .api a { color: var(--accent); text-underline-offset: 3px; }
    \\.prose a:hover, .api a:hover { text-decoration: underline; }
    \\.anchor { margin-left: 8px; opacity: 0; color: var(--muted); font-weight: 500; text-decoration: none; }
    \\h2:hover .anchor, h3:hover .anchor, h1:hover .anchor { opacity: 1; }
    \\.prose code, .field-name, .api-path {
    \\  font-family: var(--mono); font-size: 0.86em; background: var(--bg-mute);
    \\  border-radius: 6px; padding: 0.1em 0.35em;
    \\}
    \\.prose pre code, .code-view code { background: transparent; padding: 0; font-size: 13px; }
    \\.code, .prompt {
    \\  margin: 1rem 0; border-radius: var(--radius); background: var(--code-bg); color: var(--code-fg);
    \\  overflow: hidden; border: 1px solid color-mix(in srgb, white 6%, transparent);
    \\}
    \\.code figcaption, .prompt-top {
    \\  display: flex; align-items: center; gap: 8px; padding: 8px 12px;
    \\  color: #a1a1aa; font-size: 12px; border-bottom: 1px solid rgba(255,255,255,0.06);
    \\}
    \\.code-lang { flex: 1; font-family: var(--mono); }
    \\.copy {
    \\  margin-left: auto; background: transparent; color: #d4d4d8; border: 1px solid rgba(255,255,255,0.12);
    \\  border-radius: 7px; padding: 2px 8px; cursor: pointer; font-size: 12px;
    \\}
    \\.code-view, .prompt .code-raw, .play-out {
    \\  margin: 0; padding: 14px 16px; overflow: auto; line-height: 1.55;
    \\}
    \\.code-raw[hidden] { display: none; }
    \\.kw { color: #c4b5fd; }
    \\.st { color: #86efac; }
    \\.cm { color: #a1a1aa; font-style: italic; }
    \\.nu { color: #fdba74; }
    \\.fn { color: #7dd3fc; }
    \\.table-wrap { overflow: auto; margin: 1rem 0; border: 1px solid var(--border); border-radius: var(--radius); }
    \\table { width: 100%; border-collapse: collapse; font-size: 14.5px; }
    \\th, td { padding: 10px 12px; border-bottom: 1px solid var(--border); text-align: left; vertical-align: top; }
    \\th { font-size: 13px; color: var(--muted); background: var(--bg-subtle); }
    \\tr:last-child td { border-bottom: 0; }
    \\blockquote { margin: 1rem 0; padding: 4px 0 4px 16px; border-left: 3px solid var(--border); color: var(--muted); }
    \\hr { border: 0; border-top: 1px solid var(--border); margin: 2rem 0; }
    \\ul, ol { padding-left: 1.2rem; }
    \\li { margin: 0.25rem 0; }
    \\li.task { list-style: none; margin-left: -1.2rem; }
    \\.callout {
    \\  display: flex; gap: 12px; margin: 1rem 0; padding: 12px 14px; border-radius: var(--radius);
    \\  background: var(--bg-subtle); border: 1px solid var(--border);
    \\}
    \\.callout p:first-child { margin-top: 0; }
    \\.callout p:last-child { margin-bottom: 0; }
    \\.callout-icon { color: var(--accent); margin-top: 2px; }
    \\.callout-note { background: #eff6ff; border-color: #bfdbfe; }
    \\.callout-note .callout-icon, .callout-note .callout-title { color: #1d4ed8; }
    \\.callout-info { background: var(--bg-subtle); }
    \\.callout-warning { background: #fefce8; border-color: #fde68a; }
    \\.callout-warning .callout-icon, .callout-warning .callout-title { color: #a16207; }
    \\.callout-danger { background: #fef2f2; border-color: #fecaca; }
    \\.callout-danger .callout-icon, .callout-danger .callout-title { color: #b91c1c; }
    \\.callout-check, .callout-tip { background: #f0fdf4; border-color: #bbf7d0; }
    \\.callout-check .callout-icon, .callout-tip .callout-icon, .callout-check .callout-title, .callout-tip .callout-title { color: #15803d; }
    \\:root[data-theme="dark"] .callout-note { background: rgb(37 99 235 / 18%); border-color: #1e3a8a; }
    \\:root[data-theme="dark"] .callout-warning { background: rgb(202 138 4 / 18%); border-color: #713f12; }
    \\:root[data-theme="dark"] .callout-danger { background: rgb(220 38 38 / 18%); border-color: #7f1d1d; }
    \\:root[data-theme="dark"] .callout-check, :root[data-theme="dark"] .callout-tip { background: rgb(22 163 74 / 18%); border-color: #14532d; }
    \\.callout-title { margin: 0 0 4px; font-weight: 650; }
    \\.cols { display: grid; grid-template-columns: repeat(var(--cols, 2), minmax(0, 1fr)); gap: 12px; margin: 1rem 0; }
    \\.card {
    \\  display: flex; gap: 12px; padding: 14px; border: 1px solid var(--border); border-radius: var(--radius);
    \\  background: var(--bg); min-height: 100%; transition: border-color .15s, box-shadow .15s;
    \\}
    \\a.card:hover { border-color: color-mix(in srgb, var(--accent) 55%, var(--border)); box-shadow: var(--shadow); }
    \\.card.horizontal { align-items: center; }
    \\.card-icon {
    \\  width: 34px; height: 34px; flex: none; display: grid; place-items: center; border-radius: 9px;
    \\  background: color-mix(in srgb, var(--accent) 14%, transparent); color: var(--accent);
    \\}
    \\.card-body { display: flex; flex-direction: column; gap: 4px; min-width: 0; }
    \\.card-title { font-weight: 650; letter-spacing: -0.02em; }
    \\.card-copy p { margin: 0; color: var(--muted); font-size: 14.5px; }
    \\.card-img { width: 72px; height: 52px; object-fit: cover; border-radius: 8px; }
    \\.steps { list-style: none; padding: 0; margin: 1rem 0; display: grid; gap: 0; }
    \\.step { display: grid; grid-template-columns: 32px 1fr; gap: 12px; position: relative; padding-bottom: 16px; }
    \\.step:not(:last-child)::before {
    \\  content: ""; position: absolute; left: 15px; top: 32px; bottom: 0; width: 1px; background: var(--border);
    \\}
    \\.step-index {
    \\  width: 32px; height: 32px; border-radius: 999px; display: grid; place-items: center;
    \\  background: color-mix(in srgb, var(--accent) 16%, var(--bg)); color: var(--accent); font-weight: 700; font-size: 13px;
    \\}
    \\.step h3 { margin: 4px 0; }
    \\.tabs { margin: 1rem 0; }
    \\.tab-bar { display: flex; gap: 4px; border-bottom: 1px solid var(--border); margin-bottom: 10px; }
    \\.tab-bar button {
    \\  background: transparent; border: 0; border-bottom: 2px solid transparent; padding: 8px 12px;
    \\  color: var(--muted); cursor: pointer; margin-bottom: -1px;
    \\}
    \\.tab-bar button.is-active { color: var(--text); border-bottom-color: var(--accent); }
    \\.tab-panel { display: none; }
    \\.tab-panel.is-active { display: block; }
    \\.code-group .code { margin: 0; }
    \\.accordion, .expandable {
    \\  border: 1px solid var(--border); border-radius: var(--radius); padding: 0 12px; margin: 8px 0; background: var(--bg);
    \\}
    \\.accordion summary, .expandable summary { cursor: pointer; padding: 12px 0; font-weight: 600; }
    \\.accordion > div, .expandable > div { padding-bottom: 12px; }
    \\.field { margin: 10px 0; padding: 10px 0; border-top: 1px solid var(--border); }
    \\.field-head { display: flex; flex-wrap: wrap; gap: 8px; align-items: center; }
    \\.field-type, .field-loc, .field-default { color: var(--muted); font-family: var(--mono); font-size: 12px; }
    \\.field-flag { font-size: 11px; font-weight: 700; color: #b45309; text-transform: uppercase; letter-spacing: 0.04em; }
    \\.field-flag.deprecated { color: var(--muted); text-decoration: line-through; }
    \\.field .field { margin-left: 14px; }
    \\.badge-green { background: color-mix(in srgb, #16a34a 16%, transparent); color: #15803d; }
    \\.badge-blue { background: color-mix(in srgb, #2563eb 16%, transparent); color: #1d4ed8; }
    \\.badge-red { background: color-mix(in srgb, #dc2626 16%, transparent); color: #b91c1c; }
    \\.badge-yellow, .badge-orange { background: color-mix(in srgb, #d97706 16%, transparent); color: #b45309; }
    \\.badge-purple { background: color-mix(in srgb, #7c3aed 16%, transparent); color: #6d28d9; }
    \\.frame { margin: 1rem 0; padding: 8px; border: 1px solid var(--border); border-radius: var(--radius); background: var(--bg-subtle); }
    \\.frame img { max-width: 100%; border-radius: 8px; }
    \\.frame figcaption, .update header { color: var(--muted); font-size: 13px; }
    \\.update { border-left: 2px solid var(--accent); padding-left: 14px; margin: 1.2rem 0; }
    \\.tip { position: relative; border-bottom: 1px dashed var(--muted); cursor: help; }
    \\.tip-bubble {
    \\  display: none; position: absolute; left: 0; bottom: calc(100% + 6px); width: max-content; max-width: 240px;
    \\  background: var(--text); color: var(--bg); padding: 6px 8px; border-radius: 8px; font-size: 13px; z-index: 5;
    \\}
    \\.tip:hover .tip-bubble, .tip:focus .tip-bubble { display: block; }
    \\.tree { list-style: none; padding-left: 0; font-family: var(--mono); font-size: 14px; }
    \\.tree ul { list-style: none; padding-left: 16px; }
    \\.tree summary { cursor: pointer; }
    \\.swatch { display: inline-flex; align-items: center; gap: 8px; margin: 4px 8px 4px 0; }
    \\.swatch-chip { width: 18px; height: 18px; border-radius: 5px; border: 1px solid var(--border); }
    \\.panel { border: 1px solid var(--border); border-radius: var(--radius); padding: 12px 14px; background: var(--bg-subtle); }
    \\.tile { display: flex; flex-direction: column; align-items: center; gap: 6px; text-decoration: none; color: inherit; }
    \\.tile-stage { display: grid; place-items: center; width: 100%; height: 170px; border-radius: 16px; background: var(--bg-subtle) url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='24' height='24'%3E%3Cpath d='M12 7v10M7 12h10' stroke='%23d6d3d1' stroke-width='1'/%3E%3C/svg%3E"); overflow: hidden; padding: 24px; }
    \\.tile-text { display: flex; flex-direction: column; align-items: center; max-width: 100%; }
    \\.tile-title { font-weight: 600; }
    \\.tile-desc { color: var(--muted); font-size: 14px; }
    \\.colors { display: flex; flex-wrap: wrap; gap: 12px; margin: 1rem 0; }
    \\.colors.variant-table { display: grid; grid-template-columns: repeat(auto-fill, minmax(72px, 1fr)); }
    \\.color-item { display: flex; flex-direction: column; align-items: center; gap: 4px; width: 104px; background: transparent; border: 0; cursor: copy; padding: 0; }
    \\.color-chip { width: 100%; aspect-ratio: 1; border-radius: 10px; border: 1px solid var(--border); }
    \\.color-name { font-size: 13px; font-weight: 600; }
    \\.color-item code { font-size: 12px; color: var(--muted); background: transparent; }
    \\.update { display: grid; grid-template-columns: 160px minmax(0, 1fr); gap: 18px; padding: 18px 0; border-left: 0; }
    \\.update-label { display: inline-block; background: color-mix(in srgb, var(--accent) 14%, transparent); color: var(--accent); border-radius: 8px; padding: 2px 8px; font-size: 14px; font-weight: 600; }
    \\.update-tags { display: flex; flex-wrap: wrap; gap: 6px; margin-top: 8px; color: var(--muted); font-size: 13px; }
    \\.accordion-desc { display: block; font-weight: 450; color: var(--muted); }
    \\.field-pill { font-size: 11px; border: 1px solid var(--border); border-radius: 999px; padding: 0 6px; color: var(--muted); }
    \\.code-line { display: block; }
    \\.code.has-lines .code-line, .code-view.has-lines .code-line { display: grid; grid-template-columns: 2.5rem minmax(0, 1fr); }
    \\.ln { color: #71717a; text-align: right; padding-right: 12px; user-select: none; }
    \\.code-line.is-hl { background: rgb(13 147 115 / 28%); }
    \\.code.is-wrap .code-view { white-space: pre-wrap; }
    \\.code.is-expandable .code-view { max-height: 220px; }
    \\.code.is-expandable.is-expanded .code-view { max-height: none; }
    \\.code-expand { display: block; width: 100%; background: transparent; color: #d4d4d8; border: 0; border-top: 1px solid rgba(255,255,255,.08); padding: 8px; cursor: pointer; }
    \\.expandable .when-open { display: none; }
    \\.expandable[open] .when-open { display: inline; }
    \\.expandable[open] .when-closed { display: none; }
    \\.badge.shape-pill { border-radius: 999px; }
    \\.badge.size-xs { font-size: 11px; }
    \\.badge.size-sm { font-size: 12px; }
    \\.badge.size-lg { font-size: 14px; padding: 2px 8px; }
    \\.tip-bubble strong, .tip-cta { display: block; }
    \\@media (min-width: 1280px) { .panel { display: none; } }
    \\@media (max-width: 860px) { .update { grid-template-columns: 1fr; } }
    \\.example { margin: 1rem 0; }
    \\.example-label { font-size: 12px; font-weight: 700; letter-spacing: 0.04em; text-transform: uppercase; color: var(--muted); }
    \\.pager { display: grid; grid-template-columns: 1fr 1fr; gap: 12px; margin-top: 48px; }
    \\.pager a { border: 1px solid var(--border); border-radius: var(--radius); padding: 14px; }
    \\.pager a:hover { border-color: color-mix(in srgb, var(--accent) 50%, var(--border)); }
    \\.pager small { display: block; color: var(--muted); font-size: 12px; }
    \\.pager .next { text-align: right; }
    \\.footer-cols { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 18px; margin-top: 36px; padding-top: 20px; border-top: 1px solid var(--border); }
    \\.footer-cols h4 { margin: 0 0 8px; font-size: 13px; }
    \\.footer-cols a { display: block; color: var(--muted); font-size: 14px; padding: 3px 0; }
    \\.toc { position: sticky; top: 88px; align-self: start; font-size: 13px; }
    \\.toc p { margin: 0 0 8px; color: var(--muted); font-weight: 650; font-size: 12px; letter-spacing: 0.04em; text-transform: uppercase; }
    \\.toc a { display: block; color: var(--muted); padding: 4px 0 4px 10px; border-left: 1px solid var(--border); }
    \\.toc a.h3 { padding-left: 20px; }
    \\.toc a.is-active { color: var(--accent); border-left-color: var(--accent); }
    \\.api { display: grid; grid-template-columns: minmax(0, 1fr) minmax(280px, 380px); gap: 28px; align-items: start; }
    \\.api-side { position: sticky; top: 84px; }
    \\.api-head { display: flex; gap: 10px; align-items: center; margin-bottom: 10px; }
    \\.api-path { font-size: 14px; }
    \\.method {
    \\  font-family: var(--mono); font-size: 12px; font-weight: 750; letter-spacing: 0.04em;
    \\  border-radius: 6px; padding: 3px 7px; background: var(--bg-mute);
    \\}
    \\.method-get { color: #15803d; background: color-mix(in srgb, #16a34a 16%, transparent); }
    \\.method-post { color: #1d4ed8; background: color-mix(in srgb, #2563eb 16%, transparent); }
    \\.method-put, .method-patch { color: #b45309; background: color-mix(in srgb, #d97706 16%, transparent); }
    \\.method-delete { color: #b91c1c; background: color-mix(in srgb, #dc2626 16%, transparent); }
    \\.status { font-family: var(--mono); font-weight: 700; }
    \\.play { display: grid; gap: 8px; margin-top: 12px; padding: 12px; border: 1px solid var(--border); border-radius: var(--radius); background: var(--bg-subtle); }
    \\.play-title { font-weight: 700; font-size: 13px; }
    \\.play label { display: grid; gap: 4px; font-size: 13px; color: var(--muted); }
    \\.play input, .play textarea {
    \\  width: 100%; border: 1px solid var(--border); background: var(--bg); border-radius: 8px; padding: 8px;
    \\}
    \\.play textarea { min-height: 110px; font-family: var(--mono); font-size: 12px; }
    \\.play button { background: var(--accent); color: var(--accent-ink); border: 0; border-radius: 8px; padding: 8px 10px; font-weight: 650; cursor: pointer; }
    \\.play-out { background: var(--code-bg); color: var(--code-fg); border-radius: 8px; max-height: 280px; white-space: pre-wrap; }
    \\.search-backdrop {
    \\  position: fixed; inset: 0; background: rgba(0,0,0,.45); z-index: 60;
    \\  display: none; align-items: flex-start; justify-content: center; padding-top: 12vh;
    \\}
    \\.search-backdrop.open { display: flex; }
    \\.search-modal {
    \\  width: min(640px, calc(100% - 24px)); background: var(--bg); color: var(--text);
    \\  border-radius: 16px; border: 1px solid var(--border); box-shadow: var(--shadow); overflow: hidden;
    \\}
    \\.search-modal input { width: 100%; border: 0; padding: 16px 18px; outline: none; background: transparent; font-size: 16px; }
    \\.search-results { max-height: 420px; overflow: auto; border-top: 1px solid var(--border); }
    \\.search-hit { display: block; padding: 10px 16px; }
    \\.search-hit.is-active, .search-hit:hover { background: var(--bg-subtle); }
    \\.search-hit small { display: block; color: var(--muted); }
    \\.search-empty { padding: 16px; color: var(--muted); }
    \\.not-found { max-width: 640px; margin: 12vh auto; padding: 0 20px; }
    \\.theme-serif { --font-heading: "Source Serif 4", Georgia, serif; }
    \\:root[data-theme="dark"] .only-light { display: none; }
    \\:root:not([data-theme="dark"]) .only-dark { display: none; }
    \\.nav-group > summary { list-style: none; }
    \\.nav-group > summary::-webkit-details-marker { display: none; }
    \\.brand img { max-width: 140px; object-fit: contain; }
    \\@media (max-width: 1040px) {
    \\  .toc { display: none; }
    \\  .page, .page.no-toc { grid-template-columns: 1fr; width: min(860px, calc(100% - 32px)); }
    \\  .api { grid-template-columns: 1fr; }
    \\  .api-side { position: static; }
    \\}
    \\@media (max-width: 860px) {
    \\  .menu-btn { display: grid; }
    \\  .sidebar { position: fixed; left: 0; transform: translateX(-105%); transition: transform .18s ease; }
    \\  body.nav-open .sidebar { transform: none; box-shadow: var(--shadow); }
    \\  .nav-links, .search-btn span, .search-btn kbd { display: none; }
    \\  .search-btn { min-width: 36px; }
    \\  .cols, .pager, .footer-cols { grid-template-columns: 1fr; }
    \\  .page-head h1, .prose h1 { font-size: 1.8rem; }
    \\}
;

pub const js =
    \\(function () {
    \\  var root = document.documentElement;
    \\  function theme() { return root.getAttribute("data-theme") || "light"; }
    \\  function setTheme(next) {
    \\    root.setAttribute("data-theme", next);
    \\    try { localStorage.setItem("openmint-theme", next); } catch (e) {}
    \\  }
    \\  var toggle = document.querySelector("[data-theme-toggle]");
    \\  if (toggle) toggle.addEventListener("click", function () { setTheme(theme() === "dark" ? "light" : "dark"); });
    \\  var menu = document.querySelector("[data-nav-toggle]");
    \\  if (menu) menu.addEventListener("click", function () { document.body.classList.toggle("nav-open"); });
    \\  document.addEventListener("click", function (event) {
    \\    var tab = event.target.closest("[data-tab]");
    \\    if (tab) {
    \\      var group = tab.closest("[data-tabs]");
    \\      var id = tab.getAttribute("data-tab");
    \\      group.querySelectorAll("[data-tab]").forEach(function (button) { button.classList.toggle("is-active", button === tab); });
    \\      group.querySelectorAll("[data-panel]").forEach(function (panel) { panel.classList.toggle("is-active", panel.getAttribute("data-panel") === id); });
    \\    }
    \\    var plain = event.target.closest("[data-copy-text]");
    \\    if (plain) {
    \\      navigator.clipboard.writeText(plain.getAttribute("data-copy-text") || "");
    \\    }
    \\    var grow = event.target.closest(".code-expand");
    \\    if (grow) {
    \\      var figure = grow.closest(".code");
    \\      var open = figure.classList.toggle("is-expanded");
    \\      grow.textContent = open ? "Collapse" : "Expand";
    \\    }
    \\    var copy = event.target.closest("[data-copy]");
    \\    if (copy) {
    \\      var node = document.getElementById(copy.getAttribute("data-copy"));
    \\      if (!node) return;
    \\      navigator.clipboard.writeText(node.textContent || "").then(function () {
    \\        var old = copy.textContent;
    \\        copy.textContent = "Copied";
    \\        setTimeout(function () { copy.textContent = old; }, 1200);
    \\      });
    \\    }
    \\    var dismiss = event.target.closest("[data-dismiss]");
    \\    if (dismiss) {
    \\      var banner = dismiss.closest(".banner");
    \\      if (banner) banner.remove();
    \\      try { localStorage.setItem("openmint-banner", banner ? banner.getAttribute("data-banner") : ""); } catch (e) {}
    \\    }
    \\  });
    \\  document.querySelectorAll(".banner[data-banner]").forEach(function (banner) {
    \\    try { if (localStorage.getItem("openmint-banner") === banner.getAttribute("data-banner")) banner.remove(); } catch (e) {}
    \\  });
    \\  var backdrop = document.querySelector("[data-search]");
    \\  var input = backdrop && backdrop.querySelector("input");
    \\  var results = backdrop && backdrop.querySelector(".search-results");
    \\  var index = null;
    \\  var active = 0;
    \\  function openSearch() {
    \\    if (!backdrop) return;
    \\    backdrop.classList.add("open");
    \\    input.focus();
    \\    if (!index) {
    \\      fetch("/search.json").then(function (r) { return r.json(); }).then(function (data) { index = data; renderSearch(); });
    \\    }
    \\  }
    \\  function closeSearch() { if (backdrop) backdrop.classList.remove("open"); }
    \\  function renderSearch() {
    \\    if (!index || !results) return;
    \\    var q = input.value.trim().toLowerCase();
    \\    var words = q.split(/\s+/).filter(Boolean);
    \\    var hits = index.filter(function (item) {
    \\      var hay = (item.t + " " + item.d + " " + (item.g || "")).toLowerCase();
    \\      return words.every(function (word) { return hay.indexOf(word) !== -1; });
    \\    }).slice(0, 12);
    \\    if (!q) hits = index.slice(0, 8);
    \\    active = 0;
    \\    results.innerHTML = hits.length ? "" : '<div class="search-empty">No matching pages.</div>';
    \\    hits.forEach(function (hit, i) {
    \\      var a = document.createElement("a");
    \\      a.className = "search-hit" + (i === 0 ? " is-active" : "");
    \\      a.href = hit.h;
    \\      a.innerHTML = "<strong></strong><small></small>";
    \\      a.querySelector("strong").textContent = hit.t;
    \\      a.querySelector("small").textContent = hit.g || hit.d;
    \\      results.appendChild(a);
    \\    });
    \\  }
    \\  if (input) input.addEventListener("input", renderSearch);
    \\  document.querySelectorAll("[data-search-open]").forEach(function (button) { button.addEventListener("click", openSearch); });
    \\  if (backdrop) backdrop.addEventListener("click", function (event) { if (event.target === backdrop) closeSearch(); });
    \\  document.addEventListener("keydown", function (event) {
    \\    if ((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === "k") { event.preventDefault(); openSearch(); }
    \\    if (event.key === "/" && document.activeElement && document.activeElement.tagName !== "INPUT" && document.activeElement.tagName !== "TEXTAREA") {
    \\      event.preventDefault(); openSearch();
    \\    }
    \\    if (!backdrop || !backdrop.classList.contains("open")) return;
    \\    var hits = results.querySelectorAll(".search-hit");
    \\    if (event.key === "Escape") closeSearch();
    \\    if (event.key === "ArrowDown" || event.key === "ArrowUp") {
    \\      event.preventDefault();
    \\      if (!hits.length) return;
    \\      active = (active + (event.key === "ArrowDown" ? 1 : hits.length - 1)) % hits.length;
    \\      hits.forEach(function (hit, i) { hit.classList.toggle("is-active", i === active); });
    \\    }
    \\    if (event.key === "Enter" && hits[active]) { location.href = hits[active].href; }
    \\  });
    \\  var heads = document.querySelectorAll(".prose h2, .prose h3, .api h2");
    \\  var tocLinks = document.querySelectorAll(".toc a");
    \\  if (heads.length && tocLinks.length && "IntersectionObserver" in window) {
    \\    var spy = new IntersectionObserver(function (entries) {
    \\      entries.forEach(function (entry) {
    \\        if (!entry.isIntersecting) return;
    \\        tocLinks.forEach(function (link) { link.classList.toggle("is-active", link.getAttribute("href") === "#" + entry.target.id); });
    \\      });
    \\    }, { rootMargin: "-80px 0px -70% 0px" });
    \\    heads.forEach(function (head) { if (head.id) spy.observe(head); });
    \\  }
    \\  document.querySelectorAll("[data-playground]").forEach(function (form) {
    \\    form.addEventListener("submit", function (event) {
    \\      event.preventDefault();
    \\      var data = new FormData(form);
    \\      var path = form.getAttribute("data-path") || "/";
    \\      var qs = new URLSearchParams();
    \\      var headers = { accept: "application/json" };
    \\      var body = null;
    \\      data.forEach(function (value, key) {
    \\        if (!value) return;
    \\        if (key.indexOf("path:") === 0) path = path.replace("{" + key.slice(5) + "}", encodeURIComponent(value));
    \\        else if (key.indexOf("query:") === 0) qs.set(key.slice(6), value);
    \\        else if (key === "body") body = value;
    \\        else if (key.indexOf("header:") === 0) headers[key.slice(7)] = value;
    \\      });
    \\      var server = form.getAttribute("data-server") || "";
    \\      var url = server.replace(/\/$/, "") + path + (qs.toString() ? "?" + qs.toString() : "");
    \\      var out = form.querySelector(".play-out");
    \\      out.textContent = "Sending…";
    \\      var method = form.getAttribute("data-method") || "GET";
    \\      fetch(url, { method: method, headers: headers, body: body && method !== "GET" && method !== "HEAD" ? body : undefined })
    \\        .then(function (res) { return res.text().then(function (text) { return res.status + " " + res.statusText + "\n\n" + text; }); })
    \\        .then(function (text) { out.textContent = text; })
    \\        .catch(function (err) { out.textContent = "The browser could not reach " + url + ".\n" + err; });
    \\    });
    \\  });
    \\  if (window.__OPENMINT_DEV) {
    \\    var seen = null;
    \\    setInterval(function () {
    \\      fetch("/__openmint/version", { cache: "no-store" }).then(function (r) { return r.text(); }).then(function (text) {
    \\        if (seen === null) seen = text;
    \\        else if (seen !== text) location.reload();
    \\      }).catch(function () {});
    \\    }, 800);
    \\  }
    \\})();
;
