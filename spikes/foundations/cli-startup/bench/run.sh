#!/bin/zsh
# Build the variants and time 3 interleaved rounds of 300 launches each.
set -euo pipefail
cd "${0:A:h}/.."
swift build -c release >/dev/null
cc -O2 -o bench/spawnbench bench/spawnbench.c
B=.build/release
cmds=("/usr/bin/true" "$B/cli-bare version" "$B/cli-foundation version" "$B/cli-foundation-json bench/manifest.json" "$B/cli-avfoundation version" "$B/cli-argparser version")
for round in 1 2 3; do
  echo "round $round"
  for c in $cmds; do printf '  %-48s ' "${c#$B/}"; bench/spawnbench 300 ${=c}; done
done
ls -l $B/cli-bare $B/cli-foundation $B/cli-avfoundation $B/cli-argparser | awk '{printf "  %8d bytes  %s\n", $5, $9}'
