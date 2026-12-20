#!/bin/zsh
# Compare with whisper.cpp (Homebrew `whisper-cpp`, Metal). Models are not
# committed; download ggml-base.en.bin and ggml-small.en.bin from
# huggingface.co/ggerganov/whisper.cpp into $CYSMS_WHISPER_MODELS.
#   CYSMS_WHISPER_MODELS=~/path scripts/whisper.sh [--prompt "words"] audio/*.wav
# Each run is a fresh process, so the time includes loading the model.
set -euo pipefail
zmodload zsh/datetime
typeset -a popt; [[ ${1:-} == --prompt ]] && { popt=(--prompt "$2"); shift 2; }
for m in base.en small.en; do
  model=$CYSMS_WHISPER_MODELS/ggml-$m.bin
  whisper-cli -m $model -f "$1" -nt -np >/dev/null 2>&1   # warm the Metal shader cache
  for f in "$@"; do
    t0=$EPOCHREALTIME
    text=$(whisper-cli -m $model -f $f -nt -np ${popt[@]} 2>/dev/null | tr -s ' \n' ' ')
    printf '%-9s %-22s %5.0f ms %s\n' $m ${f:t} $(( (EPOCHREALTIME-t0)*1000 )) "$text"
  done
done
