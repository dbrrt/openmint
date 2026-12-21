# Quickstart: validate projects and site serving (D02)

Prerequisites: Zig 0.16, a claimed D01 instance.

## 1. Automated checks

```bash
zig build test
python3 .claude/skills/mintlify-parity/scripts/parity_check.py
```

Baseline at the start of D02: required identifiers mentioned 174/507 (34%).

## 2. Create and serve

```bash
zig build
./zig-out/bin/openmint serve --data /tmp/om-d02 --port 4100
```

Sign in, create a project from `docs` with slug `sample`, then:

```bash
./zig-out/bin/openmint build docs --out /tmp/om-d02-build
curl -sS http://127.0.0.1:4100/sites/sample/ | cmp - /tmp/om-d02-build/index.html
curl -si http://127.0.0.1:4100/sites/sample/missing-page | head -1
```

Expect the home page bytes to match, and the missing page to return 404 with the site's 404 body.
