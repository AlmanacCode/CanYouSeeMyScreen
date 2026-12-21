# Native windows

Use AppKit for the windows and Core Graphics and Core Text for the artwork.
The coordinate system is in points, with the origin at the top left. This
lets a lesson, a hit target and the offscreen renderer use the same rectangles.
It also lets the live view sit inside Motion's existing 800 × 484 card.
There is no browser in the app.

## Reuse

Use a flipped NSView. In draw, use Coast's Canvas methods. Use the same
rectangle for drawing and input. Use TypeStyle for Host Grotesk, Paint for
sRGB, and Layout for the measured setup geometry. Canvas provides key,
chord, keyboard, button, progress, privacy, frost, row, card and backdrop.
Keycap and SquareButton call the same drawing functions. Paint.selectedIndex
is the stored choice for new surfaces. When changing colour, also apply
the new Paint to mounted Motion surfaces.

SetupFlow owns step order, lesson input and release requirements.
SetupController owns window lifetime and transitions. SetupServices is the
boundary for permissions, transcription, agent setup, the tap, publishing
and login. MacSetup temporarily routes the coordinator's shortcut through
the lesson while the window is active. Incomplete takes are cancelled.
The practice paste and response are local exercises. Nothing is sent to an agent.
Live replay uses AVPlayerLayer. The fixture draws a miniature lesson.

## Evidence

Run from the repository root.

```sh
swift build
scripts/test.sh
.build/debug/CanYouSeeMyScreen --setup-states
.build/debug/CanYouSeeMyScreen --setup-state drawTracing --png /tmp/trace.png
scripts/setup-sheets.sh
python3 design/native/launch.py
uptime
.build/debug/CanYouSeeMyScreen --setup --measure-setup --pace
uptime
```

The [sheets](../../design/native/setup/) use Chrome on the left and AppKit
on the right. The script uses the Chrome harness from test8 and the
in-memory staging approach from frames8. It freezes the clock and fits
setup to the native card. It never writes into the reference folder.
The [per-state table](../../design/native/setup/differences.md) compares
1600 × 968 renders before downsampling. [Sampled colours](../../design/native/setup/samples.md)
are separate from the whole-image error.

The source artwork for the sky, frosted sky, stationary keyboard surround,
dotted paper, coffee illustration and logos was exported from the prototype.
The controls, instructions, active keys, strokes, ring and Subscribe button
are drawn by Swift. Re-export artwork only when intentionally changing the
reference, using the reference script's --art option.
The bundled Lobe MIT and Host Grotesk OFL notices travel with Coast.
Cursor and Wispr artwork has no verified redistribution clearance.
See [asset notes](../../design/prototype/NOTES.md).

## Limits

- [Crops](../../design/native/setup/crops.jpg) cover type, row blur, keys,
  guide, chat, replays and the recall keys. Core Text spacing, symbol
  shapes, outlines, shadows and raster scaling still differ. The gallery
  replay omits the simulated desktop, pointer and notch. There is no
  automated proof that all elements are within two points.
- The coast interpolates exported skies. Stars and water are static between
  steps. The lamp and seven glints are native. Timing sheets sample the
  animation clock, including the actual Metal kernel for flight. They do
  not measure displayed frames. The live timing run drives fixture inputs
  in an AppKit window. Rows give state, callback count, display period in
  ms, maximum gap in ms and estimated missed intervals. Load is recorded
  before and after. The launch timer ends after displayIfNeeded.
- AgentSetup is empty. Directory detection is a hint only. Selecting agents
  reports the missing installer. Deselecting all continues without installing.
  The experimental skill calls verbs the production CLI does not implement.
  Do not distribute that skill. Connect the installer and skill preview when
  their owner supplies them.
- The welcome promise conflicts with Wispr cloud transcription. Compare
  [Welcome](../../design/native/setup/01-pairs.jpg) and
  [transcription](../../design/native/setup/02-pairs.jpg).
- The app has not been tested with grants, login restart, real shortcut
  hardware, captured lesson playback, or a signed rebuild. The replay
  locator uses the coordinator's freshly published paste. Prefer a direct
  folder callback once Coordinator can be changed.
