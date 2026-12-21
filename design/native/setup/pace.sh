#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/../../.."
app="$HOME/Applications/Can You See My Screen Dev.app"
codesign --verify --strict "$app"
for run in {1..20}; do
 "$app/Contents/MacOS/CanYouSeeMyScreen" --setup --measure-setup --pace | awk -v n="$run" '/^present /{print n,$0}'
done
