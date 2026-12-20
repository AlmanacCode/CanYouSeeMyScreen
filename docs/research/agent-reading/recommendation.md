# Give the agent a few full frames first

**Recommendation, provisional.** Save the whole movie and a few timestamped PNGs of what changed. Put them where a directory listing reveals them. Let the agent ask for arbitrary details. This won both short tasks without requiring shell permission, a working video plugin or a skill.

## Tested

Two 3-second synthetic recordings. One circle between transposed IDs and one unmarked 100 ms flash. Each row covers Astra and Claude Code, each question with and without a project skill. Correct means the exact requested string was recovered. Times are median wall seconds, including startup. One run per cell. [All runs](pilot.md) · [Agent capabilities](how-agents-operate.md) · [Other jobs](jobs.md)

|What was available|Correct|No skill|Skill present|
|---|---:|---:|---:|
|Movie + timeline + CLI|6/8|22.4 s|21.2 s|
|One sheet with detail|8/8|16.3 s|15.1 s|
|Sheet with larger detail|8/8|16.0 s|13.9 s|
|Full PNGs|8/8|11.6 s|14.8 s|
|Full PNGs, shorter instructions on when to stop|8/8|12.0 s|12.4 s|

The last two rows use identical files. The no-skill repeat shows normal run variation. The strongest evidence is the difference in work required. The precise timing advantage needs replication.

* Claude without the skill, movie only — “I haven't seen any frames of the recording.” Its shell needed approval for FFmpeg. Codex also hit a Python dependency failure and recovered with FFmpeg. Both confound the timing.
* Claude with the CLI — “The 16-frame sample across the whole 3-second recording missed it”. A second dense grid recovered RETRY 42. Three selected PNGs exposed it immediately.
* Astra on a bare MP4 — “I used Video Understanding to inspect individual frames at 30 fps and listen to the audio”. It got all answers in 27.5 s. That plugin can upload media. Keep extraction local.

**Shared bench follow-up.** On the button and sidebar glitch, the winning layout got 4/4 with injected instructions, 3 right and 1 partial without. Claude saw the collapse but omitted the destination filter. These were separate, more realistic fixtures. The other layouts have not yet faced them.

## Exact proposed handoff

```text
Which exact ID did I circle?
Here's my screen recording:
~/Movies/CanYouSeeMyScreen/7K3Q/
```

Inside that directory save screen.mp4 with microphone audio, timeline.txt and 0.000.png, 1.167.png, 1.967.png. The numbers are seconds from recording start. Use the [exact sample, commands, help and storage model](../../drafts/agent-reading/astra/README.md) for A with the [revised skill](../../../experiments/conditions/astra-frames/SKILL.md). The timeline pairs timed utterances with display changes, clicks and ink bounds. Omit raw keystrokes. The shared bench adds a transcript copy for its own reader. Leave it out of the app.

1. While recording, track thumbnail changes everywhere. Include quiet intervals and short changes that reverse. Mark completed strokes and clicks on the same clock. Retain up to twelve useful frames across the duration. The pilot tested simple change selection. Ranking on busy screens remains a guess.
2. At release publish the transcript and folder immediately. Finish the movie and selected PNGs asynchronously with atomic file replacement. The CLI should say when media is still finalizing. Do not let a late writer recreate a deleted recording.
3. On demand use `cysms DIR` for the timeline, `frame 1.5 --box 600 400 300 200` for native detail, `grid 1 2 6` for motion, `words` or `audio` for speech. Media commands print a path to open. Store derived images under views/ in the same folder. Swift startup and clipboard latency remain unmeasured.

**Estimated storage** at 4 Mbps video plus audio, events and 3/8/12 PNGs is 6.6 MB for 10 s, 34.6 MB for a minute and 159 MB for five minutes. Count actual bytes including views. Default Never. Optional 1, 7 or 30 days deletes the entire folder and invalidates old pastes.

**Open evidence.** Gemini CLI needs sign-in. Run the complete cross-agent matrix including corrections, long motion and multiple instructions. Check out-of-workspace access, actual model image ceilings, the race immediately after release and the cost of rapid scrolling. Neither native OCR nor accessibility capture earned a default place in this pilot.
