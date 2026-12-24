# Local stack. `just` starts process-compose.
# Site:      http://127.0.0.1:3100
# Dashboard: http://127.0.0.1:4100
# process-compose control API: 18181 (override with PC_PORT_NUM)

[private]
pc *args:
    #!/usr/bin/env bash
    set -euo pipefail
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
    exec process-compose up {{args}}

# Start the sample site and dashboard under process-compose.
default: (pc)

# Start without the TUI. Extra args go to process-compose, e.g. `just logs -p 18182`.
logs *args: (pc "-t=false" args)
