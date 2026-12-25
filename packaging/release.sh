#!/bin/sh
# Build the Linux release archives into dist/release/.
#
#   omint-<version>-<arch>-linux.tar.gz   static omint, README, LICENSE and icon licenses
#   SHA256SUMS                            checksums of the archives
#   NOTES.md                              release notes
#
# Usage: packaging/release.sh [version]
# The version must match build.zig.zon, which the binary reports.
set -eu
cd "$(dirname "$0")/.."

manifest=$(awk -F'"' '/^ *\.version *=/ { print $2; exit }' build.zig.zon)
version="${1:-$manifest}"
if [ "$version" != "$manifest" ]; then
    echo "release: asked for $version, but build.zig.zon says $manifest" >&2
    exit 1
fi

# The install instructions name the version, so they have to move with it.
stale=$(grep -rnE '(omint-|openmint@v|download/v|[Vv]ersion )[0-9]+\.[0-9]+\.[0-9]+' \
    README.md docs/index.mdx docs/quickstart.mdx docs/github-actions.mdx apps/site/src/pages/index.astro |
    grep -vF "$version" || true)
if [ -n "$stale" ]; then
    echo "release: these lines name another version than $version:" >&2
    echo "$stale" >&2
    exit 1
fi

dest=dist/release
rm -rf "$dest"
mkdir -p "$dest/work"

build() {
    arch=$1
    zig build omint-only -Dtarget="$arch-linux-musl" -Doptimize=ReleaseSafe -Dstrip=true --prefix "$dest/work/$arch"
    name="omint-$version-$arch-linux"
    stage="$dest/work/$name"
    mkdir -p "$stage"
    cp "$dest/work/$arch/bin/omint" LICENSE README.md "$stage/"
    cp src/icons/LICENSES.txt "$stage/ICON-LICENSES.txt"
    chmod 755 "$stage/omint"
    file "$stage/omint" | grep -q 'statically linked' || {
        echo "release: omint for $arch is not static" >&2
        exit 1
    }
    # Fixed times and owners: the same source gives the same archive.
    tar -C "$dest/work" --sort=name --owner=0 --group=0 --numeric-owner --mtime='1980-01-01 00:00Z' -cf - "$name" |
        gzip -n -9 > "$dest/$name.tar.gz"
    echo "release: $dest/$name.tar.gz"
}

# The two builds share nothing but the cache, so they run side by side.
build x86_64 &
first=$!
build aarch64 &
second=$!
failed=0
wait "$first" || failed=1
wait "$second" || failed=1
[ "$failed" = 0 ] || exit 1

# Run the one this machine can run.
native="$dest/work/omint-$version-$(uname -m)-linux/omint"
if [ -x "$native" ]; then
    [ "$("$native" version)" = "omint $version" ] || {
        echo "release: the binary does not report $version" >&2
        exit 1
    }
    "$native" validate docs
fi
rm -rf "$dest/work"

(cd "$dest" && sha256sum ./*.tar.gz | sed 's| \./| |' > SHA256SUMS)
cat > "$dest/NOTES.md" <<EOF
OpenMint reads the \`docs.json\` and MDX pages of a Mintlify project and writes a static documentation site you host yourself. This release is one program, \`omint\`, for Linux on x86_64 and aarch64. It needs nothing else installed.

    tar -xzf omint-$version-x86_64-linux.tar.gz
    install -Dm755 omint-$version-x86_64-linux/omint ~/.local/bin/omint
    omint new my-docs
    omint dev my-docs

\`sha256sum --ignore-missing -c SHA256SUMS\` checks the download.

- [Quickstart](https://dbrrt.github.io/openmint/docs/quickstart/)
- [Coming from Mintlify](https://dbrrt.github.io/openmint/docs/migrate/), with what is not supported yet
- [Changelog](https://dbrrt.github.io/openmint/docs/changelog/)
EOF
echo "release: wrote $dest"
