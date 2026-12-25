<p align="center"><img src="docs/logo.svg" alt="" width="90" height="90" /></p>

<h1 align="center">OpenMint</h1>

<p align="center">
<b>An open-source, self-hosted alternative to Mintlify, written in Zig.</b>
</p>

<p align="center">
  <a href="https://github.com/dbrrt/openmint/actions/workflows/ci.yml?query=branch%3Amain"><img alt="Tests" src="https://img.shields.io/github/actions/workflow/status/dbrrt/openmint/ci.yml?branch=main&amp;label=tests" /></a>
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/License-MIT-blue.svg" /></a>
  <a href="https://ziglang.org/download/"><img alt="Zig 0.16" src="https://img.shields.io/badge/zig-0.16-f7a41d.svg" /></a>
</p>

<p align="center">
  <a href="#quick-start">Quick start</a> ·
  <a href="#features">Features</a> ·
  <a href="#coming-from-mintlify">Coming from Mintlify</a> ·
  <a href="#dashboard">Dashboard</a> ·
  <a href="#development">Development</a> ·
  <a href="#license">License</a>
</p>

OpenMint reads a `docs.json` file and a folder of MDX pages, the same format Mintlify uses, and writes a static site you can host anywhere. It is a single binary.

## Quick start

On Linux, download `omint`. It is one program with nothing else to install. For ARM, write `aarch64` in place of `x86_64`.

```bash
curl -fsSLO https://github.com/dbrrt/openmint/releases/download/v0.1.1/omint-0.1.1-x86_64-linux.tar.gz
tar -xzf omint-0.1.1-x86_64-linux.tar.gz
install -Dm755 omint-0.1.1-x86_64-linux/omint ~/.local/bin/omint
```

On other systems, [build it from source](#development).

Create a site and preview it on <http://localhost:3000>. The page reloads when you save.

```bash
omint new my-docs
omint dev my-docs
```

Write the static site to `my-docs/dist`, then copy that folder to any static host.

```bash
omint build my-docs
```

Or work from the terminal UI, which shows pages, problems and links in one place:

```bash
omint ui my-docs
```

To see a larger site, run `omint dev docs` in this repository. It serves OpenMint's own documentation.

## Commands

`omint` has the command words and flags of the `mint` CLI:

| Command | What it does |
| --- | --- |
| `omint` | Open the terminal UI |
| `omint new [dir]` | Create a site |
| `omint dev [dir]` | Preview with reload on save |
| `omint validate [dir]` | Check pages, navigation and OpenAPI files. `--fix` repairs what it can |
| `omint broken-links [dir]` | Find links that lead nowhere |
| `omint a11y [dir]` | Check colour contrast and alternative text |
| `omint build [dir]` | Write the static site |
| `omint export [dir]` | Write the static site as a zip archive |
| `omint serve` | Start the [dashboard](#dashboard) |

The checks exit with 0 when they pass, 1 when they find problems and 2 when they cannot run. `omint help <command>` lists the flags, and [the CLI page](docs/cli.mdx) has the keys of the terminal UI.

To run the checks on pull requests, add the GitHub action after `actions/checkout`. [Its page](docs/github-actions.mdx) lists the settings and has a workflow for GitHub Pages. This repository uses it to publish `docs/` at <https://dbrrt.github.io/openmint/docs/>.

```yaml
- uses: dbrrt/openmint@v0.1.1
  with:
    directory: docs
```

A build from source also makes `openmint`, with `init`, `dev`, `build`, `validate` and `serve`.

## Features

- **Components:** callouts, cards, steps, tabs, accordions, code groups, API fields, file trees and the other documented Mintlify components.
- **Themes:** `mint`, `maple`, `palm`, `willow`, `linden`, `almond`, `aspen`, `sequoia` and `luma`, in light and dark. Custom CSS can target the same `data-layout-item` and `data-component-item` attributes as on Mintlify.
- **Navigation:** groups, tabs, anchors, dropdowns, products, versions and languages, which can be nested.
- **Icons:** Font Awesome Free, Lucide and Tabler are built in.
- **Code and content:** syntax highlighting, line highlights, diffs, math and Mermaid diagrams.
- **API reference:** endpoint pages, code samples and a browser playground from an OpenAPI 3 file, in JSON or YAML.
- **Search:** a static index of titles and text, with no search service to run.
- **Changelogs:** filters by tag, version and month, and an RSS feed.
- **Output for AI tools:** `llms.txt`, `llms-full.txt` and a Markdown copy of each page.

A built site loads a few things from the network: web fonts from Google Fonts, and KaTeX and Mermaid from jsDelivr on pages that use them.

## Coming from Mintlify

Point OpenMint at the folder with your `docs.json`:

```bash
omint validate path/to/docs
omint dev path/to/docs
```

OpenMint is at version 0.1.1 and does not cover everything yet. The main gaps:

- API pages come from OpenAPI 3 and Swagger 2.0. Overlays, AsyncAPI and GraphQL are not supported.
- Custom React components are not run.
- Paid Font Awesome styles are drawn in the closest free style.
- With theme version 1, only `almond` has its own layout.

The [roadmap](.claude/skills/mintlify-parity/references/spec-roadmap.md) tracks the details.

OpenMint is an independent project. It is not affiliated with Mintlify and contains none of its code or artwork.

## Dashboard

```bash
omint serve
```

The dashboard runs on <http://127.0.0.1:4100> and keeps its data in `.openmint/data`. On the first visit you create the owner account. From there you can:

- add a project from a local folder or a Git URL
- publish it, read the build log, and see earlier publishes
- deploy on push, through a signed webhook
- open the published site at `/sites/<slug>/`

It has no team members, preview deployments, custom domains or web editor yet. You don't need the dashboard to build a site.

## Development

OpenMint needs [Zig 0.16](https://ziglang.org/download/).

```bash
zig build -Doptimize=ReleaseFast   # programs in zig-out/bin
```

While you work on it:

```bash
zig build        # debug binaries in zig-out/bin
zig build test   # unit tests
```

The repository also has [moon](https://moonrepo.dev) tasks:

| Task | What it does |
| --- | --- |
| `moon run build` | Compile a debug binary |
| `moon run release` | Compile with `ReleaseFast` |
| `moon run test` | Run the unit tests |
| `moon run format` | Check Zig formatting |
| `moon run validate` | Validate `docs/` and `examples/almond` |
| `moon run links` | Check the links of `docs/` and `examples/almond` |
| `moon run package` | Build the release archives |
| `moon run run -- <args>` | Run the CLI |
| `moon run stack` | Start the docs site on port 3100 and the dashboard on port 4100. Needs `process-compose` |
| `moon run icons` | Download the icon libraries and repack `src/icons`. Needs Python and npm |

`packaging/release.sh` writes static `omint` archives for Linux (x86_64 and aarch64) to `dist/release`. Pushing a tag such as `v0.1.1` runs the same script on GitHub and publishes a release.

| Folder | What is in it |
| --- | --- |
| `src/` | The generator, dev server, dashboard, CLI and terminal UI |
| `packaging/` | The release script |
| `docs/` | OpenMint's documentation, built with OpenMint |
| `apps/site/` | The product page, built with [Astro](apps/site/README.md) |
| `examples/` | A sample site for the `almond` theme |
| `specs/` | Feature specifications |

## License

[MIT](LICENSE). The bundled icons keep their own licenses, listed in [src/icons/LICENSES.txt](src/icons/LICENSES.txt).
