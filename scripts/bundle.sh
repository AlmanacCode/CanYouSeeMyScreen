#!/bin/zsh
set -euo pipefail
zmodload zsh/datetime
cd "${0:A:h}/.."
ROOT=$PWD
IDENTITY=${CYSMS_SIGN_IDENTITY:-}
if [[ -z $IDENTITY || $IDENTITY == - ]] || ! security find-identity -v -p codesigning | awk -v id="$IDENTITY" '$2 == id && /Developer ID Application:/ {found=1} END {exit !found}'; then
  print -u2 "Set CYSMS_SIGN_IDENTITY to a valid Developer ID Application SHA-1."
  exit 64
fi
APP="$ROOT/.build/bundle/Can You See My Screen Dev.app"
t0=$EPOCHREALTIME
swift build -c release >&2
BIN=$(swift build -c release --show-bin-path)
t1=$EPOCHREALTIME
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Helpers" "$APP/Contents/Resources"
cp scripts/Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
cp "$BIN/CanYouSeeMyScreen" "$APP/Contents/MacOS/"
cp "$BIN/cysms" "$APP/Contents/Helpers/"

# App icon: .icns from the PNGs in design/logo with iconutil (no actool, no asset catalog).
ICONSET=$ROOT/.build/AppIcon.iconset; rm -rf "$ICONSET"; mkdir -p "$ICONSET"
L=$ROOT/design/logo
for s in 16 32 128 256 512; do
  cp "$L/app-icon-$s.png" "$ICONSET/icon_${s}x${s}.png"
  d=$((s*2)); cp "$L/app-icon-$d.png" "$ICONSET/icon_${s}x${s}@2x.png" 2>/dev/null \
    || sips -z $d $d "$L/app-icon-1024.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

cp Sources/Coast/Assets/* "$APP/Contents/Resources/"
codesign --force --options runtime --timestamp --identifier dev.almanac.cysms.dev.cli --sign "$IDENTITY" "$APP/Contents/Helpers/cysms"
codesign --force --options runtime --timestamp --entitlements scripts/App.entitlements --sign "$IDENTITY" "$APP"
codesign --verify --deep --strict "$APP"
mkdir -p "$HOME/Applications"
DEST="$HOME/Applications/${APP:t}"
ditto "$APP" "$DEST"
codesign --verify --deep --strict "$DEST"
t2=$EPOCHREALTIME
printf 'build %.2fs, bundle+sign+install %.2fs\n' $((t1-t0)) $((t2-t1)) >&2
