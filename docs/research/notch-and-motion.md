# Notch and motion · native Mac spike

**Use the Metal flight, one resident set of windows per display and a separate ink window.** Timing the actual Metal drawables exposed gaps that callbacks alone missed. See the 20-run results below before shipping.

[Built-in recording](../../spikes/notch/frames/native.mp4) · [External](../../spikes/notch/frames/external.mp4) · [Ink alone](../../spikes/notch/frames/ink.mp4) · [Swift package](../../spikes/notch/Package.swift)

## Run

From `spikes/notch/` run `swift build -c release` and `.build/release/Notch`. Press Space while setup has focus and move the pointer. Release to copy. Click Done to fly. Click the notch or lighthouse to open the tray. Right-click the lighthouse for Record, Lock, Copy, Drawing colour, Show setup or Quit. During recording a notch click locks, then stops. A lighthouse click opens or closes the tray without stopping the recording. The tray's Settings opens drawing choices. Recent items and Recordings dispatch sample selections to stdout. The clipboard, thumbnails and transcript are fixtures.

Use `--flat` for no notch, `--reduce` to simulate Reduce Motion, `--transform` for the alternate flight. Normal recording uses an already authorized microphone, reduces samples to RMS and discards audio. No permission prompt. Without samples, and in the repeatable demo, a sine drives the level. The app should pass the existing recorder level to `Pill.level` and omit the spike's tap.

Tested on macOS 27.2.1 with CLT Swift 6.0.2 and the 15.1 SDK. The build targets macOS 14, using only public APIs available to this SDK. New macOS 27-only symbols and Xcode GPU instruments were unavailable. Both debug and release built. `--check` and `--check --flat --reduce` exercised panel geometry, non-key windows and the Done action. `--meter` received live microphone buffers. No audio was saved.

## Motion

All times are elapsed time. **No springs or dissolves.** Reduce Motion snaps to the destination, disables the dot pulse and flight, and expires the trail without fading.

| Motion | Native behavior |
|---|---|
| [Record](../../spikes/notch/frames/record.png) · [lock](../../spikes/notch/frames/lock.png) · [copy](../../spikes/notch/frames/copy.png) | 280 ms cubic Bézier (0.24, 0.82, 0.27, 1). Add 156 pt to cutout width for recording, 198 pt for lock. Height is at least 38 pt. Twelve layer bars, one timer redraw per second. Dot opacity 1 to 0.45 and scale 1 to 0.86 over 750 ms, ease-in-out, autoreverse. Copied stays 3.2 s. |
| [No notch](../../spikes/notch/frames/drop.png) | Same curve. Start one pill height plus 6 pt above the screen. End 6 pt below the top. Use the status item as the target. |
| [Open](../../spikes/notch/frames/open.png) · [close](../../spikes/notch/frames/close.png) | Same 280 ms curve in each direction. Clip fixed-size contents to the moving outline. Animate from current geometry on reversal. No text layout changes. |
| [Move displays](../../spikes/notch/frames/cross.png) | Hide the old pill first. Wait at least 0.9 of its refresh period, then reveal on the next source callback and retarget the link. Independent 60 and 120 Hz scanouts make one simultaneous transaction unreliable. Each row shows one consecutive raw buffer. Blank cell means no arrival on that stream. |
| [Ink](../../spikes/notch/frames/ink.png) | Sample the latest screen point on each display callback. Break after 150 ms. Interpolate sample age along the polyline. Hold 280 ms, fade for 660 ms with smoothstep, discard at 960 ms. See the four nearest-neighbour 4× crops below the ink-only frames. |
| [Compare all three](../../spikes/notch/frames/flights.png) · [Metal](../../spikes/notch/frames/warp.png) · [Core Animation](../../spikes/notch/frames/transform.png) · [system minimize](../../spikes/notch/frames/minimize.png) | 320 ms, normalized smoothstep p = t²(3−2t). Metal narrows the top first. The transform rotates 19° × sin(πp) at perspective −1/1280, scales to (0.142, 0) and reads as a flat card. Public minimize moved toward the Dock and did not stay minimized in the accessory app. |

[Flight.swift](../../spikes/notch/Sources/Motion/Flight.swift) samples the same snapshot for both custom flights. The full sheet starts exactly where the live content was. Metal's normalized top is its starting y × (1−p)². The bottom is 1−p(0.45+0.55p). At row y, width is 1−0.84 × smoothstep(p+1.15p(1−p)(1−2y)). This keeps the lower edge moving while the top enters the notch. The interactive window occupies just the card until Done. Then it expands upward and ignores clicks.

## Integration

Use the two library products from [Package.swift](../../spikes/notch/Package.swift) unchanged. Coast owns geometry, timing, type, keys, buttons and colours. Motion owns [Pill](../../spikes/notch/Sources/Motion/Pill.swift), [Flight](../../spikes/notch/Sources/Motion/Flight.swift), [Ink](../../spikes/notch/Sources/Motion/Ink.swift) and [Surface](../../spikes/notch/Sources/Motion/Surface.swift). Supply three recent items, their thumbnails and pointer coordinates, a level function, and the contents of the 800 × 484 setup card. Call warm after mounting. Keep the executable’s fixtures, input, capture drivers, benchmark and sample meter out of the app. The executable imports both libraries from a separate target.

## Windows and capture

[NotchGeometry](../../spikes/notch/Sources/Coast/Coast.swift) uses the gap between both auxiliary top areas at the safe-area height. The 1512 × 982 pt built-in display gave x 663.5 to 848.5 and 32 pt high. Two 1920 × 1080 externals reported zero. Align to the cutout midpoint in global coordinates. The 8 pt shoulders extend into the menu bar. Use opaque black inside, clear outside, no window shadow.

The [panels](../../spikes/notch/Sources/Motion/Pill.swift) use nonactivating, non-key, non-main windows, status-bar level for ink and HUD, status-bar + 1 for the pill. They join all Spaces and applications, including full-screen auxiliary contexts, and ignore cycling. Mouse events pass through. A mouse-down monitor observes only the notch target and dismissal. Only the open tray has a small interactive panel below the cutout. **Dragging also reaches the underlying app.** Move without pressing to draw safely. The spike does not suppress mouse events.

For capture, keep `Surface.ink` and exclude `panel`, `hud`, `hit` and setup by window ID. Excluding the process would lose ink. The proof stream included only the ink ID. Its top 60 rows had zero alpha throughout. The cross-display test forced the destination between two real displays without moving the owner's mouse. The first empty external and first expanded internal buffers are labelled in the handoff sheet. A blank interval is preferable to two simultaneous recording indicators. The original thin line beside the shoulders was the HUD’s 3.2 pt border. Extending its upper edge outside the window keeps the side and lower edges. The top four rows of the 120 pt strip left of the pill had zero alpha during recording.

[Full-screen proof](../../spikes/notch/frames/space.png) uses a scratch window in a full-screen Space. Tested the fullScreen style, active Space and visible occlusion state. The system reserved 33 pt above the 1512 × 949 window. The tray opened over the recording, kept the original start time, exposed the clickable area and closed with recording still live. Pill, HUD and ink all reported active. The right column is the simultaneous ink-only capture. Physical cursor crossings, physical seam visibility, menu-bar clicks in every Space and exclusive full-screen apps still need human verification.

## Colour

[Paint.swift](../../spikes/notch/Sources/Coast/Paint.swift) is the only native colour source. Line references below point to the [frozen HTML](../../design/prototype/index.html). Right-click the lighthouse to change drawing colour during capture. Line 599 defines the recording colour as the drawing colour. The dot, wave, glow, keys, menu tint, ring, edge, stroke and thumbnail share this choice. On a live change the body submits its glow through the same Core Animation transaction as the bars and dot. Other pill frames submit directly to Metal.

[Signal comparison](../../spikes/notch/frames/signals.png) shows native pill renders and the lighthouse SVG on #F5F5F5. All eight colours work on black. Twilight blue and Honey give 7.21 and 10.96 to one there, but only 2.67 and 1.76 on light grey. At a 3 to 1 test threshold only Red passes on light grey. Give the recording icon a small black backing on light menus, as illustrated. This is a recommendation. The status item currently tints the template directly. The test measures source colours, not macOS menu compositing.

| Role | Prototype lines and sRGB values | Max channel difference |
|---|---|---|
| Pill, text, recording, Copied | 147–177, 599 · #000, #fff, drawing, #fff | 0 |
| Secondary paints | 154–189 · glow 28%, panel shadow 35%, stop 72%, detail 62%, metadata 60%, row hover 10%, actions 12/20% | 0 |
| Menu and button | 442–444, 591–593 · drawing, #0E2233 at 12%, #19191B, black at 40% | 0 |
| Rest, deck, hot, held, guide, settings | 500–506, 604, 619–621, 658 · #29292C, #FFFFFF14, #fff, drawing, #1A1A1C, #3B3B3F | 0 |
| Key text and borders | Same lines · white, #E0EBF4D9, #18181A, #081827, #FFF3, #FFFFFF57 | 0 |
| Edge, ring, trail, replay | 193, 199, 599, 685, 1261, 1405, 1728 · chosen sRGB, **17% live fill, 18% thumbnail fill** | 0 |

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

**For the movie comparison**, [Metal ink](../../spikes/notch/Sources/Motion/Ink.swift) uses one instanced polyline draw. Each fragment projects onto the path, interpolates age and applies antialiased distance coverage. Maximum blending takes the strongest coverage at joins and crossings. Overlap cannot add opacity. The stroke has round caps and width max(3, display width × 0.007) pt, here 10.584 pt. Sample an opaque center pixel before fade. SCK output is premultiplied BGRA. The HUD has a separate 43.2 pt ring with 2.72 pt border and a 3.2 pt edge. Neither is part of the ink-only stream. The saved movie encoder is a separate test in [capture research](capture.md).

## Measurements and reproduction

### What reached the display

Tested 20 runs per motion without ScreenCaptureKit. [Raw timings](../../spikes/notch/frames/pace.txt) list name, requested Hz, action time in ms, display-link targets and Metal presentation times relative to the trigger in ms. [Pace.py](../../spikes/notch/Pace.py) counts missing slots between distinct positive presentation timestamps, rounding gaps to the nearest refresh period. The external uses 60 Hz, the rest 120 Hz. Zero presentedTime is encoded as −1000. These submissions have no confirmed presentation. The table keeps them separate because some replace another submission for the same refresh. Counts exclude startup and teardown beyond the first and last positive timestamp. Adaptive refresh and duplicate timestamps prevent an exact count of physical scanouts. The dot and bars are separate CA layers. The warp column uses actual flight drawables and a concurrent display link, not the system Dock animation.

| Motion | Missing target slots first / next 19 | Missing presentation slots first / next 19 | Unconfirmed drawables first / next 19 |
|---|---|---|---|
| Record | 0 / 4 | 0 / 10 | 1 / 9 |
| Lock | 0 / 2 | 0 / 7 | 0 / 0 |
| Copy | 0 / 0 | 0 / 4 | 0 / 0 |
| Open | 0 / 0 | 0 / 8 | 0 / 0 |
| Close | 0 / 6 | 1 / 14 | 0 / 0 |
| Drop | 0 / 0 | 0 / 2 | 0 / 0 |
| Ink | 0 / 0 | 1 / 72 | 5 / 115 |
| Metal flight | 0 / 0 | 0 / 0 | 7 / 111 |

**First use.** The [cold run](../../spikes/notch/frames/cold-callbacks.txt) spent 9.33 ms inside one recording callback. Pre-rendering all five pill layouts, registering Host, preparing the symbol, loading thumbnails and priming the ink surface brought the first recording’s [longest callback](../../spikes/notch/frames/callbacks.txt) to 1.57 ms. The tenth still reached 10.07 ms. First use alone cannot explain the historical 20.84 ms gap. The original trace did not time individual operations. A warm launch did not guarantee a hitch-free run.

**Submission.** Waiting for every Metal pill frame to join a CA transaction caused visible stalls. The [earlier 20-run test](../../spikes/notch/frames/transaction-summary.txt) counted 141 missing recording slots and 227 flight slots. Submitting directly and deferring the initial body redraw until the first moving tick cut those to 10 and zero in this run. Keep transaction presentation for changing a live colour and for ink. Direct ink submission measured 18.09 ms median tip age. Ink remains the main pacing risk. No claim of zero dropped frames.

### Captured frames

ScreenCaptureKit recorded this process alone. The demo toggles a one-point marker at 4% opacity outside the pill crop during copy, open and close to request fresh samples. A previous capture delivered no complete buffer during the entire Copy transition. Even with this marker the final [open sheet](../../spikes/notch/frames/open.png) holds the 150 ms image until the next complete buffer at 392 ms. The 306 ms cell is a repeat. The movie is inadequate for judging that interval. The [handoff sheet](../../spikes/notch/frames/cross.png) uses every complete buffer in order. External #150 was clear at +17.99 ms and internal #337 expanded at +34.16 ms.

The final capture’s largest recording callback interval was 18.85 ms. For the 320 ms transform and Metal flights it was 8.37 and 15.73 ms. These are callback intervals in a different run from the presentation test. The [capture measurements](../../spikes/notch/frames/measurements.txt) include the adjacent buffers, so static idle periods can enlarge the reported gaps.

A synthetic point travelled 420 pt in 640 ms. The leading x coordinate minus the cap radius gave a median tip age of 9.69 ms and p95 of 17.59 ms across 57 captured frames. Encoding the path took 0.190 and 0.592 ms median and p95. Other captures gave medians of 9.94 and 13.75 ms. This excludes mouse hardware and panel scanout. The wave check samples one bar centre after downsampling. It allows six levels of RGB error for antialiasing, versus one for opaque ink.

- **Wave.** The pre-revision release run with sine input and the microphone off lasted 63.00 seconds. It used 1.65% of one CPU core and averaged 120.0007 display callbacks/s with a p99 interval of 8.379 ms. System GPU utilization averaged 50.68% across 60 one-second samples (median 51%). Earlier runs reached 120.01 and 88.2 callbacks/s with system GPU averages of 29.1% and 9.5% respectively. A separate idle run averaged 21.8%. Other apps and the compositor share these readings. The per-task GPU counter returned zero even during animation, so the wave’s GPU cost remains unknown. [Measurements](../../spikes/notch/frames/measurements.txt)

From the spike folder on this display arrangement, with Screen Recording permission for the launching host, Chrome, Python with Playwright, NumPy and Pillow, and FFmpeg installed, run

```sh
swift build -c release
.build/release/Notch --check
.build/release/Notch --check --flat --reduce
.build/release/Notch --colors
python3 Colours.py
.build/release/Notch --demo
.build/release/Notch --space
.build/release/Notch --pace --cold
.build/release/Notch --pace
python3 Pace.py frames/pace.txt
python3 Measure.py
python3 Sheets.py
python3 Movies.py
python3 Bench.py
```

The demo includes only this process's windows, uses about 5 GB of temporary raw frames under `.build`, and assumes the tested 1512 pt display and an external for the analysis scripts. The sheets sample timestamped BGRA frames. The MP4s repeat frames at 120/60 fps for playback. Use the raw frames for measurements. See the [SCK lifetime quirk](../quirks/sck-background-lifetime.md). No private APIs or modifications to the prototype.
