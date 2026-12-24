#!/usr/bin/env python3
"""Packs the icon libraries into src/icons/, where the binary embeds them.

Needs npm to download the packages. Usage: python3 tools/icons.py [work-dir]

Each output file has one icon per line, sorted by name in byte order:
    name<TAB>svg content          an icon
    name<TAB>=other-name          the same picture under another name
Font Awesome names start with their style (`r/`, `s/`, `b/`), and their
content starts with the size of the view box: `512 512<TAB><path .../>`.
"""
import pathlib
import re
import subprocess
import sys
import tarfile
import tempfile

LUCIDE, TABLER, AWESOME = "lucide-static@1.96.0", "@tabler/icons@3.61.0", "@fortawesome/fontawesome-free@7.3.1"
OUT = pathlib.Path(__file__).resolve().parent.parent / "src" / "icons"


def fetch(package, work):
    name = subprocess.run(["npm", "pack", "--silent", package], cwd=work, check=True, capture_output=True, text=True).stdout.split()[-1]
    folder = work / name.removesuffix(".tgz")
    folder.mkdir(exist_ok=True)
    with tarfile.open(work / name) as tar:
        tar.extractall(folder, filter="data")
    return folder / "package"


def content(path):
    text = re.sub(r"<!--.*?-->", "", path.read_text(), flags=re.S)
    head, inner = re.search(r"<svg([^>]*)>(.*)</svg>", text, re.S).groups()
    inner = re.sub(r"\s+", " ", inner)
    inner = re.sub(r"> <", "><", inner).replace(" />", "/>").strip()
    if re.search(r"<(script|foreignObject|image|use)|\son\w+=|href", inner):
        sys.exit(f"{path}: unexpected content")
    return head, inner


def write(name, icons):
    # Libraries keep old names as copies of the same picture.
    lines, first = {}, {}
    for key in sorted(icons):
        target = first.setdefault(icons[key], key)
        lines[key] = icons[key] if target == key else "=" + target
    data = b"".join(f"{key}\t{lines[key]}\n".encode() for key in sorted(lines, key=str.encode))
    (OUT / name).write_bytes(data)
    print(f"{name}: {len(first)} icons, {len(lines) - len(first)} aliases, {len(data) // 1024} KiB")


def main():
    work = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else tempfile.mkdtemp())
    OUT.mkdir(exist_ok=True)

    icons = {}
    folder = fetch(LUCIDE, work)
    for path in sorted((folder / "icons").glob("*.svg")):
        icons[path.stem] = content(path)[1]
    write("lucide.txt", icons)
    licenses = ["Lucide (lucide.txt), " + LUCIDE + "\n\n" + (folder / "LICENSE").read_text()]

    icons = {}
    folder = fetch(TABLER, work)
    for style, suffix in (("outline", ""), ("filled", "-filled")):
        for path in (folder / "icons" / style).glob("*.svg"):
            body = content(path)[1].replace('<path stroke="none" d="M0 0h24v24H0z" fill="none"/>', "")
            icons[path.stem + suffix] = body
    write("tabler.txt", icons)
    licenses.append("Tabler Icons (tabler.txt), " + TABLER + "\n\n" + (folder / "LICENSE").read_text())

    icons = {}
    folder = fetch(AWESOME, work)
    for style in ("regular", "solid", "brands"):
        for path in (folder / "svgs" / style).glob("*.svg"):
            head, body = content(path)
            box = re.search(r'viewBox="0 0 (\d+ \d+)"', head).group(1)
            icons[f"{style[0]}/{path.stem}"] = box + "\t" + body.replace('fill="currentColor" ', "")
    write("fontawesome.txt", icons)
    licenses.append("Font Awesome Free (fontawesome.txt), " + AWESOME + "\n\n" + (folder / "LICENSE.txt").read_text())

    (OUT / "LICENSES.txt").write_text(("\n\n" + "=" * 80 + "\n\n").join(licenses))


main()
