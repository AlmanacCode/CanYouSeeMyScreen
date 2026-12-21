# Setup review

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
[last seven](worst-3.png). The gallery includes the whole replay region.

The two replay sheets intentionally use the recorded lesson clips, OS pointer,
audio peaks and square buttons. Chrome shows an invented desktop, circular
control and simulated audio. The [terminal harness](takes.py) encodes native
lesson frames with synthesized speech and a known pointer track. These files
do not establish capture correctness or microphone timing.

I would sign off the 3% comparison for microphone, refused, tryStop, bridge, all
five Juniper drawing steps, hands locked and hands stopped. The other
23 states exceed it. They include differences in the coast silhouette,
key outlines, shadow softness, row detail, text metrics and player content.
The crops do not support attributing all differences to subpixel text.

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


## Live window

[Presentation measurements](pacing.md) cover 20 complete passes of the
main sequence in an installed signed build. [Raw data](presented.txt) include
the three system loads for each run. The first pass missed 21 intervals
at load 7.99. The other 19 missed 52 at loads 5.35–8.95. Flight accounted
for 36 of those 52. Timing predates the last sky mask and shadow adjustments.
The older timing text files counted callbacks only.

[Final signed launch measurements](launch-parallel.txt) measure process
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
