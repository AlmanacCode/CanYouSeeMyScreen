# First integrated development build

Tested on this Mac with Swift 6.0.2 and the macOS 15.1 SDK, 2026-12-20.
No physical keyboard or signed-app capture claims follow from these checks.

## Reproduce

Run from the repository root.

```sh
swift build
scripts/test.sh
CYSMS_SIGN_IDENTITY="$(security find-identity -v -p codesigning | awk '/Developer ID Application:/{print $2;exit}')" scripts/bundle.sh
app="$HOME/Applications/Can You See My Screen Dev.app"
codesign --verify --deep --strict "$app"
open -n -W "$app" --args --demo
scripts/status.sh
open "$app"
"$app/Contents/Helpers/cysms"
```

The initial release build plus bin path lookup took 39.25 seconds. The final
incremental build took 4.19 seconds and bundling, signing and copying took
0.49 seconds by the script's wall clock. Both builds were warning-free.
The installed bundle used 2.0 MiB by du -sh. Strict signature verification
passed. With the identity set to a dash the script refused to build.
The four Swift Testing cases passed.

## Signed bundle

LaunchServices demo stdout reported accessory=true and locked, copied and
idle. Metal reported 70 pill and 177 ink presentations with nonzero timestamps.
The first pill presentation was 29.4 ms after triggering the demo. This tests
drawing with simulated levels and a generated trail. It does not measure
a keyboard or microphone. Normal launch left one 400 by 260 indicator window
on the external display under the pointer. System permission windows were
present. The status command reported Accessibility and screen missing,
microphone and speech not requested. The latter requests run in sequence
after the preceding system dialogs. No permission was granted by the test.

## Terminal only

A temporary Swift harness linked the debug modules and app coordinator,
substituted a unique pasteboard and a temporary library, and created a white
test window. It installed the active tap and posted Quartz modifier changes
63 then 59 with a 170 ms lead, a 300-point drag, Space, release and a second
chord. It posted another chord with a left arrow, then a normal hold.
The first take returned 99 pointer samples, two mouse edges, one stroke and
six key events. Cancellation left one folder. The final hold added a folder
with suffix -2. The private pasteboard string matched the empty speech
line, exact attachment sentence and tilde path. The temporary root tests
the string format only. No user clipboard write was required.

The last posted chord to first positive Metal presentation took 29.35 ms.
The second chord to pasteboard completion took 26.62 ms. Normal release
to completion took 20.23 ms. Timing used CACurrentMediaTime just before
posting and at the coordinator's copied callback or Metal presentedTime.
These are single samples without speech. Earlier posted starts took
72.47 ms and 47.63 ms during development. No hardware latency claim.

FFmpeg decoded both movies without errors. ffprobe showed 1920 by 1080
H.264 with sRGB transfer and AAC. Video started at zero, with 41 and 29
frames over 1.70 and 1.10 seconds. Audio began at 13.65 and 0.71 ms.
A 400 by 60 center crop had zero pixels near the drawing colour at zero,
93 at 0.9 seconds and 265 at 1.1 seconds (sum of channel errors under 40).
This verifies ink inclusion, not frame-zero content under a transient change.

The bundled CLI listed the library in 6.59 ms median over 20 timed launches
after one warmup using Python's monotonic clock and subprocess.check_output.
On a temporary copy with synthetic words it printed Look here, 0.200–0.400
Look, 0.500–0.900 here and the captured event JSON. Speech permission was
unavailable, so live word recognition and finalization latency remain open.

## Integration choices

The recording writer renames the whole hidden directory to publish movie
and JSON together. Capture accepts a destination URL. The app maps tap
events and sampled positions to the recording types. Motion imports Coast
for tokens and geometry. Apple Speech prepares the recognizer before the
chord and starts a request per capture, so there is no idle dictation task.
The setup module reserves its target only. The CLI remains in the bundle.
The original spike measurement scripts and frame sheets are historical.
Their retired source trees are available in repository history.
