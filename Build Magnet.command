#!/bin/sh
# Build and verify a separate app in this folder, leaving the installed Grain untouched.
set -eu
cd "$(dirname "$0")"
export PATH="$HOME/.blood/bin:$PATH"
./tools/test.sh
./build.sh
unset GRAIN_DEV GRAIN_BENCH GRAIN_SCRIPT
./tools/magnet.sh >out/magnet.log 2>&1 || { tail -40 out/magnet.log; exit 1; }
open -R "$PWD/out/Grain.app"
