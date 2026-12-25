# Releasing Can You See My Screen

This document covers building, signing, notarising, and distributing a release DMG.

## Prerequisites

- macOS 15 or later with Xcode Command Line Tools (`swift`, `iconutil`, `codesign`, `hdiutil`, `xcrun notarytool`, `xcrun stapler`, `spctl`).
- Python 3 with venv and pip for the Finder layout. Packaging installs dmgbuild in an isolated build folder. After changing design/installer/background.html, run `node scripts/render-installer.mjs` on macOS with Chrome installed and commit both generated PNGs.
- A **Developer ID Application** certificate installed in your login keychain.
- Apple notarisation credentials (either an Apple ID with an app-specific password, or an App Store Connect API key).

Never write certificate names, team identifiers, SHA-1 hashes, or notarisation credentials into any file in the repository. Pass them only through environment variables or the macOS keychain.

## One-time notarisation setup

Store a notarisation profile in your login keychain once with `xcrun notarytool store-credentials`:

```zsh
xcrun notarytool store-credentials "cysms-notary" \
  --apple-id "<your-apple-id>" \
  --team-id "<your-team-id>" \
  --password "<app-specific-password>"
```

Alternatively, for an App Store Connect API key (also preferred for CI):

```zsh
xcrun notarytool store-credentials "cysms-notary" \
  --key "~/path/to/AuthKey_KEYID.p8" \
  --key-id "<key-id>" \
  --issuer "<issuer-uuid>"
```

## Release procedure

1. **Check notices and licences.** Confirm [`THIRD-PARTY-NOTICES.md`](../THIRD-PARTY-NOTICES.md) and `licenses/` cover every bundled asset and that no unverified icons remain before a public release.
2. **Bump the version.** Edit [`VERSION`](../VERSION) at the repository root:
   - `version=X.Y.Z` sets `CFBundleShortVersionString` and the DMG filename.
   - `build=N` sets `CFBundleVersion` (increment monotonically for every release).
3. **Run tests.**
   ```zsh
   scripts/test.sh
   ```
4. **Export signing and notarisation environment variables.** Find the SHA-1 hash of your Developer ID Application certificate with `security find-identity -v -p codesigning` and export it in the current shell:
   ```zsh
   export CYSMS_SIGN_IDENTITY="<developer-id-sha1>"
   export CYSMS_NOTARY_PROFILE="cysms-notary"
   ```
5. **Build and package the DMG.**
   ```zsh
   scripts/package.sh
   ```
   This runs `scripts/bundle.sh --release` (building `Can You See My Screen.app` with bundle ID `dev.almanac.cysms` and CLI identifier `dev.almanac.cysms.cli`, without installing to `~/Applications`), creates `.build/dist/CanYouSeeMyScreen-<version>.dmg` with an `/Applications` symlink, signs the DMG with a secure timestamp, submits it to `notarytool` and waits, staples the notarisation ticket, and verifies Gatekeeper acceptance with `spctl`.

   If `CYSMS_NOTARY_PROFILE` is unset, `scripts/package.sh` stops after signing and prints that the image is not notarised. Do not distribute an unnotarised DMG.
6. **Verify on a clean Mac or clean user account.** Drag the app from the DMG into `/Applications`, open it without Gatekeeper errors, confirm permissions are requested cleanly, and verify an in-place upgrade over a previous release keeps all privacy grants.
7. **Tag and publish.** Commit the `VERSION` update, create a git tag (`v<version>`), push, and upload `.build/dist/CanYouSeeMyScreen-<version>.dmg` to the GitHub Release.

## Architecture note

`scripts/bundle.sh` currently builds for the host architecture (Apple silicon). To ship a universal binary for Intel Macs later, build `arm64` and `x86_64` triples separately and join both `CanYouSeeMyScreen` and `see` with `lipo` (see [`docs/quirks/swiftpm-universal-needs-xcode.md`](quirks/swiftpm-universal-needs-xcode.md)).

## Automatic updates

The app updates itself with [Sparkle 2](https://sparkle-project.org/documentation/), from version 0.7.0 on. Older versions have no updater and must be replaced by hand once.

- **Feed:** each release publishes a signed `appcast.xml` next to its DMG. Installed apps read `releases/latest/download/appcast.xml` once a day.
- **Notice:** the notch says "Update available", and the menu keeps an Update button until the person answers. Sparkle's window opens only when they click. A version found during a recording is announced afterwards.
- **Build number:** Sparkle compares `build` in `VERSION`, not `version`. The release workflow refuses a build number that did not grow.
- **Signing key:** the private EdDSA key is the `SPARKLE_PRIVATE_KEY` repository secret and the `dev.almanac.cysms` Sparkle item in the owner's login keychain. The public half is `SUPublicEDKey` in `scripts/Info.plist`. Installed apps refuse an update that this key did not sign, so keep a backup.
- **Dev builds** have no feed and never update.
