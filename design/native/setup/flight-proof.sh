#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/../../.."
bin=$(swift build --show-bin-path)
swiftc -parse-as-library -swift-version 6 -target arm64-apple-macosx15 -I "$bin/Modules" \
  "$bin"/{Coast,Motion}.build/*.swift.o design/native/setup/FlightProof.swift -o "$bin/FlightProof"
"$bin/FlightProof"
