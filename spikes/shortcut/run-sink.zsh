#!/bin/zsh
# Run from spikes/shortcut after swift build. The temporary app owns the scratch field.
set -eu
bin="$PWD/.build/debug/shortcut-demo"
base=$(mktemp -d)
app="$base/Shortcut Probe.app"
mkdir -p "$app/Contents/MacOS"
cp "$bin" "$app/Contents/MacOS/shortcut-demo"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>org.shortcutspike.probe</string>
<key>CFBundleName</key><string>Shortcut Probe</string>
<key>CFBundleExecutable</key><string>shortcut-demo</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
PLIST
codesign --force --sign - "$app" >/dev/null 2>&1
open -W -n -a "$app" --stdout "$base/sink.log" --stderr "$base/sink.log" --args sink "${1:-wait}" "${4:-}" &
app_job=$!
for attempt in {1..30}; do
  if rg -q 'sink ready' "$base/sink.log" 2>/dev/null; then break; fi
  sleep .15
done
if rg -q 'sink ready' "$base/sink.log" && [[ "${1:-wait}" != url ]]; then
  "$bin" ${=2} > "$base/watch.log" 2>&1 &
  probe_job=$!
  sleep .25
  variant="${3:-lock}"
  "$bin" ${=variant} > "$base/post.log" 2>&1
  if [[ "${2}" == *stall* ]]; then
    sleep 1.1
    "$bin" hold >> "$base/post.log" 2>&1
  fi
  wait "$probe_job"
fi
wait "$app_job"
for part in sink post watch; do
  if [[ -f "$base/$part.log" ]]; then
    printf '\n%s\n' "$part"
    cat "$base/$part.log"
  fi
done
