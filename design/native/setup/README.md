# Setup review

Chrome is on the left. Swift is on the right. The inputs are the frozen
round 8 design and the AppKit gallery at 800 × 484 points. The gallery has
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

[Full-resolution measurements](differences.md) · [Colour samples](samples.md) · [Crops](crops.jpg)

## Frame sheets

Read each sheet left to right, then down. The timestamps are staged.
The step sheets use 0, 50, 110, 160, 190, 240, 310 and 600 ms, then the
settled state. The lesson sheets show input milestones.

- [Start](motion-step00.jpg), [screen](motion-step01.jpg), [keys](motion-step02.jpg), [voice](motion-step03.jpg), [agents](motion-step04.jpg)
- [Try](motion-step05.jpg), [key lighting](motion-trySay.jpg), [first replay](motion-step06.jpg), [draw](motion-step07.jpg), [trace](motion-lesson0.jpg), [drawing replay](motion-step08.jpg)
- [Bridge](motion-step09.jpg), [Juniper](motion-step10.jpg), [circle and speak](motion-lesson1.jpg), [chat arrival](motion-copied.jpg), [button growth](motion-done.jpg)
- [Hands-free](motion-step11.jpg), [lock and stop](motion-lesson2.jpg), [login](motion-step12.jpg), [finish](motion-step13.jpg), [lamp](motion-ready.jpg), [Metal flight](motion-flight.jpg)

## Live window

[Ten debug launches](launch.txt) measured from process spawn to AppKit
ordering and drawing. The first was 247.4 ms. The next nine had a median
of 128.3 ms and a maximum of 175.4 ms at load 5.18, 14.41, 17.71.

[Final pacing run](final-timing.txt) used a real window, scripted inputs
and the Metal flight. At 60 Hz, load went from 6.87, 8.40, 13.70 to
7.96, 8.54, 13.63. One estimated interval was missed on Welcome. The
longest gap was 31.72 ms. Flight preparation took 22.95 ms before 21
callbacks with zero estimated misses. This measures main-thread callbacks.
It cannot establish compositor delivery or performance under capture.

The [implementation notes](../../../docs/research/windows.md) list
remaining differences, integration gaps and reproduction commands.
