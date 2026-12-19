#!/usr/bin/env python3
"""Report which identifiers of the Mintlify surface the source tree mentions.

Reads assets/surface.json (the inventory of config keys, components,
frontmatter keys, DOM hooks, served paths and so on) and searches the source
for each identifier. An identifier the code never mentions cannot be
implemented, so the "missing" list is a reliable to-do list. The reverse does
not hold: a mention proves the name is known, not that the behaviour is right.
Behaviour is checked by fixtures and tests, not by this script.

Usage:
  parity_check.py                      # summary table for ./src
  parity_check.py --missing            # also list every missing identifier
  parity_check.py --category components --missing
  parity_check.py --roots src web      # search several directories
  parity_check.py --json               # machine-readable result
  parity_check.py --fail-under 80      # exit 1 if required coverage < 80%

Categories marked optional in the inventory (vendor integrations, hosted-only
commands, theme version 1 leftovers) are reported but do not count toward the
required coverage figure.
"""
import argparse
import json
import os
import re
import signal
import subprocess
import sys

TEXT_EXT = {".zig", ".zon", ".css", ".js", ".mjs", ".ts", ".tsx", ".jsx", ".html", ".svg", ".json", ".md", ".mdx", ".sql", ".sh", ".py", ".go", ".rs"}
SKIP_DIRS = {".git", ".zig-cache", "zig-out", "zig-cache", "node_modules", "dist", ".openmint", ".specify", ".claude", "specs"}


def repo_root():
    try:
        return subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True, check=True).stdout.strip()
    except Exception:
        return os.getcwd()


def read_sources(roots):
    """Return [(path, text)] for every text file under the roots."""
    files = []
    for root in roots:
        if os.path.isfile(root):
            files.append((root, open(root, encoding="utf-8", errors="replace").read()))
            continue
        for dirpath, dirnames, filenames in os.walk(root):
            dirnames[:] = [d for d in dirnames if d not in SKIP_DIRS]
            for name in sorted(filenames):
                if os.path.splitext(name)[1] in TEXT_EXT:
                    path = os.path.join(dirpath, name)
                    try:
                        files.append((path, open(path, encoding="utf-8", errors="replace").read()))
                    except OSError:
                        pass
    return files


def text_for(cat, files):
    """All source text, or only files whose path contains one of the
    category's "within" hints (for words too common to search everywhere,
    such as CLI command names)."""
    hints = cat.get("within")
    if hints:
        picked = [t for p, t in files if any(h in os.path.basename(p) for h in hints)]
        if picked:
            return "\n".join(picked)
    return "\n".join(t for _, t in files)


def matcher(cat):
    pattern = cat.get("pattern", "{}")
    is_regex = bool(cat.get("regex"))

    def test(item, text):
        if is_regex:
            return re.search(pattern.replace("{}", re.escape(item)), text) is not None
        needle = pattern.replace("{}", item)
        if needle in text:
            return True
        # Dotted component names are often stored without the dot (Color.Row
        # as ColorRow) or resolved from a parent plus member lookup.
        if "." in item:
            return pattern.replace("{}", item.replace(".", "")) in text or pattern.replace("{}", item.split(".", 1)[1]) in text
        return False

    return test


def main():
    signal.signal(signal.SIGPIPE, signal.SIG_DFL)
    here = os.path.dirname(os.path.abspath(__file__))
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--surface", default=os.path.join(here, "..", "assets", "surface.json"))
    ap.add_argument("--roots", nargs="+", default=None, help="directories or files to search (default: <repo>/src)")
    ap.add_argument("--category", action="append", help="limit to this category (repeatable)")
    ap.add_argument("--missing", action="store_true", help="list missing identifiers")
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--fail-under", type=float, default=None, metavar="PCT")
    args = ap.parse_args()

    surface = json.load(open(args.surface, encoding="utf-8"))
    roots = args.roots or [os.path.join(repo_root(), "src")]
    files = read_sources(roots)
    if not files:
        sys.exit(f"no source files found under: {', '.join(roots)}")

    result, req_total, req_found = {}, 0, 0
    for name, cat in surface["categories"].items():
        if args.category and name not in args.category:
            continue
        test = matcher(cat)
        text = text_for(cat, files)
        found = [i for i in cat["items"] if test(i, text)]
        missing = [i for i in cat["items"] if i not in found]
        optional = bool(cat.get("optional"))
        if not optional:
            req_total += len(cat["items"])
            req_found += len(found)
        result[name] = {"total": len(cat["items"]), "found": len(found), "missing": missing, "optional": optional, "reference": cat.get("reference", "")}

    pct = 100.0 * req_found / req_total if req_total else 100.0
    if args.json:
        print(json.dumps({"roots": roots, "files": len(files), "required_coverage_pct": round(pct, 1), "categories": result}, indent=1))
    else:
        print(f"searched {len(files)} files under {', '.join(os.path.relpath(r) for r in roots)}")
        print(f"{'category':30} {'found':>11}   {'%':>4}  reference")
        for name, r in result.items():
            p = 100.0 * r["found"] / r["total"] if r["total"] else 100.0
            tag = " (optional)" if r["optional"] else ""
            print(f"{name:30} {r['found']:>5}/{r['total']:<5} {p:>5.0f}  {r['reference']}{tag}")
        print(f"required identifiers mentioned: {req_found}/{req_total} ({pct:.0f}%)")
        if args.missing:
            for name, r in result.items():
                if r["missing"]:
                    print(f"\n[{name}] missing {len(r['missing'])}:")
                    print("  " + " ".join(r["missing"]))
    if args.fail_under is not None and pct < args.fail_under:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
