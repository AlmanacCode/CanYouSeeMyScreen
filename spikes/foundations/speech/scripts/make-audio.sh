#!/bin/zsh
# Make the test audio with macOS text to speech (16 kHz mono 16-bit WAV).
set -euo pipefail
cd "${0:A:h}/../audio"
typeset -A lines
lines=(
  padding    "Make the padding on this div sixteen pixels."
  useeffect  "The useEffect hook re-renders every time the state changes."
  screen     "Can you see my screen? This button should be bigger, and move the sidebar to the left."
  npm        "Run npm install, then open package dot json and bump the version to two point one."
  long       "When I click save, the modal flashes and the toast says undefined. Check the onSubmit handler in settings form dot tsx. I think the async call is not awaited, so the state is stale when the component re-renders. Also the API returns a four oh four for the user endpoint."
)
for voice in "Samantha" "Daniel"; do
  for key in ${(k)lines}; do
    say -v "$voice" --file-format=WAVE --data-format=LEI16@16000 -o "${voice:l}-$key.wav" "${lines[$key]}"
  done
done
printf '%s\t%s\n' ${(kv)lines} > reference.tsv
ls
