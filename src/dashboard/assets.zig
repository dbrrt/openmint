const std = @import("std");

pub const css_hash = "d01a";
pub const js_hash = "d01a";

pub const css =
    \\:root {
    \\  --rail-width: 56px;
    \\  --sidebar-width: 280px;
    \\  --content-width: 1024px;
    \\  --radius: 8px;
    \\  --accent: #e07a2f;
    \\  --rail: #eceef1;
    \\  --sidebar: #f4f5f7;
    \\  --main: #ffffff;
    \\  --text: #1a1d21;
    \\  --muted: #5c6570;
    \\  --border: #d5d9de;
    \\  --fill: #e6e9ed;
    \\  --focus: #1a1d21;
    \\  --danger: #b42318;
    \\  --button: #1a1d21;
    \\  --button-text: #ffffff;
    \\  color-scheme: light dark;
    \\}
    \\@media (prefers-color-scheme: dark) {
    \\  :root {
    \\    --rail: #0b0c0e;
    \\    --sidebar: #121417;
    \\    --main: #181b1f;
    \\    --text: #f2f3f5;
    \\    --muted: #9aa3ad;
    \\    --border: #2a2f36;
    \\    --fill: #22262c;
    \\    --focus: #f2f3f5;
    \\    --danger: #f97066;
    \\    --button: #f2f3f5;
    \\    --button-text: #181b1f;
    \\  }
    \\}
    \\* { box-sizing: border-box; }
    \\html, body { margin: 0; min-height: 100%; }
    \\body {
    \\  font: 14px/1.45 ui-sans-serif, system-ui, sans-serif;
    \\  background: var(--main);
    \\  color: var(--text);
    \\}
    \\a { color: inherit; }
    \\:focus-visible { outline: 2px solid var(--focus); outline-offset: 2px; }
    \\.auth {
    \\  min-height: 100vh;
    \\  display: grid;
    \\  place-items: center;
    \\  padding: 24px;
    \\}
    \\.auth main {
    \\  width: min(420px, 100%);
    \\  border: 1px solid var(--border);
    \\  border-radius: var(--radius);
    \\  padding: 24px;
    \\  background: var(--sidebar);
    \\}
    \\.auth h1 { margin: 0 0 8px; font-size: 22px; }
    \\.auth p { color: var(--muted); }
    \\label { display: block; margin: 12px 0 4px; }
    \\input[type="text"], input[type="email"], input[type="password"] {
    \\  width: 100%;
    \\  padding: 8px 10px;
    \\  border: 1px solid var(--border);
    \\  border-radius: var(--radius);
    \\  background: var(--main);
    \\  color: var(--text);
    \\}
    \\button, .button {
    \\  border: 0;
    \\  border-radius: var(--radius);
    \\  background: var(--button);
    \\  color: var(--button-text);
    \\  padding: 8px 12px;
    \\  cursor: pointer;
    \\  font: inherit;
    \\}
    \\.error { color: var(--danger); }
    \\.app {
    \\  display: grid;
    \\  grid-template-columns: var(--rail-width) var(--sidebar-width) 1fr;
    \\  min-height: 100vh;
    \\}
    \\body.sidebar-collapsed .app { grid-template-columns: var(--rail-width) 0 1fr; }
    \\body.sidebar-collapsed .sidebar { display: none; }
    \\.rail {
    \\  background: var(--rail);
    \\  border-right: 1px solid var(--border);
    \\  display: flex;
    \\  flex-direction: column;
    \\  align-items: center;
    \\  padding: 10px 0;
    \\  gap: 6px;
    \\}
    \\.rail a, .rail button, .rail summary {
    \\  width: 32px;
    \\  height: 32px;
    \\  display: grid;
    \\  place-items: center;
    \\  border-radius: var(--radius);
    \\  text-decoration: none;
    \\  background: transparent;
    \\  color: var(--text);
    \\  border: 0;
    \\  padding: 0;
    \\}
    \\.rail [aria-current="page"], .rail .current { background: var(--fill); }
    \\.rail .spacer { flex: 1; }
    \\.rail .divider { width: 24px; height: 1px; background: var(--border); margin: 6px 0; }
    \\.switcher {
    \\  width: 32px;
    \\  height: 32px;
    \\  border-radius: var(--radius);
    \\  background: var(--fill);
    \\  display: grid;
    \\  place-items: center;
    \\  font-weight: 600;
    \\}
    \\.sidebar {
    \\  background: var(--sidebar);
    \\  border-right: 1px solid var(--border);
    \\  padding: 16px 12px;
    \\  overflow: auto;
    \\}
    \\.sidebar h2 { margin: 0 0 12px; font-size: 14px; }
    \\.sidebar a {
    \\  display: block;
    \\  padding: 8px 10px;
    \\  border-radius: var(--radius);
    \\  text-decoration: none;
    \\}
    \\.sidebar a[aria-current="page"] { background: var(--fill); }
    \\.sidebar .group { margin: 16px 0 6px; color: var(--muted); font-size: 12px; }
    \\.main { min-width: 0; }
    \\.header {
    \\  display: flex;
    \\  align-items: center;
    \\  gap: 12px;
    \\  padding: 12px 20px;
    \\  border-bottom: 1px solid var(--border);
    \\}
    \\.header form { margin: 0; }
    \\.header button { background: var(--fill); color: var(--text); }
    \\.crumb { color: var(--muted); }
    \\.content {
    \\  width: min(var(--content-width), calc(100% - 40px));
    \\  margin: 24px auto;
    \\}
    \\.card {
    \\  border: 1px solid var(--border);
    \\  border-radius: var(--radius);
    \\  padding: 20px;
    \\  background: var(--sidebar);
    \\}
    \\.panel {
    \\  position: absolute;
    \\  left: 64px;
    \\  top: 12px;
    \\  width: 260px;
    \\  background: var(--sidebar);
    \\  border: 1px solid var(--border);
    \\  border-radius: var(--radius);
    \\  padding: 12px;
    \\  z-index: 2;
    \\}
    \\details.menu { position: relative; }
    \\details.menu .panel { left: 40px; top: 0; }
    \\.muted { color: var(--muted); }
    \\.stack { display: grid; gap: 16px; }
    \\.project-card { display: grid; grid-template-columns: 1fr 1fr; min-height: 255px; gap: 16px; margin-bottom: 16px; }
    \\.preview { position: relative; border: 1px solid var(--border); border-radius: var(--radius); background: var(--main); min-height: 180px; }
    \\.wire { padding: 16px; display: grid; gap: 8px; }
    \\.wire span { display: block; height: 10px; border-radius: 4px; background: var(--fill); }
    \\.wire span:nth-child(2) { width: 70%; }
    \\.wire span:nth-child(3) { width: 46%; }
    \\.pill { position: absolute; inset: 0; margin: auto; width: max-content; height: max-content; padding: 6px 10px; border-radius: 999px; background: var(--fill); }
    \\.project-title { display: flex; align-items: center; gap: 8px; }
    \\.badge { border-radius: 999px; padding: 2px 8px; background: var(--fill); }
    \\.badge.updating { color: var(--accent); }
    \\.table-head, .table-foot { display: flex; justify-content: space-between; align-items: center; gap: 12px; }
    \\table { width: 100%; border-collapse: collapse; margin-top: 12px; }
    \\th, td { text-align: left; padding: 8px 6px; border-bottom: 1px solid var(--border); }
    \\pre { white-space: pre-wrap; background: var(--main); border: 1px solid var(--border); border-radius: var(--radius); padding: 12px; }
    \\@media (max-width: 900px) {
    \\  .app { grid-template-columns: var(--rail-width) 1fr; }
    \\  .sidebar {
    \\    position: fixed;
    \\    left: var(--rail-width);
    \\    top: 0;
    \\    bottom: 0;
    \\    width: min(var(--sidebar-width), calc(100vw - var(--rail-width)));
    \\    z-index: 3;
    \\  }
    \\  body.sidebar-collapsed .sidebar { display: none; }
    \\}
    \\.project-nav { display: flex; flex-wrap: wrap; gap: 8px 16px; margin-bottom: 16px; }
    \\.project-nav a[aria-current] { font-weight: 600; text-decoration: underline; text-underline-offset: 4px; }
    \\@media (prefers-reduced-motion: reduce) {
    \\  * { transition: none !important; animation: none !important; }
    \\}
;

pub const js =
    \\document.addEventListener("click", function (event) {
    \\  var open = document.querySelector("details.menu[open]");
    \\  if (open && !open.contains(event.target)) open.removeAttribute("open");
    \\});
;

fn channel(c: u8) f64 {
    const x = @as(f64, @floatFromInt(c)) / 255.0;
    return if (x <= 0.04045) x / 12.92 else std.math.pow(f64, (x + 0.055) / 1.055, 2.4);
}

fn luminance(r: u8, g: u8, b: u8) f64 {
    return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b);
}

fn contrast(a: [3]u8, b: [3]u8) f64 {
    const l1 = luminance(a[0], a[1], a[2]);
    const l2 = luminance(b[0], b[1], b[2]);
    const lighter = @max(l1, l2);
    const darker = @min(l1, l2);
    return (lighter + 0.05) / (darker + 0.05);
}

test "layout measurements are declared" {
    try std.testing.expect(std.mem.find(u8, css, "--rail-width: 56px") != null);
    try std.testing.expect(std.mem.find(u8, css, "--sidebar-width: 280px") != null);
    try std.testing.expect(std.mem.find(u8, css, "--content-width: 1024px") != null);
}

test "text contrast meets WCAG AA on both appearances" {
    const light_text = [_]u8{ 0x1a, 0x1d, 0x21 };
    const light_main = [_]u8{ 0xff, 0xff, 0xff };
    const light_muted = [_]u8{ 0x5c, 0x65, 0x70 };
    const dark_text = [_]u8{ 0xf2, 0xf3, 0xf5 };
    const dark_main = [_]u8{ 0x18, 0x1b, 0x1f };
    const dark_muted = [_]u8{ 0x9a, 0xa3, 0xad };
    try std.testing.expect(contrast(light_text, light_main) >= 4.5);
    try std.testing.expect(contrast(light_muted, light_main) >= 4.5);
    try std.testing.expect(contrast(dark_text, dark_main) >= 4.5);
    try std.testing.expect(contrast(dark_muted, dark_main) >= 4.5);
}
