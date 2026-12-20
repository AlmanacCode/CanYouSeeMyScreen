#!/bin/zsh
# TCC (the privacy database behind Screen Recording, Microphone, Input Monitoring,
# Accessibility) stores the app's designated requirement (csreq) when the user
# grants access, and checks the running app against it later. This script does
# the same check by hand: record build 1's requirement, change the code,
# rebuild, and ask codesign whether build 2 still satisfies build 1's requirement.
#   CYSMS_ADHOC=1 scripts/requirement-survives-rebuild.sh   # ad hoc
#   CYSMS_SIGN_IDENTITY=<sha1> scripts/requirement-survives-rebuild.sh
set -uo pipefail
cd "${0:A:h}/.."
APP=.build/bundle/CanYouSeeMyScreen.app
MARK=Sources/CanYouSeeMyScreen/RebuildMarker.swift
echo 'let rebuildMarker = "1"' > $MARK
scripts/bundle.sh >/dev/null 2>&1
REQ1=$(codesign -d -r- $APP 2>&1 | sed -n -E 's/^(# )?designated => //p')
echo 'let rebuildMarker = "2"' > $MARK            # a real code change
scripts/bundle.sh >/dev/null 2>&1
echo 'let rebuildMarker = "0"' > $MARK
echo "build 1 requirement: ${REQ1:0:60}…"
if codesign --verify -R="$REQ1" $APP 2>/dev/null; then
  echo "rebuilt app SATISFIES the first build's requirement -> grants survive"
else
  echo "rebuilt app FAILS the first build's requirement -> grants are lost"
fi
case $REQ1 in cdhash*) echo "requirement kind: cdhash (ad hoc)";; *) echo "requirement kind: identifier + certificate";; esac
