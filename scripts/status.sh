#!/bin/zsh
# Direct execution from a trusted terminal can report the terminal's grants.
set -euo pipefail
out=$(mktemp)
trap 'rm -f "$out"' EXIT
open -g -n --stdout "$out" "$HOME/Applications/Can You See My Screen Dev.app" --args --status
for attempt in {1..100}; do
  if grep -q "^Speech Recognition:" "$out"; then cat "$out"; exit 0; fi
  sleep 0.05
done
print -u2 "The app did not return a permission report."
exit 1
