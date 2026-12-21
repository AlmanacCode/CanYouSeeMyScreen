# App windows

Chrome on the left and Swift on the right. Open a sheet at full size to see both 2× renders. The [pixel report](differences.md) uses the PNGs before JPEG compression.

| Area | Pairs |
|---|---|
| Tray | [Recent](tray.jpg), [empty](few.jpg), [permission off](lost.jpg), [menu icon](nonotch.jpg), [recording icon](active.jpg) |
| Recordings | [Newest](library.jpg), [Largest](largest.jpg), [Select](selection.jpg), [player](player.jpg), [empty](empty.jpg) |
| Settings | [General](general.jpg), [shortcut capture](rebind.jpg), [Recording](recording.jpg), [Agents](connections.jpg), [Storage](storage.jpg), [delete all](delete.jpg) |
| Drawing | [Twilight blue](drawing0.jpg), [Teal](drawing1.jpg), [Sage](drawing2.jpg), [Honey](drawing3.jpg), [Terracotta](drawing4.jpg), [Red](drawing5.jpg), [Rose](drawing6.jpg), [Lilac](drawing7.jpg) |
| Motion | [Open](motion-open.jpg), [close](motion-close.jpg), [player](motion-play.jpg), [section](motion-section.jpg), [ink](motion-ink.jpg), [delete](motion-delete.jpg) |

[Shortcut conflict](conflict.jpg) is a native-only example. The prototype shows the conflict in Setup. The app shows the matching action in General. Setup owns the initial microphone refusal and reopen screens.

## Rebuild

Run from the repository root with Chrome and the same Python packages as the setup sheets.

```sh
swift build
uv run --no-project --with playwright python design/native/app/reference.py
uv run --no-project --with playwright python design/native/app/motion.py
.build/debug/CanYouSeeMyScreen --app-gallery design/native/app
uv run --no-project --with numpy --with pillow python design/native/app/sheets.py
```

The gallery uses sample dates, sizes, connection states and artwork from the prototype. It renders the same drawing methods used by AppKit. The title-bar lights are simulated offscreen. The gallery player uses the shared transport with a sample waveform. Its recording tile is a browser-exported illustration. The app itself reads the movie and audio.

Motion sheets sample five normalized times in order from top to bottom. The browser script pauses the animations belonging to each element. The section changed immediately in Chrome. The Swift tray is composited over the same static desktop for motion review. The sheets cannot measure frame drops. The two tiny menu samples include different backgrounds and the active Swift icon intentionally has a black backing. The absolute RGB differences include those pixels.
