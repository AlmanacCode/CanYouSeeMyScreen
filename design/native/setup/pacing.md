# Signed bundle presentation

One launch per run. Each sample is a Metal drawable presentation timestamp on the sky or flight layer. Estimates count gaps between presentations within each state, rounded to the nearest refresh interval at 60 Hz. They exclude intervals across state boundaries and do not independently verify foreground AppKit or video compositing. Scripted inputs, no live capture. Load is the one-minute system average at the end of each run. The script drives the sky at display frequency, including states that normally idle at 12 Hz.

[All readings and three load averages](presented.txt) list run, marker, state, presented frames, refresh period in ms, maximum gap in ms, missed intervals and loads. A prepare row gives the delay in ms between the flight request and the start of its 320 ms clock, including snapshot, resize and waiting for the first static presentation. Repeat with `zsh design/native/setup/pace.sh` after a signed install.

|State|First frames|Missed|Max ms|Load|Runs 2–20 frames|Missed|Max ms|Load range|
|---|---:|---:|---:|---:|---:|---:|---:|---:|
|welcome|23|1|33.34|4.67|436|0|16.67|2.71–4.14|
|mic|22|0|16.67|4.67|418|0|16.67|2.71–4.14|
|screen|22|0|16.67|4.67|418|1|33.34|2.71–4.14|
|keys|22|0|16.67|4.67|418|0|16.67|2.71–4.14|
|voice|22|0|16.67|4.67|418|0|16.67|2.71–4.14|
|agents|22|0|16.67|4.67|418|0|16.67|2.71–4.14|
|tryHold|22|0|16.67|4.67|418|0|16.67|2.71–4.14|
|trySay|87|0|16.67|4.67|1653|0|16.67|2.71–4.14|
|tryStop|22|0|16.67|4.67|418|0|16.67|2.71–4.14|
|tryReplay|40|0|16.67|4.67|742|0|16.67|2.71–4.14|
|drawAsk|22|0|16.67|4.67|418|0|16.67|2.71–4.14|
|drawHeld|22|0|16.67|4.67|418|2|50.00|2.71–4.14|
|drawTracing|29|0|16.67|4.67|551|0|16.67|2.71–4.14|
|drawStop|22|0|16.67|4.67|418|0|16.67|2.71–4.14|
|drawReplay|39|0|16.67|4.67|746|0|16.67|2.71–4.14|
|bridge|22|0|16.67|4.67|418|0|16.67|2.71–4.14|
|juniperHold|22|0|16.67|4.67|417|0|16.67|2.71–4.14|
|juniperHeld|22|0|16.67|4.67|418|0|16.67|2.71–4.14|
|juniperCircle|29|0|16.67|4.67|551|0|16.67|2.71–4.14|
|juniperCircled|87|0|16.67|4.67|1653|1|33.34|2.71–4.14|
|juniperStop|22|0|16.67|4.67|418|0|16.67|2.71–4.14|
|copied|22|0|16.67|4.67|418|0|16.67|2.71–4.14|
|pasted|22|0|16.67|4.67|418|0|16.67|2.71–4.14|
|done|39|0|16.67|4.67|741|0|16.67|2.71–4.14|
|handsHold|22|0|16.67|4.67|418|0|16.67|2.71–4.14|
|handsHeld|22|0|16.67|4.67|418|0|16.67|2.71–4.14|
|handsLocked|22|0|16.67|4.67|418|0|16.67|2.71–4.14|
|handsStop|22|0|16.67|4.67|418|0|16.67|2.71–4.14|
|handsStopped|22|0|16.67|4.67|418|0|16.67|2.71–4.14|
|login|22|0|16.67|4.67|418|0|16.67|2.71–4.14|
|ready|125|0|16.67|4.67|2393|1|33.34|2.71–4.14|
|flight|18|0|16.67|4.67|370|2|33.34|2.71–4.14|

## Snapshot preparation

Median 75.2 ms, range 62.4–92.3 ms at one-minute loads 2.71–4.67. This delay is in addition to the motion duration. The last drawable can still be pending when the window closes.

|Run|Preparation ms|Flight frames|Missed|Max gap ms|Load|
|---|---:|---:|---:|---:|---:|
|1|79.8|18|0|16.67|4.67|
|2|75.5|20|0|16.67|4.14|
|3|74.8|18|1|33.34|3.52|
|4|75.2|20|0|16.67|3.49|
|5|75.8|20|0|16.67|3.65|
|6|63.2|19|0|16.67|3.15|
|7|75.6|20|0|16.67|3.20|
|8|62.4|18|1|33.34|3.00|
|9|62.5|19|0|16.67|2.87|
|10|75.6|20|0|16.67|3.70|
|11|63.9|19|0|16.67|3.31|
|12|77.1|20|0|16.67|3.01|
|13|63.6|19|0|16.67|2.71|
|14|77.2|20|0|16.67|3.86|
|15|75.4|20|0|16.67|3.74|
|16|75.1|19|0|16.67|3.84|
|17|74.8|20|0|16.67|3.51|
|18|92.3|19|0|16.67|3.32|
|19|74.8|20|0|16.67|3.53|
|20|74.4|20|0|16.67|3.38|
