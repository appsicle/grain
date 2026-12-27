#!/bin/bash
# Use the SHA-256 from the accepted Mac release after dmg/check.sh passes.
set -euo pipefail
cd "$(dirname "$0")"
name=Grain-0.9.dmg
if [ "$#" != 1 ] || ! [[ "$1" =~ ^[a-f0-9]{64}$ ]]; then
    echo "Usage: ./package-public.sh <verified DMG sha256>" >&2
    exit 2
fi
printf '%s  build/%s\n' "$1" "$name" | sha256sum -c -
test "$(stat -c%s "build/$name")" -lt 26214400
test "$(grep -o 'href="Grain-0.9.dmg"' index.template.html | wc -l)" = 2
cp "build/$name" "web/$name"
cp build/appcast.xml web/appcast.xml
python3 check_update.py
cp index.template.html web/index.html
if [ -f web/Grain-0.9.zip ]; then
  mv web/Grain-0.9.zip "build/previous-$(sha256sum web/Grain-0.9.zip | cut -c1-12).zip"
fi
sha256sum "web/$name" web/appcast.xml >build/checked.sha256
(cd web && sha256sum "$name" >SHA256.txt)
