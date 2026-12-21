#!/bin/zsh
# Build the release app, package it into a signed DMG with an Applications link,
# and when CYSMS_NOTARY_PROFILE is set, notarise, staple, and verify with spctl.
#   CYSMS_SIGN_IDENTITY=<sha1> [CYSMS_NOTARY_PROFILE=<profile>] scripts/package.sh
set -euo pipefail
zmodload zsh/datetime
cd "${0:A:h}/.."
ROOT=$PWD

IDENTITY=${CYSMS_SIGN_IDENTITY:-}
if [[ -z $IDENTITY || $IDENTITY == - ]] || ! security find-identity -v -p codesigning | awk -v id="$IDENTITY" '$2 == id && /Developer ID Application:/ {found=1} END {exit !found}'; then
  print -u2 "Set CYSMS_SIGN_IDENTITY to a valid Developer ID Application SHA-1."
  exit 64
fi

if [[ ! -f $ROOT/VERSION ]]; then
  print -u2 "Missing VERSION file at repository root."
  exit 65
fi
SHORT_VERSION=$(awk -F= '$1 == "version" { print $2; exit }' "$ROOT/VERSION")
if [[ ! $SHORT_VERSION =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]]; then
  print -u2 "Invalid VERSION file: expected version=X.Y.Z."
  exit 65
fi

APP=$(scripts/bundle.sh --release)
OUT="$ROOT/.build/dist"
STAGE="$OUT/stage"
DMG="$OUT/CanYouSeeMyScreen-${SHORT_VERSION}.dmg"

rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
trap 'rm -rf "$STAGE"' EXIT

t0=$EPOCHREALTIME
ditto "$APP" "$STAGE/${APP:t}"
ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -volname "Can You See My Screen" -srcfolder "$STAGE" -fs APFS -format ULFO "$DMG"
codesign --force --timestamp --identifier dev.almanac.cysms.dmg --sign "$IDENTITY" "$DMG"
codesign --verify --strict "$DMG"
t1=$EPOCHREALTIME
printf 'dmg %s bytes, packaged+signed in %.2fs\n' "$(stat -f %z "$DMG")" $((t1 - t0)) >&2

if [[ -n ${CYSMS_NOTARY_PROFILE:-} ]]; then
  xcrun notarytool submit "$DMG" --keychain-profile "$CYSMS_NOTARY_PROFILE" --wait >&2
  xcrun stapler staple "$DMG" >&2
  xcrun stapler validate "$DMG" >&2
  spctl -a -t open --context context:primary-signature "$DMG" >&2
  print -u2 "Notarised, stapled, and verified with spctl."
else
  print -u2 "Not notarised: CYSMS_NOTARY_PROFILE is not set. See docs/releasing.md before distributing."
fi

print -r -- "$DMG"
