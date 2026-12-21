# Native tray, Recordings and Settings

[State and motion sheets](../../design/native/app/README.md) · [Pixel report](../../design/native/app/differences.md)

## Verified locally

- Swift 6 built without warnings. The test suite includes a swap of a listed folder for a symbolic link, attempts to delete the root and a sibling, 500 synthetic folders published by Recording.Writer, a defaults round trip and a simulated live → finishing → copied transition. All 18 tests passed. The final 500-folder run took 130 ms for metadata on this machine. It included zero-byte movies. The check demonstrates independence from video decoding.
- The dev bundle passed codesign --verify --deep --strict. The signed dev app ran twice via Launch Services with a two-second synthetic silent movie. The check opened and closed the real tray four times per launch, visited the five settings panels and Recordings, started the shared player muted, then stopped it. The tray display link was nil after closing. Initial AppKit submission took 14.63 and 9.20 ms. Six warm submissions took 2.96, 3.67, 3.00, 2.31, 2.68 and 2.94 ms. This measures through displayIfNeeded and CATransaction.flush. Physical display time remains unknown.
- The first check invoked the hit targets for Dock, resolution, frame rate, retention and sort. It supplied a missing microphone and control + option directly to an isolated preferences suite. The recorder received 720p, 60 fps and default input. The second process read back all six persisted fields and removed the suite. Both launches read Rose and Apple through argument overrides. Those two overrides do not prove persistence. The checks bypass physical clicks and do not install a keyboard tap.
- Chrome exercised the prototype with the local Playwright harness. The scored pictures compare full frames. Native state has real OS window controls, whereas the offscreen captures use drawn lights. Agent switches in the gallery are illustrative only.

## Reproduce the window check

With the signed dev bundle installed, run twice from the terminal. The second launch verifies and clears the test preferences. The synthetic movie must be somewhere the app can already read. A fixture under Desktop stalled in the file copy on this Mac. Sampling the process showed clonefileat. The test used a newly generated color pattern in temporary storage. It needs no desktop or recording access.

```sh
work=$(mktemp -d)
ffmpeg -loglevel error -f lavfi -i testsrc2=size=1280x720:rate=15 -t 2 -c:v h264_videotoolbox "$work/check.mp4"
for run in 1 2; do
  open -n -W --stdout "$work/run-$run" "$HOME/Applications/Can You See My Screen Dev.app" \
    --args --check-windows "$work/check.mp4" -drawingColor 6 -transcriptionEngine apple-local
  cat "$work/run-$run"
done
```

## Code review map

Verified by reading the diff. All other implementation lives under App/Tray, App/Recordings, App/Settings and Coast/AppCanvas.swift. No Coordinator changes.

| File and lines | Change |
|---|---|
| App/main.swift 41 | Retain the window owner. |
| 48–51 | Dispatch the signed window check before setup. |
| 56 | Install after setup returns its shortcut. |
| 78–79 | Install for returning users and expose repair if a grant is missing. |
| 145, 148–151 | Route the gallery flag and report an invalid output folder. |
| App/Indicator.swift 32–35 | Add two callbacks, the status window for event filtering and a read-only Copied check. |
| 36–39 | Apply the current paint to all displays and refresh the status item. |
| 40–44 | Cache the resting icon and draw the backed recording icon while recording or locked. |
| 59 | Set the proper icon on mount. |
| 67 | Send idle menu clicks to the tray. |
| 116–117 | Refresh the icon and notify the window owner on mode changes. |
| Capture/Movie.swift 7–22 | Define typed HD and full HD sizes, 15/30/60 fps, device ID, H.264 and 8 Mbps. Defaults remain 1920×1080 at 30 fps. |
| 53, 65 | Use the settings codec and bit rate. |
| Capture/Recorder.swift 8–9 | Keep the settings getter, restrict mutation and track newer requests. |
| 24–33 | Return for unchanged settings. Defer while busy or active and allow a later request to supersede an earlier one. |
| 34–40 | Store on cold launch or reconfigure the prepared stream. |
| 41–46 | Cancel microphone warming and prepare the new input only when it changes. |
| 47–52 | Restore the old value, invalidate the stream and propagate failure. |
| 62 | Pass the selected device into initial preparation. The start method is unchanged. |
| Capture/Samples.swift 112 | Accept an optional device ID. |
| 116–120 | Resolve the selected device or system default. Skip the swap when unchanged. |
| 123–129 | Change the session input in a configuration transaction and restore the old input on rejection. |
| 134 | Add the audio output just once. |

## Limits and open checks

- The signed status command reported missing Accessibility and Screen Recording. Microphone and Speech were unrequested. No live recording, chord-to-first-frame comparison, hardware hot unplug, permission repair, actual shortcut conflict, Space lock or indicator test took place. No permission was granted. The signed check did not register login, invoke Finder, change the personal clipboard, or delete personal recordings.
- The shared player has waveform controls. Chrome has a plain progress bar. Blur, thumbnail rounding, date typography, navigation icons, player motion, the permission pill and the menu background differ. The requested black recording backing differs intentionally. The native single and batch delete confirmations have no complete interactive counterpart in the prototype. Delete all uses the prototype inline confirmation. The shortcut module requires two modifiers even with a letter, so Option-S is unavailable.
- The agent installer is empty. Available agents call the same setup service and report that connection is unavailable. Storage uses the fixed Movies folder. Retention runs on refresh. Deletion rechecks identity and contents and uses Finder Trash. A folder with extra files is left alone.
- Warm submission, offscreen sheets and a simulated recording lifecycle do not qualify real frame pacing, accessibility navigation, a restart at login or capture performance. The view uses custom hit regions. A full keyboard and VoiceOver pass is still needed.
