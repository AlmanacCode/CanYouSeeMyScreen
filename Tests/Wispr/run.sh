#!/bin/zsh
set -eu
cd "${0:A:h}/../.."
# Require an explicitly authorized local end time, including the date.
: "${CYSMS_LIVE_UNTIL:?Set the authorized local deadline as YYYYMMDDHHMM}"
deadline=$(date -j -f '%Y%m%d%H%M%S' "${CYSMS_LIVE_UNTIL}00" +%s)
swiftc -swift-version 6 -parse-as-library Tests/Wispr/Probe.swift -o .build/wispr-check
for scenario in "$@"; do
    case $scenario in
        silentFirst|spokenFirst|slipOnly|slip|slip300|slip600|slip1000|slip1500|local|fn|control|silent|locked|cancel|pair|off|apple) ;;
        *) exit 64 ;;
    esac
    while ! mkdir /tmp/cysms-live.lock 2>/dev/null; do sleep 1; done
    trap 'rmdir /tmp/cysms-live.lock' EXIT
    # Leave time for the longest scenario and normal-dictation check.
    (( $(date +%s) + 90 < deadline )) || exit 1
    .build/wispr-check "$scenario"
    rmdir /tmp/cysms-live.lock
    trap - EXIT
    sleep 6
done
