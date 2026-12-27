# Package Grain on macOS

Run these commands from the repository root on a Mac with Xcode and Python 3.11 or newer. Local development only needs the normal app build. Distribution requires your own Developer ID Application certificate and a configured notarytool keychain profile. Keep signing material out of Git.

The scripts target version 0.9.1, build 16. Start in a fresh checkout. Set `GRAIN_SIGN_IDENTITY` to your certificate name and `NOTARY_PROFILE` to your keychain profile name.

```sh
python3 -m venv .dmg-venv
.dmg-venv/bin/pip install -r dmg/requirements.txt
./build.sh
./dmg/prepare.sh
./dmg/sign.sh dmg16 app
xcrun notarytool submit dmg16/Grain-app.zip --keychain-profile "$NOTARY_PROFILE" --wait
```

Check for **Accepted** before continuing. The ZIP is the intermediate Apple submission.

```sh
xcrun stapler staple dmg16/Grain.app
./dmg/build.sh dmg16
./dmg/check.sh "$PWD/dmg16/Grain-0.9.dmg" --check-contents
./dmg/sign.sh dmg16 dmg
xcrun notarytool submit dmg16/Grain-0.9.dmg --keychain-profile "$NOTARY_PROFILE" --wait
```

Once Apple accepts the disk image, attach the ticket and verify a fresh install.

```sh
xcrun stapler staple dmg16/Grain-0.9.dmg
./dmg/check.sh "$PWD/dmg16/Grain-0.9.dmg"
```

The check mounts the installer read-only, checks its Finder layout and Applications shortcut, copies the app to a temporary directory and verifies it after ejecting the disk. It prints the SHA-256 checksum for publication.
