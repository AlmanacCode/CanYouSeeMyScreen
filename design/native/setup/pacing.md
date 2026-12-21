# Signed bundle presentation

One launch per run. Each sample is a Metal drawable presentation timestamp on the sky or flight layer. Estimates count gaps between presentations within each state, rounded to the nearest refresh interval at 60 Hz. They exclude intervals across state boundaries and do not independently verify foreground AppKit or video compositing. Scripted inputs, no live capture. Load is the one-minute system average at the end of each run. Treat these as provisional.

[All readings and three load averages](presented.txt) list run, marker, state, presented frames, refresh period in ms, maximum gap in ms, missed intervals and loads. Repeat with `zsh design/native/setup/pace.sh` after a signed install.

|State|First frames|Missed|Max ms|Load|Runs 2–20 frames|Missed|Max ms|Load range|
|---|---:|---:|---:|---:|---:|---:|---:|---:|
|welcome|16|7|133.34|7.99|436|0|16.67|5.35–8.95|
|mic|22|0|16.67|7.99|418|0|16.67|5.35–8.95|
|screen|22|0|16.67|7.99|418|0|16.67|5.35–8.95|
|keys|22|0|16.67|7.99|418|0|16.67|5.35–8.95|
|voice|17|5|100.01|7.99|418|2|33.34|5.35–8.95|
|agents|22|0|16.67|7.99|418|0|16.67|5.35–8.95|
|tryHold|22|0|16.67|7.99|418|0|16.67|5.35–8.95|
|trySay|87|0|16.67|7.99|1653|0|16.67|5.35–8.95|
|tryStop|22|0|16.67|7.99|418|0|16.67|5.35–8.95|
|tryReplay|39|0|16.67|7.99|742|0|16.67|5.35–8.95|
|drawAsk|22|0|16.67|7.99|418|0|16.67|5.35–8.95|
|drawHeld|22|0|16.67|7.99|418|1|33.34|5.35–8.95|
|drawTracing|29|0|16.67|7.99|551|2|33.34|5.35–8.95|
|drawStop|22|0|16.67|7.99|418|1|33.34|5.35–8.95|
|drawReplay|39|0|16.67|7.99|742|0|16.67|5.35–8.95|
|bridge|22|0|16.67|7.99|418|2|33.34|5.35–8.95|
|juniperHold|19|5|83.34|7.99|418|0|16.67|5.35–8.95|
|juniperHeld|22|0|16.67|7.99|418|0|16.67|5.35–8.95|
|juniperCircle|29|0|16.67|7.99|551|0|16.67|5.35–8.95|
|juniperCircled|87|0|16.67|7.99|1654|0|16.67|5.35–8.95|
|juniperStop|22|0|16.67|7.99|418|0|16.67|5.35–8.95|
|copied|20|0|16.67|7.99|418|0|16.67|5.35–8.95|
|pasted|22|0|16.67|7.99|418|0|16.67|5.35–8.95|
|done|39|0|16.67|7.99|741|1|33.34|5.35–8.95|
|handsHold|22|0|16.67|7.99|418|0|16.67|5.35–8.95|
|handsHeld|22|0|16.67|7.99|418|0|16.67|5.35–8.95|
|handsLocked|20|2|50.00|7.99|418|0|16.67|5.35–8.95|
|handsStop|22|0|16.67|7.99|418|0|16.67|5.35–8.95|
|handsStopped|22|0|16.67|7.99|418|0|16.67|5.35–8.95|
|login|22|0|16.67|7.99|418|0|16.67|5.35–8.95|
|ready|126|0|16.67|7.99|2381|7|50.00|5.35–8.95|
|flight|17|2|50.00|7.99|325|36|50.00|5.35–8.95|
