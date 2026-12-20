#!/bin/zsh
# Package the bundled app as a signed DMG and (when credentials exist) notarise
# and staple it. Command Line Tools only: hdiutil, codesign, notarytool, stapler.
#   CYSMS_SIGN_IDENTITY=<sha1> [CYSMS_NOTARY_PROFILE=<keychain profile>] scripts/package.sh
set -euo pipefail
zmodload zsh/datetime
cd "${0:A:h}/.."
APP=$(scripts/bundle.sh 2>/dev/null)
OUT=.build/dist; rm -rf $OUT; mkdir -p $OUT/stage
t0=$EPOCHREALTIME
ditto "$APP" "$OUT/stage/Can You See My Screen.app"
ln -s /Applications "$OUT/stage/Applications"
DMG=$OUT/CanYouSeeMyScreen.dmg
hdiutil create -quiet -volname "Can You See My Screen?" -srcfolder $OUT/stage -fs APFS -format ULFO "$DMG"
codesign --force --timestamp --sign "$CYSMS_SIGN_IDENTITY" "$DMG"
t1=$EPOCHREALTIME
printf 'dmg %s bytes, made and signed in %.2fs\n' $(stat -f %z "$DMG") $((t1-t0))
if [[ -n ${CYSMS_NOTARY_PROFILE:-} ]]; then
  xcrun notarytool submit "$DMG" --keychain-profile "$CYSMS_NOTARY_PROFILE" --wait
  xcrun stapler staple "$DMG"
  spctl -a -vv -t open --context context:primary-signature "$DMG"
else
  echo "notarisation skipped: no CYSMS_NOTARY_PROFILE (see docs/research/app-foundations.md)"
fi
