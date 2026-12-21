#!/bin/zsh
set -eu
setopt extendedglob
cd "${0:A:h}/../.."
extra=()
if [[ ${1:-} == integration ]]; then
    for target in Transcription Recording Shortcut Capture Motion; do swift build --target $target; done
    extra=(-DINTEGRATION Tests/Wispr/Integration.swift Sources/App/{Coordinator,Gesture,Indicator,Trace}.swift .build/debug/{Capture,Coast,Motion}.build/*.swift.o)
else
    for target in Transcription Recording Shortcut; do swift build --target $target; done
fi
swiftc -swift-version 6 -parse-as-library -I .build/debug/Modules Tests/Wispr/*.swift~Tests/Wispr/Integration.swift \
    Sources/App/{Dictation,RecordingPaste}.swift "${extra[@]}" .build/debug/{Recording,Transcription,Shortcut}.build/*.swift.o \
    -o .build/debug/wispr-check
.build/debug/wispr-check "$@"
