# Forwards to moon. Task definitions live in moon.yml.
# Site:      http://127.0.0.1:3100
# Dashboard: http://127.0.0.1:4100
# process-compose control API: 18181 (override with PC_PORT_NUM)

# Start the sample site and dashboard under process-compose.
default:
    moon run openmint:stack

# Start without the TUI. Extra args go to process-compose, e.g. `just logs -p 18182`.
logs *args:
    moon run openmint:stack -- -t=false {{args}}
