# Quickstart: validate the dashboard server (D01)

Prerequisites: Zig 0.16, `curl`; optionally `process-compose`.

## 1. Automated checks

```bash
zig build test
python3 .claude/skills/mintlify-parity/scripts/parity_check.py   # required coverage must not drop below the figure noted at start of work (32% on 2026-12-19)
```

Baseline recorded 2026-12-20 before implementation: `zig build test` passed with Zig 0.16.0; `parity_check.py` reported required identifiers mentioned: 159/495 (32%).

## 2. First run

```bash
zig build
./zig-out/bin/openmint serve --data /tmp/om-d01 --port 4100
```

Expect: a line naming `http://127.0.0.1:4100`. Then:

```bash
curl -si http://127.0.0.1:4100/publishes | head -3     # 303, Location: /setup
curl -si http://127.0.0.1:4100/setup | head -1         # 200
```

Open the address in a browser: complete setup (name, email, password of 8+ characters, organization name). Expect the Publishes page with the rail, sidebar (Overview current) and breadcrumb `Publishes > Overview`.

## 3. Behaviour checks (map to spec)

| Check | Expected | Spec |
|-------|----------|------|
| Reload `/setup` after setup | redirects to sign-in | FR-005, US1.3 |
| Sign out, request `/settings/account` | sign-in, then returns to Account after sign-in | FR-007, US2.1 |
| Wrong password 6 times for one email | sixth gets 429 | FR-009, US2.3 |
| Stop and restart the server, reload | still signed in | FR-003, SC-005 |
| Start a second server on the same `--data` | exits 1, one-line message | FR-020 |
| Start on a port already in use | exits 1, names the port | FR-020 |
| Disable JavaScript, sign out and in | works | FR-018 |
| Resize to 360px and 1920px | no horizontal scroll of content; sidebar becomes a drawer when narrow | SC-004 |
| Tab through the shell | every control reachable, focus visible | FR-017, SC-006 |
| Viewport 1376px | rail about 56px, sidebar about 280px, content column about 1024px | PC-012, PC-013 |

## 4. Process-compose

```bash
process-compose up -p 18181
```

Expect `build` completed, `site` ready on 3100, `dashboard` ready on 4100 showing first-run setup (or sign-in if the data directory already exists).
