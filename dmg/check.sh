#!/bin/bash
# Verify the actual install from a clean temporary mount, without opening the user's library.
set -euo pipefail
cd "$(dirname "$0")/.."
disk="$1"
tmp=$(mktemp -d "$PWD/.check-installer.XXXXXX")
volume="$tmp/disk"
mkdir "$volume" "$tmp/Applications"
trap 'if [ -L "$volume/Applications" ]; then hdiutil detach "$volume"; fi' EXIT
hdiutil verify "$disk" -quiet
if [ "${2:-}" != --check-contents ]; then
    codesign --verify --strict --verbose=2 "$disk"
    xcrun stapler validate "$disk"
    spctl --assess --type open --context context:primary-signature --verbose=4 "$disk"
fi
hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$volume" "$disk"
test "$(readlink "$volume/Applications")" = /Applications
.dmg-venv/bin/python - "$volume" <<'PY'
from pathlib import Path
from ds_store import DSStore
import sys, plistlib
root=Path(sys.argv[1])
assert set(p.name for p in root.iterdir() if not p.name.startswith('.'))=={'Grain.app','Applications'}
assert (root/'.VolumeIcon.icns').is_file() and (root/'.background.tiff').is_file()
with DSStore.open(str(root/'.DS_Store'),'r') as db:
    view=db['.']['icvp']
    print('Finder',db['.']['bwsp']['WindowBounds'],db['Grain.app']['Iloc'],db['Applications']['Iloc'])
    assert view['backgroundType']==2 and view['backgroundImageAlias']
    assert view['iconSize']==112 and view['arrangeBy']=='none'
    assert tuple(db['Grain.app']['Iloc'])==(148,184)
    assert tuple(db['Applications']['Iloc'])==(472,184)
info=plistlib.loads((root/'Grain.app/Contents/Info.plist').read_bytes())
assert info==plistlib.loads(Path('Info.plist').read_bytes())
assert info['CFBundleIdentifier']=='com.albertzhang.grain'
assert info['SURequireSignedFeed'] and info['SURequireFeedBundleIdentifier']
assert info['SUVerifyUpdateBeforeExtraction'] and not info['SUAllowsAutomaticUpdates']
framework=root/'Grain.app/Contents/Frameworks/Sparkle.framework'
for f in ('Sparkle','Autoupdate','Updater.app/Contents/MacOS/Updater'):
    assert (framework/f).is_file()
print(info['CFBundleShortVersionString'], 'build', info['CFBundleVersion'])
PY
app="$tmp/Applications/Grain.app"
ditto "$volume/Grain.app" "$app"
hdiutil detach "$volume"
trap - EXIT
build=$(plutil -extract CFBundleVersion raw Info.plist)
cmp "$app/Contents/Resources/Grain.icns" ".release/$build/Grain.app/Contents/Resources/Grain.icns"
codesign --verify --deep --strict --verbose=2 "$app"
xcrun stapler validate "$app"
spctl --assess --type execute --verbose=4 "$app"
syspolicy_check distribution "$app"
shasum -a 256 "$disk"
