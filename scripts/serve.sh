#!/bin/sh
# Serve the build folder on localhost and rebuild the HTML when a file changes.
#
# Usage: serve.sh BUILD PORT MAKE [TRIES]
#
# If PORT is taken (for example by `make serve` in another repo), the next
# ports are tried in turn: PORT+1, PORT+2 ... up to TRIES fallback ports
# (default 20). The URL printed at the start shows the port in use.
#
# The rebuild is a plain loop that runs `make all` every 2 seconds; make only
# rebuilds what changed, so this costs almost nothing and needs no file watcher.
# PDFs are rebuilt too, so the PDF button never downloads an outdated file.
# WeasyPrint's CSS warnings are filtered out; errors still show.
# The server listens on 127.0.0.1 only, so the pages are not visible on the network.
set -eu
BUILD=$1
PORT=$2
MAKE=$3
TRIES=${4:-20}

# True if nothing listens on 127.0.0.1:$1. The test bind does not set
# SO_REUSEADDR, so it also fails when another server holds the port on all
# interfaces (0.0.0.0), which a reusing bind would quietly share on macOS.
port_free() {
    python3 -c 'import socket, sys
s = socket.socket()
try:
    s.bind(("127.0.0.1", int(sys.argv[1])))
except OSError:
    sys.exit(1)' "$1"
}

$MAKE -s all 2>&1 | grep -v '^WARNING' || true

SERVER=
LAST=$((PORT + TRIES))
P=$PORT
while [ "$P" -le "$LAST" ]; do
    if port_free "$P"; then
        python3 -m http.server "$P" --bind 127.0.0.1 --directory "$BUILD" >/dev/null 2>&1 &
        SERVER=$!
        # Another process may have taken the port in the meantime
        sleep 0.5
        if kill -0 "$SERVER" 2>/dev/null; then
            break
        fi
        SERVER=
    fi
    P=$((P + 1))
done

if [ -z "$SERVER" ]; then
    echo "No free port between $PORT and $LAST. Stop another server or set PORT=..." >&2
    exit 1
fi
[ "$P" -ne "$PORT" ] && echo "Port $PORT is in use, using $P instead."
PORT=$P
trap 'kill $SERVER 2>/dev/null; exit 0' INT TERM EXIT

echo "Serving $BUILD at http://127.0.0.1:$PORT/  (rebuilding on change, Ctrl-C to stop)"
while sleep 2; do
    $MAKE -s all 2>&1 | grep -v '^WARNING' || true
done
