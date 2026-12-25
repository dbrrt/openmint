// Retakes the screenshots in src/assets from this repository's docs, with the
// real programs. Needs `zig build` first, and Google Chrome.
//
//   src/assets/themes/   one page in every theme, light and dark
//   src/assets/product/  a docs page, an API page and the dashboard
import { execFile, spawn } from 'node:child_process';
import { cp, mkdir, mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { extname, join, normalize } from 'node:path';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';
import { chromium } from 'playwright-core';
import sharp from 'sharp';
import { themes } from '../src/themes.mjs';

const run = promisify(execFile);
const repo = fileURLToPath(new URL('../../../', import.meta.url));
const assets = fileURLToPath(new URL('../src/assets/', import.meta.url));
const openmint = join(repo, 'zig-out/bin/openmint');
const types = {
  '.html': 'text/html', '.css': 'text/css', '.js': 'text/javascript',
  '.json': 'application/json', '.svg': 'image/svg+xml',
};
const view = { viewport: { width: 1360, height: 800 }, deviceScaleFactor: 1.5 };

const work = await mkdtemp(join(tmpdir(), 'openmint-shots-'));
const browser = await chromium.launch({ channel: 'chrome' });
const servers = [];

/** Serves a built site at the root of its own port: OpenMint writes absolute links. */
async function serve(root) {
  const server = createServer(async (req, res) => {
    let path = normalize(decodeURIComponent(new URL(req.url, 'http://x').pathname));
    if (path.endsWith('/')) path += 'index.html';
    try {
      const body = await readFile(join(root, path));
      res.writeHead(200, { 'content-type': types[extname(path)] ?? 'application/octet-stream' }).end(body);
    } catch {
      res.writeHead(404).end();
    }
  });
  await new Promise((ready) => server.listen(0, '127.0.0.1', ready));
  servers.push(server);
  return `http://127.0.0.1:${server.address().port}`;
}

async function save(tab, file) {
  await tab.evaluate(() => document.fonts.ready);
  await sharp(await tab.screenshot()).webp({ quality: 86 }).toFile(join(assets, file));
  console.log(file);
}

async function shoot(url, file, colorScheme = 'light') {
  const tab = await browser.newPage({ ...view, colorScheme });
  await tab.goto(url, { waitUntil: 'networkidle' });
  await save(tab, file);
  await tab.close();
}

/** Copies docs/ with another theme and builds it. Returns the source folder and its address. */
async function build(theme) {
  const docs = join(work, theme, 'docs');
  await cp(join(repo, 'docs'), docs, { recursive: true });
  const config = JSON.parse(await readFile(join(docs, 'docs.json'), 'utf8'));
  delete config.banner;
  await writeFile(join(docs, 'docs.json'), JSON.stringify({ ...config, theme }));
  const out = join(work, theme, 'dist');
  await run(openmint, ['build', docs, '--out', out]);
  return { docs, origin: await serve(out) };
}

async function dashboard(docs) {
  const probe = createServer();
  await new Promise((ready) => probe.listen(0, '127.0.0.1', ready));
  const { port } = probe.address();
  await new Promise((closed) => probe.close(closed));
  const url = `http://127.0.0.1:${port}`;
  const child = spawn(openmint, ['serve', '--data', join(work, 'data'), '--port', String(port)], { stdio: 'ignore' });
  try {
    for (let i = 0; ; i++) {
      if (child.exitCode !== null) throw new Error('the dashboard did not start');
      if (await fetch(`${url}/setup`).then((r) => r.ok, () => false)) break;
      if (i === 50) throw new Error('the dashboard did not answer');
      await new Promise((r) => setTimeout(r, 100));
    }
    const tab = await browser.newPage({ ...view, colorScheme: 'light' });
    await tab.goto(`${url}/setup`);
    await tab.fill('#name', 'Demo owner');
    await tab.fill('#email', 'owner@example.com');
    await tab.fill('#password', 'throwaway-password');
    await tab.fill('#organization', 'Example');
    await tab.click('form[action="/setup"] button');
    await tab.waitForURL('**/publishes');
    await tab.goto(`${url}/projects/new`);
    await tab.fill('[name=name]', 'OpenMint docs');
    await tab.fill('[name=slug]', 'openmint');
    await tab.fill('[name=local_path]', docs);
    await tab.click('form[action="/projects/new"] button[type=submit]');
    await tab.waitForLoadState('networkidle');
    await tab.goto(`${url}/publishes`, { waitUntil: 'networkidle' });
    await save(tab, 'product/dashboard.webp');
    await tab.close();
  } finally {
    child.kill();
  }
}

try {
  await mkdir(join(assets, 'themes'), { recursive: true });
  await mkdir(join(assets, 'product'), { recursive: true });
  const built = Object.fromEntries(await Promise.all(themes.map(async (t) => [t, await build(t)])));
  for (const theme of themes) {
    const url = `${built[theme].origin}/quickstart/`;
    await Promise.all(['light', 'dark'].map((mode) => shoot(url, `themes/${theme}-${mode}.webp`, mode)));
  }
  const { docs, origin } = built.aspen;
  await Promise.all([
    shoot(`${origin}/`, 'product/docs.webp'),
    shoot(`${origin}/api-reference/widgets/create-a-widget/`, 'product/api.webp'),
    dashboard(docs),
  ]);
} finally {
  await browser.close();
  for (const server of servers) server.close();
  await rm(work, { recursive: true, force: true });
}
