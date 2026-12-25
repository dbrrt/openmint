# OpenMint site

The product page, a static [Astro](https://astro.build) site. OpenMint's documentation is not here: it is in `docs/`, built with OpenMint and published beside this page, at `/docs/`.

```bash
npm ci
npm run dev      # http://localhost:4321
npm run build    # writes dist/
npm run check    # types
```

Or use moon from the repository root: `moon run site:dev`, `site:build`, `site:check`.

| Variable | What it sets |
| --- | --- |
| `SITE_URL` | The public address, for the canonical link |
| `BASE_PATH` | The folder the site is served from, such as `/openmint`. Without it, the root |
| `PUBLIC_DOCS_URL` | Where `docs/` is published. Without it, docs links go to the files on GitHub |

## Deployment

`.github/workflows/site.yml` builds this page and `docs/`, and publishes both to GitHub Pages when a push to `main` changes them. The docs are built with the latest release of `omint`, so start the workflow by hand after a release to use a new one. You can also start it by hand from the Actions tab. In the settings of the repository, **Pages** must have **GitHub Actions** as its source.

The workflow takes `SITE_URL` and `BASE_PATH` from the Pages settings. `PUBLIC_DOCS_URL` is the `docs/` folder of the same address. If the address changes, also change `seo.metatags.canonical` in `docs/docs.json`.

## Screenshots

The page shows real output. After a change to a theme, the docs or the dashboard, run `moon run site:screenshots`. It builds `docs/` in all nine themes and photographs them with Google Chrome.

The terminal UI is text, in `src/data/tui.ansi`. Record it from the repository root:

```bash
tmux new-session -d -s omint -x 104 -y 26 './zig-out/bin/omint ui docs'
sleep 3
tmux capture-pane -t omint -p -e > apps/site/src/data/tui.ansi
tmux kill-session -t omint
```
