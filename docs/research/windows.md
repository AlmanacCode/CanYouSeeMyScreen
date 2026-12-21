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
Stage.checkpoint persists the current step. Interrupted holds, reviews and
the sample chat restart at the safe entry to that lesson. Setup never
silently resumes capture. The close action requests cancellation and waits
up to five seconds for the coordinator to finish.

RecordingPlayer is shared by Setup and Recordings. Use
`RecordingPlayer(frame: rect)` for the default waveform and
`RecordingPlayer(frame: rect, transport: .plain)` for the detail sheet.
The still renderer accepts `paused: true` for the play glyph.
Chrome at 876 × 518 gives a 24.5-point transport with a 3.64-point track
starting at 55.58 and ending 34.92 points from the right. The glyph path
spans x 3.04 through 10.13 inside a larger hit target.
[Comparison and input checks](../../design/native/setup/README.md#shared-player-and-keys)
cover the two styles.

Keep accessible controls alive between queries. A client gets an identifier
first and asks for its role or presses it in a later call. Recreating
elements on each query passed tests inside the app but left empty elements
in the external accessibility tree.

Give the player frame room for
the movie and the transport, add it as a subview and call
`try await player.open(folder: folder, autoplay: true)`. Call `stop()`
on dismissal. RecordingMedia reads the published folder off the main
thread. The pointer is separate from the video. Positions are looked up
by timestamp and mapped into the aspect-fit rectangle. AVAssetReader
decodes the movie audio to floating point samples for the waveform.
The gallery draws a decoded still from the same media and transport.
Pass `--recording DIR` to render another folder in a single replay state.

## Evidence

Run from the repository root.

```sh
swift build
scripts/test.sh
.build/debug/CanYouSeeMyScreen --setup-states
.build/debug/CanYouSeeMyScreen --setup-state drawTracing --png /tmp/trace.png
scripts/setup-sheets.sh
python3 design/native/launch.py
uv run --no-project --with pillow --with numpy --with playwright python design/native/setup/one_scale.py
zsh design/native/setup/pace.sh > design/native/setup/presented.txt
uv run --no-project --with pillow --with numpy python design/native/setup/report.py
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

## Backdrop

FirstLight draws into a CAMetalLayer behind the AppKit view. Both gallery
and window use the same shader. Each SkyFrame carries a solar altitude,
ambient clock, lamp flash and shading. The palette, sun path and reflections
are evaluated at that altitude. Reduce Motion freezes the clock and skips
the transition. AppKit occlusion pauses updates. The frosted rows use a
Metal Performance Shaders Gaussian blur of the current sky.

The 469,297-byte material map holds coverage and material identifiers
from the frozen paths, paper, stars and water. It holds no colour frames.
The generator resolves each silhouette at half coverage before assigning
its identifier. Interpolating the identifiers created stray points of light
where the cliff met the sky. FirstLight warms the row blur off the main
thread while Canvas decodes the lesson illustrations and logos.
The cloud and foliage planes share storage. Foliage above the cloud
texture boundary uses the otherwise empty foam channel. To rebuild the map
run `uv run --no-project --with playwright --with pillow --with numpy python design/native/setup/geometry.py`.
The small Juniper export has its own illustration.py beside that script.
The stationary keyboard surround, dotted paper, Juniper illustration and
logos remain assets. Avoid the historical reference exporter’s art option
which writes obsolete sky images.

The bundled Lobe MIT and Host Grotesk OFL notices travel with Coast.
Cursor and Wispr artwork has no verified redistribution clearance.
See [asset notes](../../design/prototype/NOTES.md).

## Flight

Motion takes the current window frame and display at the moment of dismissal.
Its shader maps from the original rectangle to the notch or to the status
item, using the same coordinate space for both. If AppKit exposes the item
on another screen, Motion uses its offset from the top right. This assumes
the menu bars on those screens have the same trailing items. If AppKit has
no menu window at all, the fallback is the top centre of the current display.

The setup display link is invalidated before taking one snapshot. The card
is hidden, the backing-scale observer skips the hidden card, and switching
to accessory mode waits for completion. The new CAMetalLayer holds the
snapshot at rest until WindowServer reports a presentation or the one-flight
timeout expires. The animation then takes 320 ms. A new display link belongs
to the destination display. See the [flight sheets](../../design/native/setup/README.md)
and run `zsh design/native/setup/flight-proof.sh` to repeat on a Mac with both
a notch and an external monitor.

## Setup permissions and navigation

The eleven counted steps include Microphone, Screen & System Audio
Recording, direct capture and Accessibility in that order. Earlier grants
display Already allowed and Next. A grant observed while waiting advances.
The transcription step stays in place when Wispr is absent. Apple is then
selected and the unavailable row is disabled.

SetupPermission derives the first missing requirement from the checkpoint
and current grants. ScreenProbe checks a separate process using the existing
status command if the live screen switch still reads off. Only a discrepancy
offers Reopen. The relaunch helper waits for the old process to exit.
Direct access is remembered after a successful stream probe and cleared
when screen access is observed off. There is no silent first capture to
discover consent. [Second consent and recovery](../quirks/direct-screen-consent.md)
explains why.

The floating guide follows Settings using window metadata. Accessibility
lookup runs off the main thread and only reads the focused pane. A
transparent panel rings a single visible match and ignores clicks.
The icon carries the running app's file URL. Window metadata, row search
and restart adapt Front Desk under the [MIT notice](../../THIRD-PARTY-NOTICES.md).
The guide never toggles a switch.

Back and Next are available by click or arrow keys. Practice can be passed
explicitly without fabricating a take. An active take must end before
navigation. Next on Open at login leaves the system setting alone. Back
restores the chosen transcription and agent selections. The three setup
window controls are AppKit standard buttons with zoom disabled. They draw
inactive in offscreen fixtures.

[Permission states](../../design/native/setup/permissions.jpg),
[guide and recovery](../../design/native/setup/permission-recovery.jpg)
and [navigation](../../design/native/setup/navigation.jpg) are native
fixtures. Reproduce without running the app from the repository root.

```sh
mkdir -p .build/access-art
SETUP_PERMISSION_GALLERY="$PWD/.build/access-art" scripts/test.sh
uv run --no-project --with pillow python design/native/setup/permissions.py
```

## Limits

See [measurements and sign-off](../../design/native/setup/README.md)
for actual frame presentation, load, elapsed launch time, control checks
and crops. Full parity at 1× and 2× remains unproven. The coordinator now reports the saved folder directly. Failed, cancelled, too-short and silent takes reset the lesson and show a practice instruction.

- The welcome promise conflicts with Wispr cloud transcription. Compare
  [Welcome](../../design/native/setup/01-pairs.jpg) and
  [transcription](../../design/native/setup/02-pairs.jpg).
