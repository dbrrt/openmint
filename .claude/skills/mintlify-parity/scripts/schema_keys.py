#!/usr/bin/env python3
"""List every key path in the published docs.json JSON Schema.

The schema is the authority for docs.json types, enums, required keys and
defaults (see references/docs-json.md). This prints one line per key path so a
spec, a test fixture or the parity check can enumerate the whole surface
instead of trusting a summary.

Usage:
  schema_keys.py <schema.json>              # table: path, type, flags
  schema_keys.py <schema.json> --paths      # bare paths only
  schema_keys.py <schema.json> --under navbar
  schema_keys.py <schema.json> --keys       # unique key names, one per line

Shapes that recur (the navigation containers nest inside each other) are
expanded once, at their shallowest path; deeper occurrences print
"= <that path>", meaning "same shape as the one expanded there".

Get the schema with scripts/fetch_upstream.sh (writes .openmint/upstream/).
Read-only: this never writes files and never touches the network.
"""
import json
import signal
import sys
from collections import deque

COMPOSITE = ("properties", "items", "anyOf", "oneOf", "allOf", "additionalProperties")


def pointer(schema, ref):
    """Resolve a local JSON Pointer such as #/definitions/x/anyOf/0."""
    node = schema
    for part in ref.lstrip("#").strip("/").split("/"):
        if part == "":
            continue
        part = part.replace("~1", "/").replace("~0", "~")
        node = node[int(part)] if isinstance(node, list) else node[part]
    return node


def resolve(schema, node):
    """Follow $ref chains. Returns (node, last pointer followed or None)."""
    last, hops = None, 0
    while isinstance(node, dict) and isinstance(node.get("$ref"), str) and node["$ref"].startswith("#") and hops < 40:
        last = node["$ref"]
        try:
            node = pointer(schema, last)
        except (KeyError, IndexError, ValueError):
            return {}, last
        hops += 1
    return node, last


def type_of(node):
    if not isinstance(node, dict):
        return "?"
    if "const" in node:
        return "const " + json.dumps(node["const"])
    if "enum" in node:
        return "enum " + "|".join(str(v) for v in node["enum"])
    t = node.get("type")
    if isinstance(t, list):
        return "|".join(t)
    if t:
        return t
    for k in ("anyOf", "oneOf", "allOf"):
        if k in node:
            return k
    if "not" in node:
        return "never"
    return "any"


def flags_of(node, required):
    flags = ["required"] if required else []
    if "default" in node:
        flags.append("default=" + json.dumps(node["default"]))
    for k in ("minimum", "maximum", "minLength", "maxLength", "minItems", "maxItems", "pattern", "format"):
        if k in node:
            flags.append(f"{k}={node[k]}")
    if node.get("deprecated"):
        flags.append("deprecated")
    return " ".join(flags)


class Walker:
    """Breadth-first walk, so a shape that recurs is expanded at its
    shallowest path and every deeper occurrence becomes "= <that path>"."""

    def __init__(self, schema):
        self.schema = schema
        self.rows = {}      # path -> set of (type, flags)
        self.first = {}     # pointer -> path where that shape was expanded
        self.queue = deque()

    def add(self, path, kind, flags):
        self.rows.setdefault(path, set()).add((kind, flags))

    def run(self, roots):
        for root in roots:
            self.queue.append((root, "", False))
        while self.queue:
            node, path, required = self.queue.popleft()
            self.expand(node, path, required, ())

    def expand(self, node, path, required, stack):
        node, ref = resolve(self.schema, node)
        if not isinstance(node, dict) or len(stack) > 40:
            return
        composite = any(k in node for k in COMPOSITE)
        if path:
            if ref and composite and self.first.get(ref, path) != path:
                self.add(path, "= " + self.first[ref], flags_of(node, required))
                return
            self.add(path, type_of(node), flags_of(node, required))
        if ref and composite:
            if ref in stack:
                return
            self.first.setdefault(ref, path)
            stack = stack + (ref,)
        for k in ("anyOf", "oneOf", "allOf"):
            for alt in node.get(k) or []:
                self.expand(alt, path, required, stack)   # same path, same depth
        req = set(node.get("required") or [])
        for key, child in (node.get("properties") or {}).items():
            self.queue.append((child, f"{path}.{key}" if path else key, key in req))
        if isinstance(node.get("items"), dict):
            self.queue.append((node["items"], path + "[]", False))
        if isinstance(node.get("additionalProperties"), dict):
            self.queue.append((node["additionalProperties"], path + ".*", False))


def main(argv):
    signal.signal(signal.SIGPIPE, signal.SIG_DFL)   # quiet when piped into head
    if len(argv) < 2 or argv[1] in ("-h", "--help"):
        print(__doc__)
        return 0
    schema = json.load(open(argv[1], encoding="utf-8"))
    under = argv[argv.index("--under") + 1] if "--under" in argv else None
    w = Walker(schema)
    # The root is a union with one variant per theme; they share one shape, so
    # walk them all and merge (theme collapses to the list of constants).
    w.run(schema.get("anyOf") or [schema])
    paths = [p for p in sorted(w.rows) if not under or p == under or p.startswith(under + ".") or p.startswith(under + "[")]
    if "--keys" in argv:
        names = set()
        for p in paths:
            for seg in p.replace("[]", "").split("."):
                if seg and seg != "*":
                    names.add(seg)
        print("\n".join(sorted(names)))
        return 0
    for path in paths:
        if "--paths" in argv:
            print(path)
            continue
        kinds = sorted(w.rows[path])
        types = " / ".join(sorted({k[0] for k in kinds if k[0] != "any"}) or ["any"])
        flags = " ".join(sorted({k[1] for k in kinds if k[1]}))
        print(f"{path}\t{types}\t{flags}".rstrip())
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
