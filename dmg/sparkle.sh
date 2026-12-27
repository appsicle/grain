#!/bin/bash
# The original SDK includes the Mac signing tools. Never bundle those.
set -euo pipefail
cd "$(dirname "$0")/.."
version=2.11.1
digest=d1ab0b72bb04127d1bc3c530a65521a69399149c772d18937e4b5a18a73ade98
mkdir -p .sparkle
cd .sparkle
archive="Sparkle-$version.tar.xz"
if ! test -f "$archive"; then
    curl -fsSL --retry 3 "https://github.com/sparkle-project/Sparkle/releases/download/$version/$archive" -o "$archive.part"
    mv "$archive.part" "$archive"
fi
echo "$digest  $archive" | shasum -a 256 -c -
tar -xf "$archive" Sparkle.framework bin LICENSE
