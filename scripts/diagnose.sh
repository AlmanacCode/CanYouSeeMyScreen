#!/bin/zsh
# Local, read-only. Only this app's recording lifecycle and input diagnostics.
set -euo pipefail
interval=${1:-10m}
if (( $# > 1 )) || [[ $interval != <1-60>m && $interval != <1-24>h ]]; then
    print -u2 'Usage: scripts/diagnose.sh [1m..60m | 1h..24h]'
    exit 64
fi
/usr/bin/log show --style compact --last "$interval" --predicate \
    'process == "CanYouSeeMyScreen" AND subsystem == "dev.almanac.cysms" AND category IN {"shortcut","input","ink","take","wispr","paste"}'
