#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."
scripts/check-imports.py
frameworks="$(xcode-select -p)/Library/Developer/Frameworks"
if [[ -d "$frameworks/Testing.framework" ]]; then
  swift test --disable-xctest -Xswiftc "-F$frameworks" -Xlinker -rpath -Xlinker "$frameworks"
else
  swift test
fi
