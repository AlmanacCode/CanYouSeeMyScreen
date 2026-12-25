#!/bin/zsh
# Compare the SwiftPM and installed layouts without a certificate or a real recording.
set -euo pipefail
cd "${0:A:h}/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

swift build -c release --product CanYouSeeMyScreen --scratch-path "$work/build"
bin=$(swift build -c release --scratch-path "$work/build" --show-bin-path)
contents="$work/Screen.app/Contents"
mkdir -p "$contents/Frameworks" "$contents/MacOS" "$contents/Resources" "$work/source" "$work/packaged"
cp scripts/Info.plist "$contents/"
plutil -replace CFBundleIdentifier -string dev.almanac.cysms.bundlecheck "$contents/Info.plist"
for key in SUFeedURL SUPublicEDKey SUEnableAutomaticChecks; do plutil -remove "$key" "$contents/Info.plist"; done
cp "$bin/CanYouSeeMyScreen" "$contents/MacOS/"
ditto "$bin/Sparkle.framework" "$contents/Frameworks/Sparkle.framework"
install_name_tool -add_rpath @executable_path/../Frameworks "$contents/MacOS/CanYouSeeMyScreen" 2>/dev/null
codesign --force --sign - "$contents/MacOS/CanYouSeeMyScreen"
cp Sources/Coast/Assets/* "$contents/Resources/"

# Settings and empty Recordings each use a JPEG after a missing PNG.
for state in general empty; do
  "$bin/CanYouSeeMyScreen" --app-gallery "$work/source" --state "$state"
done

# SwiftPM embeds the absolute build path. Leaving it in place masks the crash.
mv "$work/build" "$work/offline"
for state in general empty; do
  "$contents/MacOS/CanYouSeeMyScreen" --app-gallery "$work/packaged" --state "$state"
  cmp "$work/source/$state-native.png" "$work/packaged/$state-native.png"
  echo "$state matches the SwiftPM render"
done
