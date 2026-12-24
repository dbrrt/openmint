<h1 align="center">OpenMint</h1>

<p align="center">
<b>A Zig documentation generator in the Mintlify style.</b>
</p>

<p align="center">
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/License-MIT-blue.svg" /></a>
  <a href="https://ziglang.org/download/"><img alt="Zig 0.16" src="https://img.shields.io/badge/zig-0.16-f7a41d.svg" /></a>
</p>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="#features">Features</a> ·
  <a href="#quick-start">Quick start</a> ·
  <a href="#build-from-source">Build from source</a> ·
  <a href="#license">License</a>
</p>

```bash
openmint init my-docs
cd my-docs
openmint dev
```

## Install

OpenMint requires Zig 0.16.

```bash
zig build -Doptimize=ReleaseFast
```

The binary is `zig-out/bin/openmint`.

## Features

- Reads `docs.json` and `.mdx` pages and writes a static site.
- Renders Mintlify components: callouts, cards, columns, steps, tabs, accordions, code groups, and API fields.
- Builds a sidebar from groups, tabs, anchors, dropdowns, versions, languages, and products.
- Generates endpoint pages, code samples, and a browser playground from OpenAPI 3 JSON.
- Ships search, light and dark themes, and `openmint dev` with reload on save.
- Runs a self-hosted dashboard with `openmint serve`.

## Quick start

Preview the docs in this repository.

```bash
openmint dev docs
```

Start the dashboard on port 4100.

```bash
openmint serve
```

Write the site to a folder.

```bash
openmint build docs --out dist
```

| Command | What it does |
| --- | --- |
| `init` | Write a starter site |
| `dev` | Preview on port 3000 |
| `build` | Write HTML into `--out` |
| `validate` | Print errors and warnings |
| `serve` | Start the dashboard on port 4100 |

## Build from source

```bash
zig build
zig build test
zig build -Doptimize=ReleaseFast
```

The repository also has [moon](https://moonrepo.dev) tasks. They run the same Zig commands.

| Task | What it does |
| --- | --- |
| `moon run build` | Compile `zig-out/bin/openmint` |
| `moon run release` | Compile with `ReleaseFast` |
| `moon run test` | Run the unit tests |
| `moon run format` | Check Zig formatting |
| `moon run validate` | Validate `docs/` and `examples/almond` |
| `moon run run -- <args>` | Run the CLI |
| `moon run stack` | Start the sample site and dashboard. Needs `process-compose` |

| Task | Description |
| --- | --- |
| `zig build` | Build a debug `openmint` |
| `zig build test` | Run the parser and site tests |
| `zig build -Doptimize=ReleaseFast` | Build the release binary |

## License

[MIT](LICENSE)
