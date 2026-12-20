#!/bin/zsh
# Build SpeechSpike as an .app and run it through LaunchServices (`open`) so the
# app itself, not the terminal, is the process macOS asks about for permission.
#   CYSMS_SIGN_IDENTITY=<sha1> scripts/run.sh [--fast] [--context a,b] audio/*.wav
set -euo pipefail
cd "${0:A:h}/.."
swift build -c release >&2
APP=.build/SpeechSpike.app
rm -rf $APP; mkdir -p $APP/Contents/MacOS
cp Support/Info.plist $APP/Contents/
cp .build/release/SpeechSpike $APP/Contents/MacOS/
[[ -n ${CYSMS_SIGN_IDENTITY:-} ]] || print -u2 "warning: signing ad hoc. macOS will ask for Speech Recognition again, and the earlier grant stops matching. Set CYSMS_SIGN_IDENTITY."
codesign --force --options runtime --sign "${CYSMS_SIGN_IDENTITY:--}" $APP 2>/dev/null
args=(); for a in "$@"; do [[ -f $a ]] && args+=("${a:A}") || args+=("$a"); done
OUT=$(mktemp); : > $OUT
open -W -n --stdout $OUT --stderr $OUT $APP --args "${args[@]}"
cat $OUT; rm -f $OUT
