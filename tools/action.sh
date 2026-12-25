#!/usr/bin/env bash
# The steps of the GitHub action in action.yml.
#
# Usage: tools/action.sh download|compile|check|build
# Inputs come from environment variables, which action.yml sets.
set -eo pipefail

bin="$RUNNER_TEMP/omint/bin"

# The tag of the newest release, or nothing.
latest() {
    local page
    page=$(curl -fsSL --retry 3 -o /dev/null -w '%{url_effective}' "https://github.com/$REPOSITORY/releases/latest") || return 0
    case "$page" in */releases/tag/*) echo "${page##*/}" ;; esac
}

# Put the release binary of VERSION, or else of a version tag, on PATH. Without
# one, say so and let the next steps compile it.
download() {
    # Empty when a workflow uses the action from its own checkout, as `./`.
    REPOSITORY=${REPOSITORY:-dbrrt/openmint}
    case "$VERSION" in
        "") ;;
        latest) REF=$(latest) ;;
        *) REF="v${VERSION#v}" ;;
    esac
    if [[ ! "$REF" =~ ^v[0-9]+\.[0-9]+\.[0-9]+ ]] || [ "$(uname -s)" != Linux ]; then
        echo "No release binary for '${REF:-a local action}' on $(uname -s); compiling omint"
        return
    fi
    local name url work
    name="omint-${REF#v}-$(uname -m)-linux"
    url="https://github.com/$REPOSITORY/releases/download/$REF"
    work=$(mktemp -d "$RUNNER_TEMP/omint-download.XXXXXX")
    cd "$work"
    if ! curl -fsSL --retry 3 -O "$url/$name.tar.gz" -O "$url/SHA256SUMS"; then
        # Another version than the one asked for would be a surprise.
        if [ -n "$VERSION" ] && [ "$VERSION" != latest ]; then
            echo "::error title=omint::There is no omint $VERSION for $(uname -m) at $url"
            exit 2
        fi
        echo "Cannot download $url/$name.tar.gz; compiling omint"
        return
    fi
    # A file that does not match its checksum is an error, not a reason to compile.
    sha256sum --ignore-missing -c SHA256SUMS
    tar -xzf "$name.tar.gz"
    mkdir -p "$bin"
    install -m 755 "$name/omint" "$bin/omint"
    "$bin/omint" version
    echo "$bin" >> "$GITHUB_PATH"
    echo "found=true" >> "$GITHUB_OUTPUT"
}

compile() {
    cd "$GITHUB_ACTION_PATH"
    zig build omint-only -Doptimize=ReleaseSafe --prefix "$RUNNER_TEMP/omint"
    "$bin/omint" version
    echo "$bin" >> "$GITHUB_PATH"
}

# Run omint with workflow commands off: its output quotes file names and text
# from the docs, which a pull request controls.
quoted() {
    local token status=0
    token="omint-$RANDOM$RANDOM$RANDOM"
    echo "::stop-commands::$token"
    omint "$@" || status=$?
    echo "::$token::"
    return "$status"
}

# The docs folder relative to the workspace, with a slash at the end, so that
# annotations land on the right file. Empty for the workspace itself.
docs_prefix() {
    local root=$DIRECTORY path
    [ -f "$root/docs.json" ] || root="$root/docs"
    path=$(cd "$root" 2>/dev/null && pwd -P) || return 0
    path="${path#"$(cd "$GITHUB_WORKSPACE" && pwd -P)"}/"
    echo "${path#/}"
}

# GitHub's escapes for workflow commands.
# shellcheck disable=SC2016  # jq reads the $ names, not the shell
escapes='
  def text: gsub("%"; "%25") | gsub("\r"; "%0D") | gsub("\n"; "%0A");
  def property: tostring | text | gsub(":"; "%3A") | gsub(","; "%2C");
  def annotation($level):
    "::\($level) file=\($prefix + .file | property)"
    + (if .line then ",line=\(.line),col=\(.column)" else "" end)
    + ",title=\("omint: " + .rule | property)::\(.message | text)";
'

annotate_validate() {
    # GitHub shows the first ten of each level, and errors matter most.
    { omint validate "$DIRECTORY" --format json "$@" || true; } |
        jq -r --arg prefix "$prefix" "$escapes"'
          .diagnostics | sort_by(.severity != "error")[] | annotation(.severity)'
}

annotate_links() {
    { omint broken-links "$DIRECTORY" "$@" || true; } |
        jq -rR --arg prefix "$prefix" "$escapes"'
          capture("^(?<file>.+?):(?<line>[0-9]+):(?<column>[0-9]+)  (?<message>.+)$")
          | .rule = "broken-links" | annotation("error")'
}

check() {
    local prefix line failed=0 status words
    prefix=$(docs_prefix)
    while IFS= read -r line; do
        read -ra words <<< "$line"
        [ "${#words[@]}" -gt 0 ] || continue
        case "${words[0]}" in
            validate | broken-links | a11y) ;;
            *)
                echo "::error title=omint::checks takes validate, broken-links and a11y, one per line"
                exit 2
                ;;
        esac
        echo "::group::omint $line"
        status=0
        quoted "${words[0]}" "$DIRECTORY" "${words[@]:1}" || status=$?
        echo "::endgroup::"
        # 2 means that omint could not run, so there is nothing to annotate.
        if [ "$status" -gt 1 ]; then
            echo "::error title=omint::omint ${words[0]} could not run. The log has the reason"
            exit "$status"
        fi
        case "${words[0]}" in
            validate) annotate_validate "${words[@]:1}" ;;
            broken-links) [ "$status" = 0 ] || annotate_links "${words[@]:1}" ;;
            a11y) [ "$status" = 0 ] || echo "::error title=omint::omint a11y found problems. The log lists them" ;;
        esac
        [ "$status" = 0 ] || failed=1
    done <<< "$CHECKS"
    return "$failed"
}

build() {
    case "$OUT" in
        /*) ;;
        *) OUT="$GITHUB_WORKSPACE/$OUT" ;;
    esac
    quoted build "$DIRECTORY" --out "$OUT" --base-path "$BASE_PATH"
    echo "out=$OUT" >> "$GITHUB_OUTPUT"
}

case "$1" in
    download | compile | check | build) "$1" ;;
    *)
        echo "Usage: tools/action.sh download|compile|check|build" >&2
        exit 2
        ;;
esac
