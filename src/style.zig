pub const css =
    \\:root {
    \\  --primary: #0D9373;
    \\  --primary-light: #3EE0A0;
    \\  --accent: var(--primary);
    \\  --accent-ink: #ffffff;
    \\  --radius: 6px;
    \\  --bg: #ffffff;
    \\  --bg-subtle: #f7f7f8;
    \\  --bg-mute: #f4f4f5;
    \\  --text: #09090b;
    \\  --muted: #71717a;
    \\  --border: #e4e4e7;
    \\  --sidebar-width: 18rem;
    \\  --sidebar: var(--sidebar-width);
    \\  --toc: 304px;
    \\  --navbar-height: 56px;
    \\  --tabs-height: 48px;
    \\  --header-height: 104px;
    \\  --banner-height: 40px;
    \\  --inset: 20px;
    \\  --shadow: 0 1px 2px rgba(24, 24, 27, 0.04);
    \\  --code-bg: #16181d;
    \\  --code-fg: #e7e5e4;
    \\  --font: "Inter", ui-sans-serif, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
    \\  --font-heading: var(--font);
    \\  --mono: "JetBrains Mono", ui-monospace, "SFMono-Regular", Menlo, Consolas, monospace;
    \\  color-scheme: light;
    \\}
    \\:root[data-theme="dark"], :root.dark {
    \\  --accent: var(--primary-light);
    \\  --accent-ink: #09090b;
    \\  --bg: #0e0e10;
    \\  --bg-subtle: #161618;
    \\  --bg-mute: #1c1c1f;
    \\  --text: #fafafa;
    \\  --muted: #a1a1aa;
    \\  --border: #27272a;
    \\  --shadow: 0 1px 2px rgba(0, 0, 0, 0.4);
    \\  --code-bg: #111113;
    \\  --code-fg: #e7e5e4;
    \\  color-scheme: dark;
    \\}
    \\* { box-sizing: border-box; }
    \\html { scroll-behavior: smooth; overflow-x: clip; scrollbar-gutter: stable; }
    \\body {
    \\  margin: 0; overflow-x: clip;
    \\  background: var(--bg);
    \\  color: var(--text);
    \\  font-family: var(--font);
    \\  font-size: 15px;
    \\  line-height: 24px;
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
    \\  height: var(--banner-height); padding: 0 40px; font-size: 14px; font-weight: 500; line-height: 20px; text-align: center;
    \\  background: var(--bg-subtle); color: var(--text); border-bottom: 1px solid var(--border);
    \\  position: sticky; top: 0; z-index: 40;
    \\}
    \\.banner p { margin: 0; }
    \\.banner code { font-size: 13px; line-height: 18px; }
    \\.banner.warning { background: #b45309; color: white; }
    \\.banner.critical { background: #b91c1c; color: white; }
    \\.banner a { text-decoration: underline; text-underline-offset: 3px; }
    \\.banner button { background: transparent; border: 0; color: inherit; cursor: pointer; margin-left: auto; }
    \\.topbar {
    \\  position: sticky; top: 0; z-index: 30; background: var(--bg);
    \\  border-bottom: 1px solid var(--border);
    \\}
    \\html[data-banner-state="visible"] .topbar { top: var(--banner-height); }
    \\.navbar-row {
    \\  display: grid; grid-template-columns: 1fr auto 1fr; align-items: center; gap: 12px;
    \\  height: var(--navbar-height); padding: 0 var(--inset);
    \\}
    \\.navbar-start, .navbar-end { display: flex; align-items: center; gap: 10px; }
    \\.navbar-end { justify-content: flex-end; }
    \\.brand {
    \\  display: flex; align-items: center; gap: 10px; font-weight: 600; letter-spacing: -0.02em;
    \\  line-height: 24px; flex: none;
    \\}
    \\.brand img { display: block; width: 24px; height: 24px; object-fit: contain; flex: none; }
    \\.brand span { display: block; line-height: 24px; }
    \\.mark {
    \\  width: 24px; height: 24px; border-radius: 6px; display: grid; place-items: center;
    \\  background: var(--accent); color: var(--accent-ink); font-size: 13px; font-weight: 700;
    \\}
    \\.search-btn {
    \\  display: inline-flex; align-items: center; justify-content: space-between; gap: 8px;
    \\  width: 239px; height: 32px; padding: 0 8px 0 12px; margin: 0;
    \\  border: 1px solid var(--border); background: var(--bg-subtle); border-radius: 8px;
    \\  color: var(--muted); font-size: 14px; font-weight: 500; line-height: 20px;
    \\  cursor: pointer; appearance: none; -webkit-appearance: none;
    \\}
    \\.search-btn-label { display: inline-flex; align-items: center; gap: 8px; min-width: 0; }
    \\.search-btn .ico svg { width: 14px; height: 14px; }
    \\.search-btn span { line-height: 20px; }
    \\.search-btn kbd, kbd {
    \\  display: inline-flex; align-items: center; justify-content: center;
    \\  height: 20px; font-family: var(--mono); font-size: 11px; line-height: 16px;
    \\  border: 1px solid var(--border); border-radius: 6px; padding: 0 5px;
    \\  color: var(--muted); background: var(--bg);
    \\}
    \\.nav-links { display: flex; gap: 16px; align-items: center; font-size: 14px; color: var(--muted); }
    \\.nav-links a { display: inline-flex; align-items: center; gap: 6px; }
    \\.nav-links a:hover { color: var(--text); }
    \\.icon-btn, .cta {
    \\  border: 1px solid var(--border); background: var(--bg); border-radius: 8px; cursor: pointer;
    \\}
    \\.icon-btn { width: 32px; height: 32px; display: grid; place-items: center; }
    \\.icon-btn svg { width: 16px; height: 16px; }
    \\.cta {
    \\  display: inline-flex; align-items: center; gap: 6px;
    \\  background: transparent; color: var(--text); padding: 6px 10px; font-weight: 500; font-size: 14px;
    \\}
    \\.menu-btn { display: none; }
    \\.nav-tabs {
    \\  display: flex; align-items: stretch; gap: 24px; height: var(--tabs-height);
    \\  padding: 0 var(--inset); font-size: 14px;
    \\}
    \\.nav-tabs-item {
    \\  display: inline-flex; align-items: center; gap: 8px; height: 100%;
    \\  color: var(--muted); font-weight: 500; border-bottom: 2px solid transparent;
    \\}
    \\.nav-tabs-item:hover { color: var(--text); }
    \\.nav-tabs-item.is-active { color: var(--text); border-bottom-color: var(--accent); }
    \\.frame-app { display: flex; min-height: calc(100vh - var(--navbar-height) - var(--tabs-height)); }
    \\html[data-tabs="off"] .frame-app { min-height: calc(100vh - var(--navbar-height)); }
    \\.sidebar {
    \\  width: var(--sidebar-width); flex: none; position: sticky;
    \\  top: calc(var(--navbar-height) + var(--tabs-height));
    \\  height: calc(100vh - var(--navbar-height) - var(--tabs-height));
    \\  display: flex; flex-direction: column; border-right: 1px solid var(--border);
    \\  background: var(--bg); z-index: 20; margin-left: var(--inset);
    \\}
    \\html[data-tabs="off"] .sidebar {
    \\  top: var(--navbar-height); height: calc(100vh - var(--navbar-height));
    \\}
    \\html[data-banner-state="visible"] .sidebar {
    \\  top: calc(var(--banner-height) + var(--navbar-height) + var(--tabs-height));
    \\  height: calc(100vh - var(--banner-height) - var(--navbar-height) - var(--tabs-height));
    \\}
    \\.side-scroll { overflow: auto; padding: 16px 12px 24px; flex: 1; }
    \\.global-anchors { margin-bottom: 16px; padding-bottom: 12px; border-bottom: 1px solid var(--border); }
    \\.switcher { display: flex; flex-direction: column; gap: 4px; margin-bottom: 12px; }
    \\.division-link {
    \\  display: flex; align-items: center; gap: 8px; border-radius: 8px; padding: 6px 10px;
    \\  font-size: 14px; color: var(--muted);
    \\}
    \\.division-link.is-active { color: var(--text); background: color-mix(in srgb, var(--accent) 10%, transparent); }
    \\.nav-anchor, .nav-link, .group-label {
    \\  width: 100%; border-radius: 12px; border: 0; background: transparent;
    \\  text-align: left; padding: 6px 12px; font-size: 14px; color: var(--muted); cursor: pointer;
    \\}
    \\.nav-anchor { display: flex; gap: 8px; align-items: center; font-weight: 500; }
    \\.nav-group { margin-top: 12px; }
    \\.group-label {
    \\  display: flex; align-items: center; gap: 8px; color: var(--text); font-weight: 500; font-size: 14px;
    \\}
    \\.group-label .grow { flex: 1; }
    \\.nav-tag, .badge {
    \\  font-size: 11px; font-weight: 650; letter-spacing: 0.02em; border-radius: 999px;
    \\  padding: 1px 6px; background: color-mix(in srgb, var(--accent) 14%, transparent); color: var(--accent);
    \\}
    \\.nav-children { display: grid; gap: 1px; margin: 2px 0 8px; }
    \\.nav-children .nav-children { margin-left: 12px; }
    \\.nav-link { display: flex; align-items: center; gap: 8px; min-height: 32px; color: var(--muted); }
    \\.nav-link:hover, .group-label:hover, .nav-anchor:hover { background: var(--bg-mute); color: var(--text); }
    \\.nav-link.is-active {
    \\  background: color-mix(in srgb, var(--accent) 10%, transparent); color: var(--accent); font-weight: 500;
    \\}
    \\.nav-link .ico, .group-label .ico, .nav-anchor .ico, .card-icon .ico, .callout-icon .ico, .nav-tabs-item .ico, .nav-links .ico, .cta .ico { display: inline-flex; }
    \\.ico svg { width: 16px; height: 16px; display: block; }
    \\.site-footer { margin-top: 36px; padding-top: 24px; border-top: 1px solid var(--border); }
    \\.socials { display: flex; flex-wrap: wrap; gap: 24px; }
    \\.prose .socials a { color: var(--muted); font-size: 13px; }
    \\.socials .ico svg { width: 20px; height: 20px; }
    \\.prose .socials a:hover { color: var(--text); }
    \\.main { min-width: 0; flex: 1; display: flex; flex-direction: column; padding-right: var(--inset); }
    \\.page {
    \\  display: grid; grid-template-columns: minmax(0, 1fr) var(--toc);
    \\  gap: 0; width: 100%; padding: 40px 0 80px;
    \\}
    \\.content { min-width: 0; padding: 0 32px 0 32px; }
    \\.prose { min-width: 0; max-width: 685px; width: 100%; }
    \\.page.wide .prose { max-width: none; }
    \\.page-head-row { display: flex; align-items: flex-start; justify-content: space-between; gap: 16px; }
    \\.page-actions { display: flex; flex: none; }
    \\.copy-page {
    \\  display: inline-flex; align-items: center; gap: 6px; height: 32px; padding: 0 10px;
    \\  border: 1px solid var(--border); border-radius: 8px; background: var(--bg);
    \\  color: var(--muted); font-size: 13px; font-weight: 500; cursor: pointer;
    \\}
    \\.eyebrow { margin: 0 0 8px; color: var(--accent); font-size: 13px; font-weight: 400; }
    \\.page-head h1, .prose h1, .api h1 {
    \\  font-family: var(--font-heading); font-size: 32px; line-height: 40px;
    \\  letter-spacing: -0.02em; font-weight: 600; margin: 0 0 12px;
    \\}
    \\.lede { margin: 0 0 8px; font-size: 15px; line-height: 24px; color: var(--muted); }
    \\.updated { margin: 0 0 20px; color: var(--muted); font-size: 13px; }
    \\.prose h2, .api h2 {
    \\  font-family: var(--font-heading); font-size: 24px; line-height: 32px; letter-spacing: -0.02em;
    \\  margin: 2.2rem 0 0.7rem; scroll-margin-top: 120px; font-weight: 600;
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
    \\:root[data-theme="dark"] .callout-note, :root.dark .callout-note { background: rgb(37 99 235 / 18%); border-color: #1e3a8a; }
    \\:root[data-theme="dark"] .callout-warning, :root.dark .callout-warning { background: rgb(202 138 4 / 18%); border-color: #713f12; }
    \\:root[data-theme="dark"] .callout-danger, :root.dark .callout-danger { background: rgb(220 38 38 / 18%); border-color: #7f1d1d; }
    \\:root[data-theme="dark"] .callout-check, :root[data-theme="dark"] .callout-tip, :root.dark .callout-check, :root.dark .callout-tip { background: rgb(22 163 74 / 18%); border-color: #14532d; }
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
    \\.pager { display: grid; grid-template-columns: 1fr 1fr; gap: 16px; margin-top: 48px; }
    \\.pager a { border: 1px solid var(--border); border-radius: 12px; padding: 12px 16px; }
    \\.pager a:hover { border-color: color-mix(in srgb, var(--accent) 50%, var(--border)); }
    \\.pager small { display: block; color: var(--muted); font-size: 12px; }
    \\.pager .next { text-align: right; }
    \\.footer-cols { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 18px; }
    \\.socials + .footer-cols { margin-top: 24px; }
    \\.footer-cols h4 { margin: 0 0 8px; font-size: 13px; }
    \\.footer-cols a { display: block; color: var(--muted); font-size: 14px; padding: 3px 0; }
    \\.toc {
    \\  position: sticky; top: calc(var(--navbar-height) + var(--tabs-height) + 24px);
    \\  align-self: start; font-size: 14px; padding: 40px 16px 0 24px; width: var(--toc);
    \\}
    \\html[data-tabs="off"] .toc { top: calc(var(--navbar-height) + 24px); }
    \\.toc p { margin: 0 0 12px; color: var(--text); font-weight: 600; font-size: 14px; }
    \\.toc a { display: block; color: var(--muted); padding: 4px 0 4px 12px; border-left: 1px solid var(--border); line-height: 20px; }
    \\.toc a.h3 { padding-left: 24px; }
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
    \\  position: fixed; inset: 0; background: rgba(0,0,0,.55); z-index: 60;
    \\  display: none; align-items: flex-start; justify-content: center; padding-top: 12vh;
    \\}
    \\.search-backdrop.open { display: flex; }
    \\.search-modal {
    \\  width: min(640px, calc(100% - 24px)); background: var(--bg); color: var(--text);
    \\  border-radius: 12px; border: 1px solid var(--border); box-shadow: 0 16px 48px rgba(0,0,0,.35); overflow: hidden;
    \\}
    \\.search-head {
    \\  display: flex; align-items: center; gap: 10px; padding: 0 14px; height: 52px;
    \\  border-bottom: 1px solid var(--border);
    \\}
    \\.search-ico { color: var(--muted); display: inline-flex; }
    \\.search-modal input {
    \\  flex: 1; border: 0; padding: 0; outline: none; background: transparent; font-size: 15px;
    \\}
    \\.search-modal input::-webkit-search-cancel-button { display: none; }
    \\.search-spin {
    \\  width: 16px; height: 16px; border: 2px solid var(--border); border-top-color: var(--muted);
    \\  border-radius: 50%; animation: search-spin .7s linear infinite;
    \\}
    \\@keyframes search-spin { to { transform: rotate(360deg); } }
    \\.search-results { max-height: 420px; overflow: auto; padding: 8px; }
    \\.search-hit {
    \\  display: grid; grid-template-columns: 20px minmax(0, 1fr); gap: 10px; align-items: start;
    \\  padding: 8px 10px; border-radius: 8px; color: inherit;
    \\}
    \\.search-hit.is-active, .search-hit:hover { background: var(--bg-mute); }
    \\.search-hit .ico { color: var(--muted); margin-top: 2px; }
    \\.search-hit strong { display: block; font-size: 14px; font-weight: 550; line-height: 20px; }
    \\.search-hit small { display: block; color: var(--muted); font-size: 12px; line-height: 18px; }
    \\.search-hit mark { background: transparent; color: inherit; font-weight: 700; }
    \\.search-empty { padding: 16px 10px; color: var(--muted); font-size: 14px; }
    \\.search-footer {
    \\  display: flex; align-items: center; gap: 16px; padding: 8px 14px;
    \\  border-top: 1px solid var(--border); color: var(--muted); font-size: 12px;
    \\}
    \\.search-footer span { display: inline-flex; align-items: center; gap: 6px; }
    \\.search-footer-end { margin-left: auto; }
    \\.search-footer kbd {
    \\  min-width: 18px; height: 18px; display: inline-grid; place-items: center;
    \\  border: 1px solid var(--border); border-radius: 4px; font-size: 11px; padding: 0 4px;
    \\}
    \\.not-found { max-width: 640px; margin: 12vh auto; padding: 0 20px; }
    \\.theme-serif { --font-heading: "Source Serif 4", Georgia, serif; }
    \\:root[data-theme="dark"] .only-light, :root.dark .only-light { display: none; }
    \\:root:not([data-theme="dark"]):not(.dark) .only-dark { display: none; }
    \\.nav-group > summary { list-style: none; }
    \\.nav-group > summary::-webkit-details-marker { display: none; }
    \\.brand img { max-width: 140px; }
    \\@media (max-width: 1279px) {
    \\  .toc { display: none; }
    \\  .page, .page.wide { grid-template-columns: 1fr; }
    \\  .api { grid-template-columns: 1fr; }
    \\  .api-side { position: static; }
    \\}
    \\@media (max-width: 1023px) {
    \\  .menu-btn { display: grid; }
    \\  .nav-tabs { display: none; }
    \\  .sidebar {
    \\    position: fixed; left: 0; margin-left: 0; transform: translateX(-105%);
    \\    transition: transform .18s ease; top: 0; height: 100vh; z-index: 45;
    \\  }
    \\  body.nav-open .sidebar { transform: none; box-shadow: var(--shadow); }
    \\  .nav-links, .search-btn kbd { display: none; }
    \\  .search-btn { width: 36px; padding: 0; justify-content: center; }
    \\  .search-btn-label span:last-child { display: none; }
    \\  .content { padding: 0 20px; }
    \\  .main, .page, .content, .prose { max-width: 100%; }
    \\  .prose { max-width: none; }
    \\  .main { padding-right: 0; }
    \\  .banner { padding: 8px 36px 8px 16px; }
    \\  .cols, .pager, .footer-cols { grid-template-columns: minmax(0, 1fr); }
    \\  .card, .card-body, .card-copy { min-width: 0; }
    \\  .card-copy p, .prose p, .lede { overflow-wrap: anywhere; }
    \\  .page-head h1, .prose h1 { font-size: 30px; line-height: 36px; }
    \\  :root { --inset: 16px; }
    \\}
    \\/* Almond, theme version 1: chrome surface around a floating content card.
    \\   Measured on a public v1 site at 1376px; layout switches only, shared markup.
    \\   Rules sit behind :where() so author CSS wins with ordinary selectors. */
    \\html[data-docs-theme="almond"][data-theme-version="1"] {
    \\  --chrome: #f7f7f8; --muted: #535157; --text: #1a181e; --strong: #1a181e;
    \\  --border: #e6e6e7; --bg-mute: rgb(83 81 87 / 6%); --header-row: 56px;
    \\  --sidebar-width: 272px; --top: 0px;
    \\  --chevron: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='%23000' stroke-width='2.5' stroke-linecap='round' stroke-linejoin='round'%3E%3Cpath d='m9 5 7 7-7 7'/%3E%3C/svg%3E");
    \\}
    \\html[data-docs-theme="almond"][data-theme-version="1"].dark {
    \\  --bg: #0c0c10; --chrome: #09090b; --muted: #a2a0a5; --text: #e2e0e5; --strong: #ffffff;
    \\  --border: #242428; --bg-mute: rgb(226 224 229 / 6%);
    \\}
    \\html[data-docs-theme="almond"][data-theme-version="1"][data-banner-state="visible"] { --top: var(--banner-height); }
    \\:where(html[data-docs-theme="almond"][data-theme-version="1"]) {
    \\  & body { background: var(--chrome); font-size: 16px; line-height: 28px; }
    \\  & .topbar { background: var(--chrome); border-bottom: 0; }
    \\  & .search-btn { background: var(--bg); border-radius: 12px; font-weight: 400; }
    \\  & .nav-links { gap: 8px; }
    \\  & .nav-links a {
    \\    height: 32px; padding: 0 10px; border-radius: 8px; border: 1px solid var(--border);
    \\    background: var(--bg); color: var(--text); font-weight: 500; white-space: nowrap;
    \\  }
    \\  & .cta {
    \\    height: 32px; padding: 0 10px; border: 0; background: var(--primary-dark); color: #fff; white-space: nowrap;
    \\  }
    \\  & .cta::after, & .nav-group .nav-group > summary::after, & .pager .next small::after, & .accordion summary::before {
    \\    content: ""; flex: none; width: 10px; height: 10px; background: currentColor;
    \\    -webkit-mask: var(--chevron) center / contain no-repeat; mask: var(--chevron) center / contain no-repeat;
    \\  }
    \\  & .nav-tabs { padding: 0; }
    \\  & .nav-tabs-item { border-bottom: 0; white-space: nowrap; }
    \\  & .nav-tabs-item.is-active { font-weight: 600; }
    \\  & .sidebar { background: var(--chrome); border-right: 0; margin-left: 0; }
    \\  & .side-scroll { padding: 12px 16px 24px; }
    \\  & .nav-children { margin: 0; }
    \\  & .nav-children .nav-children { margin-left: 0; }
    \\  & .nav-group { margin-top: 0; }
    \\  & .nav-group + .nav-group { margin-top: 24px; }
    \\  & .group-label { padding: 0 16px; margin-bottom: 10px; line-height: 20px; }
    \\  & .group-label:hover { background: transparent; }
    \\  & .nav-link { padding: 6px 16px; line-height: 20px; }
    \\  & .nav-link.is-active { font-weight: 600; }
    \\  & .nav-group .nav-group { margin: 0; }
    \\  & .nav-group .nav-group > summary {
    \\    min-height: 32px; margin: 0; padding: 6px 9px 6px 16px; font-weight: 400; color: var(--muted);
    \\  }
    \\  & .nav-group .nav-group > summary:hover { background: var(--bg-mute); color: var(--text); }
    \\  & .nav-group .nav-group > summary::after { opacity: .5; transition: transform .15s; }
    \\  & .nav-group .nav-group[open] > summary::after { transform: rotate(90deg); }
    \\  & .nav-group .nav-group .nav-children { padding-left: 14px; }
    \\  & .main { background: var(--bg); }
    \\  & .page-head .eyebrow { margin: 0 0 10px; font-size: 14px; line-height: 20px; font-weight: 600; }
    \\  & .page-head-row { align-items: center; gap: 8px; }
    \\  & .page-head h1 { font-size: 36px; line-height: 40px; letter-spacing: -0.025em; margin: 0; }
    \\  & .page-head .lede { margin: 8px 0 32px; font-size: 18px; line-height: 28px; }
    \\  & .copy-page { height: 34px; padding: 0 12px; gap: 8px; border-radius: 12px; color: var(--text); font-size: 14px; }
    \\  & .mdx-content { color: var(--muted); }
    \\  & .mdx-content p { margin: 20px 0; }
    \\  & .prose h2 { color: var(--strong); margin: 36px 0 18px; scroll-margin-top: 32px; }
    \\  & .prose h3 { color: var(--strong); scroll-margin-top: 32px; }
    \\  & .prose strong { color: var(--strong); font-weight: 600; }
    \\  & .prose :is(p, li) a:not(.card) {
    \\    color: var(--strong); font-weight: 600; text-decoration: none;
    \\    border-bottom: 1px solid var(--accent);
    \\  }
    \\  & .prose :is(p, li) a:not(.card):hover { border-bottom-width: 2px; }
    \\  & .prose ul, & .prose ol { margin: 20px 0; padding-left: 32px; }
    \\  & .prose li { margin: 8px 0; }
    \\  & .prose li > p { margin: 0; }
    \\  & .prose li > p + p { margin-top: 12px; }
    \\  & .prose li::marker { color: color-mix(in srgb, var(--muted) 60%, transparent); }
    \\  & .cols { gap: 16px; margin: 28px 0; }
    \\  & .card { flex-direction: column; gap: 16px; padding: 20px 24px; }
    \\  & .card.horizontal { flex-direction: row; }
    \\  & a.card:hover { border-color: var(--accent); box-shadow: none; }
    \\  & .card-icon { width: 24px; height: 24px; background: none; border-radius: 0; }
    \\  & .card-icon svg { width: 24px; height: 24px; stroke-width: 1.75; }
    \\  & .card-title { color: var(--strong); font-weight: 600; line-height: 24px; letter-spacing: 0; }
    \\  & .card-copy p { margin: 0; font-size: 16px; line-height: 24px; }
    \\  & .accordions { margin: 20px 0; border: 1px solid var(--border); border-radius: 16px; overflow: hidden; }
    \\  & .accordions .accordion { margin: 0; border: 0; border-radius: 0; }
    \\  & .accordions .accordion + .accordion { border-top: 1px solid var(--border); }
    \\  & .accordion { padding: 0; }
    \\  & .accordion summary {
    \\    display: flex; align-items: center; gap: 14px; padding: 14px 24px; list-style: none;
    \\    color: var(--text); font-weight: 500; line-height: 24px;
    \\  }
    \\  & .accordion summary::-webkit-details-marker { display: none; }
    \\  & .accordion summary:hover { background: var(--bg-mute); }
    \\  & .accordion summary:focus-visible { outline: 2px solid var(--accent); outline-offset: -2px; }
    \\  & .accordion summary::before { transition: transform .2s; }
    \\  & .accordion[open] summary::before { transform: rotate(90deg); }
    \\  & .accordion > div { padding: 0 24px 14px 48px; }
    \\  & .accordion > div > :first-child { margin-top: 0; }
    \\  & .accordion > div > :last-child { margin-bottom: 0; }
    \\  & .pager { margin-top: 68px; }
    \\  & .pager a {
    \\    display: flex; flex-direction: column-reverse; min-width: 0; font-weight: 500; font-size: 16px; line-height: 24px;
    \\  }
    \\  & .prose .pager a { color: var(--text); text-decoration: none; }
    \\  & .pager .next { align-items: flex-end; }
    \\  & .pager small { display: flex; align-items: center; gap: 6px; font-size: 14px; }
    \\  & .site-footer { margin-top: 86px; }
    \\  & .toc { font-size: 14px; }
    \\  & .toc p { display: flex; align-items: center; gap: 8px; margin: 0 0 2px; font-weight: 500; line-height: 20px; }
    \\  & .toc p::before {
    \\    content: ""; width: 12px; height: 12px; background: currentColor;
    \\    -webkit-mask: var(--lines) center / contain no-repeat; mask: var(--lines) center / contain no-repeat;
    \\    --lines: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 12 12' stroke='%23000' stroke-width='1.6' stroke-linecap='round'%3E%3Cpath d='M1 2h10M1 6h6M1 10h10'/%3E%3C/svg%3E");
    \\  }
    \\  & .toc a { padding: 6px 0 6px 16px; }
    \\  & .toc a.is-active { font-weight: 500; }
    \\}
    \\@media screen and (min-width: 1024px) {
    \\  :where(html[data-docs-theme="almond"][data-theme-version="1"]) {
    \\    & .topbar { display: flex; align-items: center; height: var(--header-row); padding: 0 28px; gap: 16px; }
    \\    & .navbar-row { display: contents; }
    \\    & .navbar-start { order: 0; flex: 0 0 256px; }
    \\    & .nav-tabs { order: 1; margin-left: auto; height: 100%; }
    \\    & .navbar-end { order: 2; flex: none; gap: 8px; }
    \\    & .search-btn {
    \\      position: absolute; top: calc(var(--header-row) + 7px); left: 24px; width: 224px; height: 38px;
    \\    }
    \\    & .icon-btn[data-theme-toggle] {
    \\      position: fixed; left: 24px; bottom: 12px; width: 28px; height: 28px; border-radius: 999px; color: var(--muted);
    \\    }
    \\    & .icon-btn[data-theme-toggle] svg { width: 14px; height: 14px; }
    \\    & .sidebar { position: relative; padding: 56px 0 52px; }
    \\    & .sidebar::after {
    \\      content: ""; position: absolute; left: 24px; right: 24px; bottom: 52px; border-top: 1px solid var(--border);
    \\    }
    \\    & .main {
    \\      overflow-y: auto; margin: 0 8px 8px 0; padding: 0; border: 1px solid var(--border); border-radius: 16px;
    \\    }
    \\    & .page { padding: 50px 0 80px 112px; grid-template-columns: minmax(0, 1fr) 416px; }
    \\    & .page.wide { padding-right: 112px; grid-template-columns: minmax(0, 1fr); }
    \\    & .content { padding: 0; }
    \\    & .prose { max-width: 50rem; margin: 0 auto; }
    \\    & .toc { width: auto; padding: 0 40px 0 87px; }
    \\    & .api-side { top: 24px; }
    \\  }
    \\  /* These answer base rules keyed on root state attributes, so they need real specificity. */
    \\  html[data-docs-theme="almond"][data-theme-version="1"] { scrollbar-gutter: auto; }
    \\  html[data-docs-theme="almond"][data-theme-version="1"] .frame-app { min-height: 0; height: calc(100vh - var(--top) - var(--header-row)); }
    \\  html[data-docs-theme="almond"][data-theme-version="1"] .sidebar { top: 0; height: 100%; }
    \\  html[data-docs-theme="almond"][data-theme-version="1"] .toc { top: 50px; }
    \\  html[data-docs-theme="almond"][data-theme-version="1"][data-has-toc="false"] .page { padding-right: 112px; grid-template-columns: minmax(0, 1fr); }
    \\}
    \\@media screen and (min-width: 1024px) and (max-width: 1279px) {
    \\  :where(html[data-docs-theme="almond"][data-theme-version="1"]) .page { padding: 50px 64px 80px; grid-template-columns: minmax(0, 1fr); }
    \\  :where(html[data-docs-theme="almond"][data-theme-version="1"]) .nav-tabs { gap: 14px; }
    \\  :where(html[data-docs-theme="almond"][data-theme-version="1"]) .nav-tabs .ico { display: none; }
    \\  :where(html[data-docs-theme="almond"][data-theme-version="1"]) .navbar-start { flex-basis: 160px; }
    \\}
    \\@media screen and (max-width: 1023px) {
    \\  :where(html[data-docs-theme="almond"][data-theme-version="1"]) .page { padding-top: 32px; }
    \\  :where(html[data-docs-theme="almond"][data-theme-version="1"]) .page-head h1 { font-size: 30px; line-height: 36px; }
    \\}
    \\@media screen and (max-width: 639px) {
    \\  :where(html[data-docs-theme="almond"][data-theme-version="1"]) .page-head-row { flex-direction: column; align-items: flex-start; }
    \\}
;

pub const js =
    \\(function () {
    \\  var root = document.documentElement;
    \\  function theme() { return root.getAttribute("data-theme") || "light"; }
    \\  function setTheme(next) {
    \\    root.setAttribute("data-theme", next);
    \\    root.classList.toggle("dark", next === "dark");
    \\    root.classList.toggle("light", next !== "dark");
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
    \\    var copyPage = event.target.closest("[data-copy-page]");
    \\    if (copyPage) {
    \\      var article = document.querySelector("[data-layout-item='article']");
    \\      navigator.clipboard.writeText(article ? article.innerText : "").then(function () {
    \\        var label = copyPage.querySelector("[data-copy-label]") || copyPage;
    \\        label.textContent = "Copied";
    \\        setTimeout(function () { label.textContent = "Copy page"; }, 1200);
    \\      });
    \\    }
    \\    var dismiss = event.target.closest("[data-dismiss]");
    \\    if (dismiss) {
    \\      var banner = dismiss.closest(".banner");
    \\      if (banner) banner.remove();
    \\      root.setAttribute("data-banner-state", "hidden");
    \\      try { localStorage.setItem("openmint-banner", banner ? banner.getAttribute("data-banner") : ""); } catch (e) {}
    \\    }
    \\  });
    \\  document.querySelectorAll(".banner[data-banner]").forEach(function (banner) {
    \\    try {
    \\      if (localStorage.getItem("openmint-banner") === banner.getAttribute("data-banner")) {
    \\        banner.remove();
    \\        root.setAttribute("data-banner-state", "hidden");
    \\      }
    \\    } catch (e) {}
    \\  });
    \\  var backdrop = document.querySelector("[data-search]");
    \\  var input = backdrop && backdrop.querySelector("input");
    \\  var results = backdrop && backdrop.querySelector(".search-results");
    \\  var index = null;
    \\  var active = 0;
    \\  var spin = backdrop && backdrop.querySelector(".search-spin");
    \\  var fileIcon = '<span class="ico"><svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M14.5 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V7.5L14.5 2z"/><polyline points="14 2 14 8 20 8"/></svg></span>';
    \\  var hashIcon = '<span class="ico"><svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><line x1="4" x2="20" y1="9" y2="9"/><line x1="4" x2="20" y1="15" y2="15"/><line x1="10" x2="8" y1="3" y2="21"/><line x1="16" x2="14" y1="3" y2="21"/></svg></span>';
    \\  function escapeHtml(text) {
    \\    return String(text || "").replace(/[&<>"']/g, function (ch) {
    \\      return ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[ch];
    \\    });
    \\  }
    \\  function highlight(text, words) {
    \\    var safe = escapeHtml(text);
    \\    words.forEach(function (word) {
    \\      if (!word) return;
    \\      var re = new RegExp("(" + word.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + ")", "ig");
    \\      safe = safe.replace(re, "<mark>$1</mark>");
    \\    });
    \\    return safe;
    \\  }
    \\  function openSearch() {
    \\    if (!backdrop) return;
    \\    backdrop.classList.add("open");
    \\    input.focus();
    \\    if (!index) {
    \\      if (spin) spin.hidden = false;
    \\      fetch("/search.json").then(function (r) { return r.json(); }).then(function (data) {
    \\        index = data;
    \\        if (spin) spin.hidden = true;
    \\        renderSearch();
    \\      });
    \\    } else renderSearch();
    \\  }
    \\  function closeSearch() { if (backdrop) backdrop.classList.remove("open"); }
    \\  function renderSearch() {
    \\    if (!index || !results) return;
    \\    var q = input.value.trim().toLowerCase();
    \\    var words = q.split(/\s+/).filter(Boolean);
    \\    var hits = index.filter(function (item) {
    \\      var hay = (item.t + " " + item.d + " " + (item.g || "")).toLowerCase();
    \\      return words.every(function (word) { return hay.indexOf(word) !== -1; });
    \\    });
    \\    hits.sort(function (a, b) {
    \\      var at = a.t.toLowerCase().indexOf(q) !== -1 ? 0 : 1;
    \\      var bt = b.t.toLowerCase().indexOf(q) !== -1 ? 0 : 1;
    \\      return at - bt;
    \\    });
    \\    hits = hits.slice(0, 6);
    \\    if (!q) hits = index.filter(function (item) { return item.k !== "heading"; }).slice(0, 6);
    \\    active = 0;
    \\    results.innerHTML = hits.length ? "" : '<div class="search-empty">No matching pages.</div>';
    \\    hits.forEach(function (hit, i) {
    \\      var a = document.createElement("a");
    \\      a.className = "search-hit" + (i === 0 ? " is-active" : "");
    \\      a.href = hit.h;
    \\      a.setAttribute("data-layout-item", "search-result");
    \\      a.setAttribute("data-component-item", "command-item");
    \\      a.setAttribute("role", "option");
    \\      a.innerHTML = (hit.k === "heading" ? hashIcon : fileIcon) +
    \\        '<span><strong data-component-item="command-item-text"></strong><small data-component-item="command-item-path"></small></span>';
    \\      a.querySelector("strong").innerHTML = highlight(hit.t, words);
    \\      a.querySelector("small").textContent = hit.g || hit.d;
    \\      results.appendChild(a);
    \\    });
    \\  }
    \\  if (input) input.addEventListener("input", renderSearch);
    \\  if (results) results.addEventListener("mousemove", function (event) {
    \\    var hit = event.target.closest(".search-hit");
    \\    if (!hit) return;
    \\    var hits = results.querySelectorAll(".search-hit");
    \\    hits.forEach(function (node, i) {
    \\      var on = node === hit;
    \\      node.classList.toggle("is-active", on);
    \\      if (on) active = i;
    \\    });
    \\  });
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
    \\      if (hits[active]) hits[active].scrollIntoView({ block: "nearest" });
    \\    }
    \\    if (event.key === "Enter" && hits[active]) { location.href = hits[active].href; }
    \\  });
    \\  var heads = document.querySelectorAll(".prose h2, .prose h3, .api h2");
    \\  var tocLinks = document.querySelectorAll(".toc a");
    \\  if (tocLinks.length) tocLinks[0].classList.add("is-active");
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
