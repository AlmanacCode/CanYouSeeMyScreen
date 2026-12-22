#!/bin/zsh
set -eu
cd "${0:A:h}/../.."
# Require an explicitly authorized local end time, including the date.
: "${CYSMS_LIVE_UNTIL:?Set the authorized local deadline as YYYYMMDDHHMM}"
deadline=$(date -j -f '%Y%m%d%H%M%S' "${CYSMS_LIVE_UNTIL}00" +%s)
(( $# > 0 )) || exit 64
mkdir -p .build
swiftc -swift-version 6 -parse-as-library Tests/Wispr/Probe.swift -o .build/wispr-check
for scenario in "$@"; do
    case $scenario in
        displays|list|mouse|typing|switch|writing|clickStop|draft|edit|selection|delayed|handsfree|silentFirst|spokenFirst|slipOnly|slip|slip300|slip600|slip1000|slip1500|local|fn|control|silent|locked|cancel|pair|off|apple) ;;
        *) exit 64 ;;
    esac
    mkdir /tmp/cysms-live.lock || exit 1
    trap 'rmdir /tmp/cysms-live.lock' EXIT
    # Leave time for the longest scenario and normal-dictation check.
    (( $(date +%s) + 90 < deadline )) || exit 1
    .build/wispr-check "$scenario"
    rmdir /tmp/cysms-live.lock
    trap - EXIT
    if [[ $scenario != ${@[-1]} ]]; then sleep 6; fi
done
