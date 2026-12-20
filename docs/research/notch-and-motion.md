# Notch and motion · native Mac spike

**Use the Metal flight, one resident set of windows per display and a separate ink window.** The indicator sampled at 120 Hz on the built-in display. The captured frames sometimes arrived less often. I would keep measuring dropped frames under load before shipping.

[Built-in recording](../../spikes/notch/frames/native.mp4) · [External](../../spikes/notch/frames/external.mp4) · [Ink alone](../../spikes/notch/frames/ink.mp4) · [Swift package](../../spikes/notch/Package.swift)

## Run

From `spikes/notch/` run `swift build -c release` and `.build/release/Notch`. Press Space while setup has focus and move the pointer. Release to copy. Click Done to fly. Click the notch or lighthouse to open the tray. Right-click the lighthouse for Record, Lock, Copy, Drawing colour, Show setup or Quit. During recording a notch click locks, then stops. The tray's Settings opens drawing choices. Recent items and Recordings dispatch sample selections to stdout. The clipboard, thumbnails and transcript are fixtures.

Use `--flat` for no notch, `--reduce` to simulate Reduce Motion, `--lesson` for the lesson replay palette, `--transform` for the alternate flight. Normal recording uses an already authorized microphone, reduces samples to RMS and discards audio. No permission prompt. Without samples, and in the repeatable demo, a sine drives the level. The app should pass the existing recorder level to `Pill.level` and omit the spike's tap.

Tested on macOS 27.2.1 with CLT Swift 6.0.2 and the 15.1 SDK. The build targets macOS 14, using only public APIs available to this SDK. New macOS 27-only symbols and Xcode GPU instruments were unavailable. Both debug and release built. `--check` and `--check --flat --reduce` exercised panel geometry, non-key windows and the Done action. `--meter` received live microphone buffers. No audio was saved.

## Motion

All times are elapsed time. **No springs or dissolves.** Reduce Motion snaps to the destination, disables the dot pulse and flight, and expires the trail without fading.

| Motion | Native behavior |
|---|---|
| [Record](../../spikes/notch/frames/record.png) · [lock](../../spikes/notch/frames/lock.png) · [copy](../../spikes/notch/frames/copy.png) | 280 ms cubic Bézier (0.24, 0.82, 0.27, 1). Add 156 pt to cutout width for recording, 198 pt for lock. Height is at least 38 pt. Twelve layer bars, one timer redraw per second. Dot opacity 1 to 0.45 and scale 1 to 0.86 over 750 ms, ease-in-out, autoreverse. Copied stays 3.2 s. |
| [No notch](../../spikes/notch/frames/drop.png) | Same curve. Start one pill height plus 6 pt above the screen. End 6 pt below the top. Use the status item as the target. |
| [Open](../../spikes/notch/frames/open.png) · [close](../../spikes/notch/frames/close.png) | Same 280 ms curve in each direction. Clip fixed-size contents to the moving outline. Animate from current geometry on reversal. No text layout changes. |
| [Move displays](../../spikes/notch/frames/cross.png) | 0 ms. In one transaction retire the old wings and reveal the same clock and mode on the destination. Retarget the display link. External above, built-in below in the sheet. |
| [Ink](../../spikes/notch/frames/ink.png) | Sample the latest screen point on each display callback. Break after 150 ms. Each round segment holds 280 ms and fades for 660 ms with Bézier (⅓, 0, ⅔, 1). Remove at 960 ms. |
| [Compare all three](../../spikes/notch/frames/flights.png) · [Metal](../../spikes/notch/frames/warp.png) · [Core Animation](../../spikes/notch/frames/transform.png) · [system minimize](../../spikes/notch/frames/minimize.png) | 320 ms, normalized smoothstep p = t²(3−2t). Metal narrows the top first. The transform rotates 19° × sin(πp) at perspective −1/1280, scales to (0.142, 0) and reads as a flat card. Public minimize moved toward the Dock and did not stay minimized in the accessory app. |

[Flight.swift](../../spikes/notch/Sources/Notch/Flight.swift) samples the same snapshot for both custom flights. The full sheet starts exactly where the live content was. Metal's normalized top is its starting y × (1−p)². The bottom is 1−p(0.45+0.55p). At row y, width is 1−0.84 × smoothstep(p+1.15p(1−p)(1−2y)). This keeps the lower edge moving while the top enters the notch. The interactive window occupies just the card until Done. Then it expands upward and ignores clicks.

**Review fixes.** Early sheets showed a black lock, content popping into an empty panel, a partial row detached from the notch and part of the old wing surviving a display change. I tinted the symbols, clipped the rows, switched to one complete sRGB backing image per size change and hid the retired flat pill. Rechecked all sheets. The opening still had a 20.84 ms callback gap. The movement uses elapsed time to recover.

## Windows and capture

[NotchGeometry](../../spikes/notch/Sources/Coast/Coast.swift) uses the gap between both auxiliary top areas at the safe-area height. The 1512 × 982 pt built-in display gave x 663.5 to 848.5 and 32 pt high. Two 1920 × 1080 externals reported zero. Align to the cutout midpoint in global coordinates. The 8 pt shoulders extend into the menu bar. Use opaque black inside, clear outside, no window shadow.

The [panels](../../spikes/notch/Sources/Notch/Pill.swift) use nonactivating, non-key, non-main windows, status-bar level for ink and HUD, status-bar + 1 for the pill. They join all Spaces and applications, including full-screen auxiliary contexts, and ignore cycling. Mouse events pass through. A mouse-down monitor observes only the notch target and dismissal. Only the open tray has a small interactive panel below the cutout. **Dragging also reaches the underlying app.** Move without pressing to draw safely. The spike does not suppress mouse events.

For capture, keep `Surface.ink` and exclude `panel`, `hud`, `hit` and setup by window ID. Excluding the process would lose ink. The proof stream included only the ink ID. Its top 60 rows had zero alpha throughout. The cross-display test forced the destination between two real displays without moving the owner's mouse. No blank pair in the sheet. Physical cursor crossings, physical seam visibility, menu-bar clicks in every Space and exclusive full-screen apps still need human verification.

## Colour

[Paint.swift](../../spikes/notch/Sources/Coast/Paint.swift) is the only native colour source. Line references below point to the [frozen HTML](../../design/prototype/index.html). Right-click the lighthouse to change drawing colour during capture. Existing segments, thumbnails, ring, edge, held keys and replay indicator update in the same transaction. The live dot and wave stay red. Only the miniature replay overrides the indicator.

| Role | Prototype lines and sRGB values | Max channel difference |
|---|---|---|
| Pill, text, recording, Copied | 127, 147–177 · #000, #fff, #FF4B33, #fff | 0 |
| Secondary paints | 154–189 · glow 28%, panel shadow 35%, stop 72%, detail 62%, metadata 60%, row hover 10%, actions 12/20% | 0 |
| Menu and button | 442–444, 591–593 · #BF1F11, #0E2233 at 12%, #19191B, black at 40% | 0 |
| Rest, deck, hot, held, guide, settings | 500–506, 603, 619–621, 658 · #29292C, #FFFFFF14, #fff, drawing, #1A1A1C, #3B3B3F | 0 |
| Key text and borders | Same lines · white, #E0EBF4D9, #18181A, #081827, #FFF3, #FFFFFF57 | 0 |
| Edge, ring, trail, replay | 193, 199, 598, 685, 1261, 1405, 1728 · chosen sRGB, **17% live fill, 18% thumbnail fill** | 0 |

[Colour pairs](../../spikes/notch/frames/colours.png) show Chrome on the left of each square and native on the right. [160 component samples](../../spikes/notch/frames/colours.json) and [19 secondary paints](../../spikes/notch/frames/roles.json) compare flat interior pixels on black. The secondary tests isolate CSS paints from blur and glyph coverage. They do not certify whole-screen identity, system tint, hover behavior or physical panel calibration. Window shadows are intentionally disabled.

| Drawing choice, line 1728 | Chrome and native sRGB | Raw SCK minus Chrome (R,G,B) |
|---|---|---|
| Twilight blue, default | #7099D5 | 0, 0, 0 |
| Teal | #59B4AE | −1, 0, 0 |
| Sage | #8BBA86 | 0, 0, −1 |
| Honey | #E3B45F | −1, 0, 0 |
| Terracotta | #DB926A | +1, 0, −1 |
| Red | #DB6966 | +1, −1, 0 |
| Rose | #D17FA3 | +1, 0, 0 |
| Lilac | #AA94DC | 0, 0, 0 |

Chrome used forced sRGB. NSColor, windows, the pill bitmap and the flight snapshot explicitly use sRGB. CALayer receives tagged CGColors. The Metal loader uses SRGB false deliberately. Its unorm input contains encoded sRGB and its unorm output is tagged sRGB. This avoids a one-sided decode. Interpolation is in encoded space. The panel reports Color LCD. Default display capture bytes differed from web RGB. Requesting sRGB and checking the returned buffer profile gave the table above.

**For the movie comparison**, the stroke is a CAShapeLayer per segment with round caps, no fill, normal source-over blending, width max(3, display width × 0.007) pt, here 10.584 pt. Sample an opaque center pixel before fade. SCK output is premultiplied BGRA. The HUD has a separate 43.2 pt ring with 2.72 pt border and a 3.2 pt edge. Neither is part of the ink-only stream. The saved movie encoder is a separate test in [capture research](capture.md).

## Measurements and reproduction

- **Flight.** Both variants requested 120 Hz. The last capture measured 39 transform callbacks and 40 Metal callbacks, with a largest interval of 8.37 ms across both. SCK delivered 31 and 19 complete samples respectively during the first 320 ms, with gaps up to 16.67 ms. An earlier Metal run had a 20.79 ms callback gap. A smooth sample sheet cannot prove perfect pacing.
- **Ink.** A known point traversed 420 pt in 640 ms. The tip's x coordinate, corrected for cap radius, gave 9.52 ms median and 10.15 ms p95 age at the SCK timestamp across 57 frames. Building the path cost 0.029/0.059 ms median/p95 across 77 callbacks. This measures synthetic point to capture, excluding mouse hardware and panel scanout. I chose direct shape layers over prediction because an overshoot would become part of the recording. No predicted-touch or Metal ink benchmark.
- **Wave.** The final release run with sine input and the microphone off lasted 63.00 seconds. It used 1.65% of one CPU core and averaged 120.0007 display callbacks/s with a p99 interval of 8.379 ms. System GPU utilization averaged 50.68% across 60 one-second samples (median 51%). Earlier runs reached 120.01 and 88.2 callbacks/s with system GPU averages of 29.1% and 9.5% respectively. A separate idle run averaged 21.8%. Other apps and the compositor share these readings. The per-task GPU counter returned zero even during animation, so the wave’s GPU cost remains unknown. [Measurements](../../spikes/notch/frames/measurements.txt)

From the spike folder on this display arrangement, with Screen Recording permission for the launching host, Chrome, Python with Playwright, NumPy and Pillow, and FFmpeg installed, run

```sh
swift build -c release
.build/release/Notch --check
.build/release/Notch --check --flat --reduce
.build/release/Notch --colors
python3 Colours.py
.build/release/Notch --demo
python3 Measure.py
python3 Sheets.py
python3 Movies.py
python3 Bench.py
```

The demo includes only this process's windows, uses about 4 GB of temporary raw frames under `.build`, and assumes the tested 1512 pt display and an external for the analysis scripts. The sheets sample timestamped BGRA frames. The MP4s repeat frames at 120/60 fps for playback. Use the raw frames for measurements. See the [SCK lifetime quirk](../quirks/sck-background-lifetime.md). No private APIs or modifications to the prototype.
