# App windows

[Current native Settings](settings.jpg) shows automatic paste on and off, 720p, and the shortcut states. Rebuild with the [lesson sheets](../setup/README.md).

## Historical prototype comparisons

Chrome on the left and Swift on the right. Open a sheet at full size to see both 2× renders. The [pixel report](differences.md) uses the PNGs before JPEG compression.

| Area | Pairs |
|---|---|
| Tray | [Recent](tray.jpg), [empty](few.jpg), [permission off](lost.jpg), [menu icon](nonotch.jpg), [recording icon](active.jpg) |
| Recordings | [Newest](library.jpg), [Largest](largest.jpg), [Select](selection.jpg), [player](player.jpg), [empty](empty.jpg) |
| Settings | [General](general.jpg), [shortcut capture](rebind.jpg), [Recording](recording.jpg), [Agents](connections.jpg), [Storage](storage.jpg), [delete all](delete.jpg) |
| Drawing | [Twilight blue](drawing0.jpg), [Teal](drawing1.jpg), [Sage](drawing2.jpg), [Honey](drawing3.jpg), [Terracotta](drawing4.jpg), [Red](drawing5.jpg), [Rose](drawing6.jpg), [Lilac](drawing7.jpg) |
| Motion | [Open](motion-open.jpg), [close](motion-close.jpg), [player](motion-play.jpg), [section](motion-section.jpg), [ink](motion-ink.jpg), [delete](motion-delete.jpg) |

[Rejected Option-S](rejected.jpg) pairs the prototype’s waiting state with Swift’s inline rejection. The reference permits this chord. Swift requires two modifiers. The gallery sends Option-S down and up, verifies that capture remains open, then sends Escape and checks the original chord.

[Shortcut conflict](conflict.jpg) is a native-only example with Lens enabled. The prototype shows the conflict in Setup. The app shows the matching action in General. Setup owns the initial microphone refusal and reopen screens.

## Rebuild

Run from the repository root with Chrome and the same Python packages as the setup sheets.

```sh
swift build
uv run --no-project --with playwright python design/native/app/reference.py
uv run --no-project --with playwright python design/native/app/motion.py
.build/debug/CanYouSeeMyScreen --app-gallery design/native/app
uv run --no-project --with numpy --with pillow python design/native/app/sheets.py
```

The gallery uses sample dates, sizes, connection states and artwork from the prototype. It renders the same drawing methods used by AppKit. The title-bar lights are simulated offscreen. The gallery uses the shared plain transport paused at five seconds of twelve. The prototype paints a fixed 38% bar for that time. Swift displays the actual fraction. Its recording tile is a browser-exported illustration. The app itself reads the movie and audio.

Motion sheets sample five normalized times in order from top to bottom. The browser script pauses the animations belonging to each element. The section changed immediately in Chrome. The Swift tray and menu icons are composited over the matching Chrome desktop with the reference controls hidden. The sheets cannot measure frame drops. Swift uses the native template image and adds the requested black backing when recording. The absolute RGB differences include those pixels.


## Five-frame review

- Open and close use the same 280 ms width and height curve. The tray content slides in after 60 ms and appears after 100 ms. It disappears immediately on close. The native closed shape uses the screen’s cutout. The captured cutout is slightly shallower than Chrome’s, and AppKit’s window shadow is absent from offscreen images.
- Play scales one sheet over the list. A 220 ms reveal and a 300 ms scale share a start time. The underlying browser blur and Quartz shadow still differ at the sheet edges.
- Changing sections and showing the storage confirmation are immediate in both sets of frames.
- The ink sample traces, fades and returns over 1.45 seconds. Curve rasterization and the selected check mark differ.
