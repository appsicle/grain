#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p film
if [ -n "${CHROME_BIN:-}" ]; then
  set -- "--browser-executable=$CHROME_BIN" "$@"
fi
exec ./node_modules/.bin/remotion render src/index.jsx Grain film/Grain.mp4 --concurrency=6 --timeout=90000 "$@"
