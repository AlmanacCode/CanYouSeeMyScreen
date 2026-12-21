# Setup lessons

Read each sheet from left to right. Swift is the reference for these lessons.

1. [Hold, either key first, speak and replay](lessons-1.jpg)
2. [Draw off the guide, replay and start the practice request](lessons-2.jpg)
3. [Receive words and recording, send, or paste manually](lessons-3.jpg)
4. [Record hands-free and finish setup](lessons-4.jpg)
5. [Short, cancelled and failed takes, plus copy-only mode](lessons-5.jpg)

The replay fixtures use synthesized speech for the first take and silence for drawing.
The last two frames on sheet 3 show alternative outcomes. Nothing goes to an agent.
Regenerate from the repository root with Swift, ffmpeg, Pillow and NumPy.

```sh
swift build
python3 design/native/setup/takes.py
python3 design/native/sheets.py --lessons
```

## Historical prototype comparisons and timing

The evidence below predates the current lessons.


Chrome is on the left. Swift is on the right. The inputs are the frozen
round 8 design and the AppKit gallery at 800 × 484 points. The gallery needs
no grants. Its practice agent is Codex.

| Sheet | States |
|---|---|
| [01](01-pairs.jpg) | Welcome, microphone, refused, screen |
| [02](02-pairs.jpg) | Reopen, keyboard permission, Wispr, Apple |
| [03](03-pairs.jpg) | Agents, hold, speak, release |
| [04](04-pairs.jpg) | First recording, drawing, guide, trace |
| [05](05-pairs.jpg) | Stop, drawing replay, bridge, Juniper |
| [06](06-pairs.jpg) | Circle guide, progress, speech, stop |
| [07](07-pairs.jpg) | Copied, pasted, response, hands-free |
| [08](08-pairs.jpg) | Hold, lock, release, stop |
| [09](09-pairs.jpg) | Login and sunrise |

[2× measurements](differences.md) · [1× measurements](one-scale.md) · [Colour samples](samples.md) · [Crops](crops.jpg)

The highest-error 400 × 140 pixel region from **each state over 3%** is
shown at 2×, alongside absolute channel error multiplied by four.
See [first eight](worst-1.png), [next eight](worst-2.png) and
[last four](worst-3.png). The gallery includes the whole replay region.

The two replay sheets intentionally use the recorded lesson clips, OS pointer,
audio peaks and square buttons. Chrome shows an invented desktop, circular
control and simulated audio. The [terminal harness](takes.py) encodes native
lesson frames with synthesized speech and a known pointer track. These files
do not establish capture correctness or microphone timing.

[Detail comparison](details.png) shows Chrome, the preceding build and the
current build at 2×. All seven crops improved. To regenerate, supply a folder
of the previous native renders to `details.py`. The lighthouse windows stay
lit and the intermittent yellow pixels along the tower and cliff are gone.
The selected agent tick now follows the original SVG path in a filled white
disc. The previous sheet already had the white disc, with a thinner system
glyph inside it. The transcription title uses a slightly heavier Core Text
weight and a higher baseline to match Chrome.

The frosted rows use a rounded mask. Dimmed rows blend the sharp and blurred
landscape equally. Across the unavailable-agent region at 2×, the proportion
of pixels beyond eight levels fell from 10.92% to 9.16%. Removing blur entirely
increased that proportion to 11.18%. Some differences remain in the type,
the edges of the logos, shadow falloff and cliff silhouette. Twenty states
still exceed 3% including the two replay states. All seven [sampled points](samples.md)
match in sRGB. This is a sample, not a claim of exact colour everywhere.

## Shared player and keys

[Both transports and all five key glyphs](transports.png) show paused on
the left and playing on the right. The two player styles use the same
recording. The Setup waveform kept its existing square control and the
two replay PNGs were byte-identical after the change. All ten affected
key states improved on both [error measures](key-comparison.md).

[Live player input](transports.txt) covers Space, arrows and slider
increments for both styles. A separate [accessibility client](player-ax.txt)
read the controls, toggled play and incremented position on both players.
It also [closed and reopened](reopen.txt) a debug app with a temporary
preferences domain. Setup resumed at the transcription choice. The test
ran through the Accessibility API without enabling VoiceOver.

## Frame sheets

Read each sheet left to right, then down. The timestamps are staged.
The step sheets use 0, 50, 110, 160, 190, 240, 310 and 600 ms, then the
settled state. The lesson sheets show input milestones.

- [Start](motion-step00.jpg), [screen](motion-step01.jpg), [keys](motion-step02.jpg), [voice](motion-step03.jpg), [agents](motion-step04.jpg)
- [Try](motion-step05.jpg), [key lighting](motion-trySay.jpg), [first replay](motion-step06.jpg), [draw](motion-step07.jpg), [trace](motion-lesson0.jpg), [drawing replay](motion-step08.jpg)
- [Bridge](motion-step09.jpg), [Juniper](motion-step10.jpg), [circle and speak](motion-lesson1.jpg), [chat arrival](motion-copied.jpg), [button growth](motion-done.jpg)
- [Hands-free](motion-step11.jpg), [lock and stop](motion-lesson2.jpg), [login](motion-step12.jpg), [finish](motion-step13.jpg), [lamp](motion-ready.jpg), [Metal flight](motion-flight.jpg)


## Flight geometry

The [corner](motion-corner.jpg) and [external](motion-external.jpg) sheets
use 40 ms increments from 0 through 320 ms. The proof moved real AppKit
windows programmatically and ran both flights. The pictures come from
the same Metal kernel rendered offscreen on a neutral background. They
do not capture the desktop. Coordinates below are global AppKit points.

|Display|Window origin|Destination|
|---|---|---|
|Built-in 1512 × 982|(36, 54)|(756, 982) at the notch|
|External 1920 × 1080 at (769, 982)|(805, 1036)|(1732, 2046.5) at the status item|

The external proof uses a real test status item. When AppKit exposes its
window on a different display the code projects its offset from the top
right. The sheet cannot verify a different ordering of replicated menu items.
Run `zsh design/native/setup/flight-proof.sh` with both displays attached.

## Live window

[Presentation measurements](pacing.md) cover 20 passes of the main
sequence in a verified copy of the signed development bundle. Each launch
opens the window with scripted inputs and fixture movies. [Raw data](presented.txt)
include the three load averages per run. Only positive Metal presentation
timestamps count. The numbers exclude display intervals across state
boundaries and do not verify the composited foreground or live capture.

The final 20 launches missed **8 intervals in 20,031 presentations** at
one-minute loads 2.71–4.67. The first run at load 4.67 missed one on
Welcome (33.34 ms maximum gap), none on transcription or the first Juniper
screen (16.67 ms each). Those three screens missed none in runs 2–20 at
loads 2.71–4.14. System caches were warm. The series did not follow a reboot.

Flight missed **2 intervals in 388 presentations** at loads 2.71–4.67.
The two 33.34 ms gaps were in runs 3 and 8 at loads 3.52 and 3.00.
Preparation added a median 75.2 ms before motion, range 62.4–92.3 ms at
loads 2.71–4.67. The earlier pass used a different clock start and higher
loads. The improvement is not a controlled estimate of a single change.

The original implementation started the animation clock as it resized
the window and attached the layer. In isolation, with no sky or blur, at
load 17.03, the old flight presented 39, 72 and 89 ms after the request
while callbacks arrived at 23, 39, 56 and 72 ms. The gap reproduced before
any lesson code ran. The new layer presents a stationary snapshot first,
then starts the clock. Command buffers schedule their own presentations.
The [preparation table](pacing.md#snapshot-preparation) reports that wait
separately. The last frame can still be pending at window dismissal.

An [earlier 20-run series](presented-overlap.txt) overlapped gallery rendering
and compilation, before the final rounded frost mask. It missed two intervals
in 370 flight presentations at one-minute loads 3.63–17.46. On its first run
at load 11.50, Welcome missed three intervals, voice missed none and Juniper
missed one. The final series began after the gallery and tests completed.

[Final signed launch measurements](launch-flight.txt) span process spawn
through AppKit displayIfNeeded, using the same verified bundle copy as the
timing run. All ten were under 200 ms. Median 160.2 ms and maximum 168.2 ms
at load 3.38. This measures ordering the window, not visible scanout.

[Earlier signed launch measurements](launch-parallel.txt) measure process
spawn through AppKit displayIfNeeded. The first took 209.2 ms at load 6.72.
All nine warm launches were under 200 ms, median 172.9 ms and maximum
180.6 ms at load 6.42. The sky material map and Metal pipeline now start
loading while AppKit creates the window. Two earlier sequential runs
had warm medians of [193.3 ms](launch.txt) at load 5.25 and
[200.3 ms](launch-final.txt) at load 5.71. These measurements do not
time the first visible pixel at the compositor.

[Idle CPU](signed-idle.txt) measured 0.66% of one core visible at load 5.37
and 0.12% hidden at load 5.25. An [isolated repeat](signed-idle-repeat.txt)
measured 1.34% at 4.86 and 0.008% at 4.63. Both paused the display link
when hidden. These are process totals over eight seconds in each mode.

[Foreground](foreground.txt) used the installed executable from a trusted
terminal. The test host raised the window using Accessibility. It posted
control and fn into a real ShortcutMonitor and routed its events to the
window with capture disabled. The short release reset the hold.
[Background](terminal-controls.txt) ignored the chord. [LaunchServices](launch-services.txt)
had no Accessibility grant. The developer shell and the installed app
have different privacy permissions.

All 34 states passed the programmatic checks for labels, tab order and
default action where present. A temporary preferences domain round-tripped
all 34 checkpoints at the same step. The window followed the pointer at
launch and kept drawAsk across all three attached displays. Each was 2×.
The separate 1× table is an offscreen comparison. These checks do not
exercise a screen reader, a physical chord, an actual quit during capture,
or cross-scale display changes.

[Implementation and reproduction](../../../docs/research/windows.md)
