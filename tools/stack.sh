#!/usr/bin/env bash
# Starts process-compose with Zig 0.16.0. Args go to `process-compose up`.
set -euo pipefail
cd "$(dirname "$0")/.."

zig016="${HOME}/.proto/tools/zig/0.16.0"
if [ -x "${zig016}/zig" ]; then
    export PATH="${zig016}:${PATH}"
fi
ver="$(zig version)"
if [ "${ver}" != "0.16.0" ]; then
    echo "OpenMint needs Zig 0.16.0, found ${ver}" >&2
    exit 1
fi
export PC_PORT_NUM="${PC_PORT_NUM:-18181}"
exec process-compose up "$@"
