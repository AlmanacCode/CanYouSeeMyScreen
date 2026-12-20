#!/bin/zsh
# Build, bundle and sign the spike app with SwiftPM and system tools only.
#   CYSMS_SIGN_IDENTITY=<sha1> scripts/bundle.sh   # the Developer ID identity
#   CYSMS_ADHOC=1 scripts/bundle.sh                # ad hoc: every rebuild loses permission grants
# Never write the identity's name or team into a file; pass it in the environment.
set -euo pipefail
zmodload zsh/datetime
cd "${0:A:h}/.."
ROOT=$PWD
REPO=$(git -C "$ROOT" rev-parse --show-toplevel)
if [[ -z ${CYSMS_SIGN_IDENTITY:-} && -z ${CYSMS_ADHOC:-} ]]; then
  print -u2 "Set CYSMS_SIGN_IDENTITY (security find-identity -v -p codesigning)."
  print -u2 "Ad hoc builds lose every permission grant on rebuild; set CYSMS_ADHOC=1 to accept that."
  exit 64
fi
IDENTITY=${CYSMS_SIGN_IDENTITY:--}
ARCHS=${CYSMS_ARCHS:-arm64}
APP=$ROOT/.build/bundle/CanYouSeeMyScreen.app

t0=$EPOCHREALTIME
arch_flags=(); for a in ${(s: :)ARCHS}; do arch_flags+=(--arch $a); done
swift build -c release ${arch_flags[@]} >&2
BIN=$(swift build -c release ${arch_flags[@]} --show-bin-path)
t1=$EPOCHREALTIME

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Helpers" "$APP/Contents/Resources/Fonts"
cp Support/Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
cp "$BIN/CanYouSeeMyScreen" "$APP/Contents/MacOS/"
cp "$BIN/cysms" "$APP/Contents/Helpers/"

# App icon: .icns from the PNGs in design/logo with iconutil (no actool, no asset catalog).
ICONSET=$ROOT/.build/AppIcon.iconset; rm -rf "$ICONSET"; mkdir -p "$ICONSET"
L=$REPO/design/logo
for s in 16 32 128 256 512; do
  cp "$L/app-icon-$s.png" "$ICONSET/icon_${s}x${s}.png"
  d=$((s*2)); cp "$L/app-icon-$d.png" "$ICONSET/icon_${s}x${s}@2x.png" 2>/dev/null \
    || sips -z $d $d "$L/app-icon-1024.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

# Fonts (SIL OFL 1.1). The real repo commits them with OFL.txt; the spike fetches once.
FONTS=$ROOT/.build/fonts; mkdir -p "$FONTS"
[[ -f $FONTS/HostGrotesk.ttf ]] || curl -fsSL -o "$FONTS/HostGrotesk.ttf" 'https://github.com/google/fonts/raw/main/ofl/hostgrotesk/HostGrotesk%5Bwght%5D.ttf'
[[ -f $FONTS/OFL.txt ]] || curl -fsSL -o "$FONTS/OFL.txt" https://github.com/google/fonts/raw/main/ofl/hostgrotesk/OFL.txt
cp "$FONTS/HostGrotesk.ttf" "$FONTS/OFL.txt" "$APP/Contents/Resources/Fonts/"

# Sign inside-out: the nested CLI first, then the app. Hardened runtime on both.
ts=(--timestamp); [[ $IDENTITY == - ]] && ts=(--timestamp=none)
codesign --force --options runtime ${ts[@]} --identifier dev.almanac.cysms --sign "$IDENTITY" "$APP/Contents/Helpers/cysms"
codesign --force --options runtime ${ts[@]} --entitlements Support/App.entitlements --sign "$IDENTITY" "$APP"
codesign --verify --deep --strict --verbose=1 "$APP" >&2
t2=$EPOCHREALTIME
printf 'build %.2fs, bundle+sign %.2fs\n' $((t1-t0)) $((t2-t1)) >&2
echo "$APP"
