# Three competing recordings

All specifications are guesses. Pilot outcomes are [tested separately](../../../research/agent-reading/pilot.md). These designs share the same retrieval interface so the experiment isolates what the agent gets before running a command. The implementation is [here](../../../../experiments/probes/cysms). All paths below are relative to ~/Movies/CanYouSeeMyScreen/7K3Q/.

## Shared sample and interface

Paste exactly

```text
Which exact ID did I circle?
Here's my screen recording:
~/Movies/CanYouSeeMyScreen/7K3Q/
```

Every design saves screen.mp4 (video plus microphone track) and timeline.txt. The latter is the only text file in the pilot folder, including its trailing newline.

```text
0.000–3.000 Which exact ID did I circle?
Events
1.167–1.967 stroke x=670 y=460 w=130 h=75
```

The bench adapter additionally writes transcript.txt containing the first sentence alone followed by newline for the harness. No README, shell script or skill inside the recording. Agents see ordinary files even if installation failed. The actual SKILL.md for each design is linked below, verbatim.

All three use this exact `cysms --help` output

```text
cysms DIR [map | frame SEC | grid START END N | audio | words] [--box X Y W H]
Default map prints the timeline. Times in seconds. Grid takes 2..16 inclusive
samples, endpoints included. Box uses video pixels. Media prints one path.
Open that path with an image or audio tool. Words prints timed speech.
```

* No arguments or --help prints the above. DIR alone or map prints timeline.txt. words prints everything before Events. audio prints the absolute screen.mp4 path containing audio. No duplicate audio file. For audio-only viewers a future extraction would need a separate file.
* frame 1.5 --box 600 400 300 200 returns one native crop. grid 1 2 6 returns one three-column PNG. Each tile fits 480×270, with a time below. Both print a single absolute path plus newline, e.g. /tmp/demo/views/0123456789abcdef.png. Filename is the first 16 hex characters of SHA-256 over the prototype's argument list representation. views/ appears only after extraction. --box goes last, only for image operations. Coordinates start at upper left.
* Exit 0 success. Exit 2 invalid command, range or bounds. Exit 1 file or decoder failure. Errors go to stderr. Time range is [0,duration). The corrected probe selects the frame displayed at the requested second and labels its presentation time. The original pilot sought forward to the next frame. The probe scans presentation times then seeks per tile. For Swift use a single sequential decode per range and video timestamps. No Swift startup claim.

## A · Files first

```
screen.mp4
timeline.txt
0.000.png
1.167.png
1.967.png
```

[Skill A](../../../../experiments/conditions/astra-files/SKILL.md) and [revised skill](../../../../experiments/conditions/astra-frames/SKILL.md). Without a skill, list and open the most relevant timestamped frames. Each is independent, full resolution and readable in parallel. Costs more disk. With many frames the agent may miss an event.

## B · Tool first

```
screen.mp4
timeline.txt
```

[Skill B](../../../../experiments/conditions/astra-tool/SKILL.md). Record streams and events only. No frame analysis or rendering until asked. Without a skill the agent can use its own video reader or extract frames. Tested failure when neither is allowed. Pays no preview cost for unused recordings.

## C · One visual document

```
screen.mp4
timeline.txt
story.png
```

[Skill C](../../../../experiments/conditions/astra-story/SKILL.md) and [revised skill](../../../../experiments/conditions/astra-pairs/SKILL.md). Open story.png once with or without a skill. One row per change, chronological, scene on left, changed area at native size on right. The revised version enlarges the center 240×135 to 480×270 and explicitly says both depict the same instant. Long sheets risk automatic shrinking. The transcript remains separately searchable.

## Work and storage

Design guesses. All write media while held, finish the transcript at release and publish the paste independently of preview work. A and C compare 480×270 luma thumbnails during capture. Pilot threshold was more than 60 pixels differing by over 32 gray levels from last selection. Render in the background. The short pilots had three changes each. The later adapter caps at three per quarter for memory. This is crude for movement. B skips this. All derive custom views lazily.

Decimal MB estimates. Assume 4 Mbps video + 64 kbps voice + 2 kB/s events. A budgets 0.5 MB per PNG. C budgets 0.1 MB per row. Assume 3, 8 and 12 selections. Excludes requested views. These are planning numbers, not measured compression rates.

|Layout|10 s|60 s|300 s|
|---|---:|---:|---:|
|A|6.60|34.60|159.00|
|B|5.10|30.60|153.00|
|C|5.40|31.40|154.20|

Tested via ls -l. On the nearly blank three-second ID clip the MP4 was 26,632 bytes, the three A PNGs totaled 95,298 and C added 29,048. Preview overhead can dominate static screens. Count actual folder bytes, including lazy files. Never delete by default. Apply selected retention to the whole folder and cancel pending rendering on deletion.
