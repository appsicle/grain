#!/bin/bash
# Copy sources to your development Mac without deleting remote files.
set -euo pipefail
cd "$(dirname "$0")"
: "${GRAIN_MAC:?Set GRAIN_MAC to your SSH destination, e.g. user@mac}"
ssh "$GRAIN_MAC" 'mkdir -p "$HOME/Developer/grain"'
rsync -a --exclude .git --exclude out --exclude node_modules --exclude .env --exclude .venv --exclude .dmg-venv --exclude '.sparkle/' --exclude '.release/' --exclude '.check-installer.*/' --exclude 'dmg[0-9]*/' --exclude launch/ ./ "$GRAIN_MAC:Developer/grain/"
if [ "$#" -gt 0 ]; then
  ssh "$GRAIN_MAC" "export PATH=\$HOME/.blood/bin:\$PATH; cd ~/Developer/grain && $1"
fi
