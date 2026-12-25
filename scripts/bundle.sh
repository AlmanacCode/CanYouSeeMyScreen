#!/bin/zsh
# Build, bundle, and sign the macOS app and embedded CLI.
#   CYSMS_SIGN_IDENTITY=<sha1> scripts/bundle.sh [--dev|--release] [--install|--no-install]
# Defaults: --dev installs to ~/Applications; --release does not install.
set -euo pipefail
zmodload zsh/datetime
cd "${0:A:h}/.."
ROOT=$PWD

usage() {
  print -u2 "Usage: CYSMS_SIGN_IDENTITY=<sha1> scripts/bundle.sh [--dev|--release] [--install|--no-install]"
}

FLAVOUR=dev
INSTALL=""
for arg in "$@"; do
  case "$arg" in
    --dev) FLAVOUR=dev ;;
    --release) FLAVOUR=release ;;
    --install) INSTALL=1 ;;
    --no-install) INSTALL=0 ;;
    -h|--help) usage; exit 0 ;;
    *) print -u2 "Unknown option: $arg"; usage; exit 64 ;;
  esac
done

if [[ $FLAVOUR == release ]]; then
  APP_NAME="Can You See My Screen"
  BUNDLE_ID="dev.almanac.cysms"
  [[ -z $INSTALL ]] && INSTALL=0
else
  APP_NAME="Can You See My Screen Dev"
  BUNDLE_ID="dev.almanac.cysms.dev"
  [[ -z $INSTALL ]] && INSTALL=1
fi
CLI_ID="${BUNDLE_ID}.cli"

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
BUILD_NUMBER=$(awk -F= '$1 == "build" { print $2; exit }' "$ROOT/VERSION")
if [[ ! $SHORT_VERSION =~ '^[0-9]+\.[0-9]+\.[0-9]+$' || ! $BUILD_NUMBER =~ '^[0-9]+$' ]]; then
  print -u2 "Invalid VERSION file: expected version=X.Y.Z and build=N."
  exit 65
fi

APP="$ROOT/.build/bundle/${APP_NAME}.app"
t0=$EPOCHREALTIME
swift build -c release >&2
BIN=$(swift build -c release --show-bin-path)
t1=$EPOCHREALTIME

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Helpers" "$APP/Contents/Frameworks" "$APP/Contents/Resources/Licenses"
cp scripts/Info.plist "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy \
  -c "Set :CFBundleIdentifier $BUNDLE_ID" \
  -c "Set :CFBundleName $APP_NAME" \
  -c "Set :CFBundleDisplayName $APP_NAME" \
  -c "Set :CFBundleShortVersionString $SHORT_VERSION" \
  -c "Set :CFBundleVersion $BUILD_NUMBER" \
  "$APP/Contents/Info.plist" >/dev/null
# Only a release follows the update feed. A Dev build would otherwise be replaced by one.
if [[ $FLAVOUR == dev ]]; then
  for key in SUFeedURL SUPublicEDKey SUEnableAutomaticChecks; do plutil -remove "$key" "$APP/Contents/Info.plist"; done
fi
plutil -lint "$APP/Contents/Info.plist" >/dev/null

printf 'APPL????' > "$APP/Contents/PkgInfo"
cp "$BIN/CanYouSeeMyScreen" "$APP/Contents/MacOS/"
cp "$BIN/see" "$APP/Contents/Helpers/"
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
ditto "$BIN/Sparkle.framework" "$SPARKLE"
# The XPC services are only for sandboxed apps.
rm -rf "$SPARKLE/XPCServices" "$SPARKLE/Versions/B/XPCServices"
install_name_tool -add_rpath @executable_path/../Frameworks "$APP/Contents/MacOS/CanYouSeeMyScreen" 2>/dev/null

# App icon: .icns from the PNGs in design/logo with iconutil (no actool, no asset catalog).
ICONSET="$ROOT/.build/AppIcon.iconset"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"
L="$ROOT/design/logo"
for s in 16 32 128 256 512; do
  cp "$L/app-icon-$s.png" "$ICONSET/icon_${s}x${s}.png"
  d=$((s * 2))
  cp "$L/app-icon-$d.png" "$ICONSET/icon_${s}x${s}@2x.png" 2>/dev/null \
    || sips -z $d $d "$L/app-icon-1024.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

cp Sources/Coast/Assets/* "$APP/Contents/Resources/"
cp LICENSE THIRD-PARTY-NOTICES.md licenses/* "$APP/Contents/Resources/Licenses/"

# Sign inside-out: Sparkle and the CLI first, then the app bundle, all with hardened runtime and timestamp.
for part in "$SPARKLE/Versions/B/Autoupdate" "$SPARKLE/Versions/B/Updater.app" "$SPARKLE"; do
  codesign --force --options runtime --timestamp --sign "$IDENTITY" "$part"
done
codesign --force --options runtime --timestamp --identifier "$CLI_ID" --sign "$IDENTITY" "$APP/Contents/Helpers/see"
codesign --force --options runtime --timestamp --entitlements scripts/App.entitlements --sign "$IDENTITY" "$APP"
codesign --verify --deep --strict "$APP"

if (( INSTALL )); then
  mkdir -p "$HOME/Applications"
  DEST="$HOME/Applications/${APP:t}"
  STAGE="$HOME/Applications/.${APP:t}.staging.$$"
  rm -rf "$STAGE"
  ditto "$APP" "$STAGE"
  rm -rf "$DEST"
  mv "$STAGE" "$DEST"
  codesign --verify --deep --strict "$DEST"
fi

t2=$EPOCHREALTIME
SUFFIX=""
(( INSTALL )) && SUFFIX="+install"
printf '%s (%s build %s): build %.2fs, bundle+sign%s %.2fs\n' \
  "$FLAVOUR" "$SHORT_VERSION" "$BUILD_NUMBER" $((t1 - t0)) "$SUFFIX" $((t2 - t1)) >&2
print -r -- "$APP"
