#!/bin/bash
# Serve a single-file UI design so it can be opened in a browser and screenshotted.
# Usage: tools/design/serve.sh <design.jsx|design.tsx|design.html> [port]
#   .html     → serves the file's own folder (so its relative assets still load)
#   .jsx/.tsx → copies it into Design/_harness/ and mounts it with React 18 + Babel (in-browser)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SRC="${1:?usage: serve.sh <design file> [port]}"
PORT="${2:-8765}"
[ -f "$SRC" ] || { echo "Not found: $SRC" >&2; exit 1; }

case "$SRC" in
  *.html|*.htm)
    DIR="$(cd "$(dirname "$SRC")" && pwd)"
    URL="http://127.0.0.1:$PORT/$(basename "$SRC")"
    ;;
  *.jsx|*.tsx|*.js)
    DIR="$ROOT/Design/_harness"
    mkdir -p "$DIR"
    EXT="${SRC##*.}"
    cp "$ROOT/tools/design/harness.html" "$DIR/index.html"
    cp "$SRC" "$DIR/design.$EXT"
    QUERY="src=design.$EXT"
    # Tailwind's base styles would change a design that doesn't use Tailwind, so only add it when used.
    if ! grep -qE 'className=["{`][^"]*\b(flex|grid|p[xytrbl]?-[0-9]|m[xytrbl]?-[0-9]|text-(xs|sm|base|lg|[0-9]?xl)|bg-[a-z]+-[0-9]|rounded)' "$SRC"; then
      QUERY="$QUERY&notw=1"
    fi
    URL="http://127.0.0.1:$PORT/index.html?$QUERY"
    ;;
  *) echo "Unsupported file type: $SRC (use .html, .jsx or .tsx)" >&2; exit 1 ;;
esac

echo "Serving $SRC"
echo "Open: $URL"
echo "(Ctrl+C or kill this process to stop)"
exec python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$DIR"
