# Package Grain on macOS

Build on an Apple silicon Mac with Xcode, Blood 0.0.24 and Python 3.11 or newer. Set `GRAIN_SIGN_IDENTITY` to your Developer ID Application certificate name and `NOTARY_PROFILE` to your notarytool keychain profile. Keep signing keys in Keychain.

## Release checklist

1. Increase the numeric `CFBundleVersion` in Info.plist. Match `CFBundleShortVersionString` to the version in package.blood.
2. Add short release notes in `dmg/notes/<version>.html`. Use an HTML fragment without scripts or external assets.
3. In a clean checkout run the following from the repo root. Preparation verifies the pinned Sparkle download and embeds its Apple silicon binaries. Local builds skip this step.

```sh
python3 -m venv .dmg-venv
.dmg-venv/bin/pip install -r dmg/requirements.txt
stage=".release/$(plutil -extract CFBundleVersion raw Info.plist)"
./tools/test.sh
./build.sh
./dmg/prepare.sh
./dmg/sign.sh "$stage" app
xcrun notarytool submit "$stage/Grain-app.zip" --keychain-profile "$NOTARY_PROFILE" --wait
```

Wait for **Accepted**. The ZIP is only for Apple.

```sh
xcrun stapler staple "$stage/Grain.app"
./dmg/build.sh "$stage"
./dmg/check.sh "$PWD/$stage/Grain-0.9.dmg" --check-contents
./dmg/sign.sh "$stage" dmg
xcrun notarytool submit "$stage/Grain-0.9.dmg" --keychain-profile "$NOTARY_PROFILE" --wait
```

After the disk image is **Accepted**, verify a fresh install and sign the final DMG and feed with Sparkle.

```sh
xcrun stapler staple "$stage/Grain-0.9.dmg"
./dmg/check.sh "$PWD/$stage/Grain-0.9.dmg"
./dmg/updates.sh
./tools/updates.sh --menu
```

## Publish an update

- Copy `Grain-0.9.dmg` and `appcast.xml` from the stage into `launch/release/build/`. Preserve the exact bytes. Follow the [site release steps](../launch/README.md#publish-your-own-site) through preview.
- Run `./tools/updates.sh https://<preview-host>/appcast.xml` on the Mac. The probe uses the packaged framework in a temporary app. It tests the menu, a simulated older build and the current build without touching Photos or installing an update.
- Publish a GitHub release tagged `v<version>` with the stapled DMG and SHA256.txt. Check that its versioned download matches the staged disk. Each release uses a unique URL so a later release cannot replace an in-progress download.
- Publish the site with the signed feed, run its verification, then run `./tools/updates.sh` against production. A Git push alone does not notify users.

## Signing identity

The original Grain release uses the Sparkle signing key in the release Mac's Keychain under the account named by `CFBundleIdentifier`. Keep a secure backup and follow [Sparkle's signing guidance](https://sparkle-project.org/documentation/publishing/) for key changes. Never put the private key in a checkout.

For an independent fork, change the bundle identifier, feed URL, Developer ID and GitHub download paths in both `dmg/updates.sh` and `launch/release/check_update.py`. Run `./dmg/sparkle.sh`, then `.sparkle/bin/generate_keys --account <your-bundle-id>` once and put only its public key in `SUPublicEDKey`.
