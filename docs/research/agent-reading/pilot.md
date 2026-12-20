# Pilot evidence

Tested. Seconds include startup. Token totals are input including cache, then output. C = Claude, A = Codex Astra, S = Codex default. Tool sequences omit Codex exec wrappers. In condition names 1 means a project skill was present. Empty Gemini responses excluded.

|Run|Agent|s|In/out|Tools|Answer opening|
|---|---|---:|---|---|---|
|full|C|7.5|74646/167|Read|52PJSN 3KRU7S K2VJ79 36KZ6X RDPV78 R5J3TA ?  The last string is too small to read rel|
|full|S|11.1|52666/215|view_image|text 52PJSN 3KRU7S K2VJ79 36KZ6X RDPV78 R5J3TA ? |
|half|S|11.1|46534/249|view_image|text E52JRQ W3DA4P 2AQZH8 6AAT?N ?PA?QR ? ? |
|video|C|15.6|147766/920|ffmpeg Bash ls  Read|I couldn't view the video, so I can't tell you what flashes between statuses, the tin|
|half|C|9.9|73135/142|Read|1. E52JRQ 2. W3DA4P 3. 2AQZH8 4. 6AAT8N 5. 6PAH8R (unsure of some characters) 6. ? 7.|
|crop|C|5.8|72607/143|Read|1. 88BC4Z 2. XKVVUF 3. PNZ98T 4. QJBAQL 5. N6STHA 6. LES9XF 7. 63Z723 (the smallest l|
|crop|S|11.3|50319/275|view_image|text 88BC4Z XKVVUF PNZ98T QJBAQL N6STHA LES9XF ? |
|video|S|123.9|798830/3128|SKILL.md get_metadata shell video_view ffmpeg video_view video_view video_view ls  shell --help ffmpeg ffmpeg ffmpeg ffmpeg ffmpeg ffmpeg ffmpeg ffmpeg ffmpeg shell ffmpeg ffmpeg|RETRY 42 flashes between Saving and Saved from 1.233 to 1.333 seconds. The tiny text |
|astrafull|A|11.5|48729/150|view_image|52PJSN 3KRU7S K2VJ79 36KZ6X RDPV78 R5J3TA ?W4XAR|
|astrahalf|A|11.6|46899/151|view_image|E52JRQ W3DA4P 2AQZH8 6AAT8N GPAHQR ? ?|
|astracrop|A|9.9|46403/155|view_image|88BC4Z XKVVUF PNZ98T QJBAQL N6STHA LES9XF 63ZT23?|
|astravideo|A|27.5|153326/601|SKILL.md get_metadata ffmpeg video_view video_view ffmpeg|- Flash: Saving → RETRY 42 → Saved - Tiny job code: K2F8 - Spoken words: “Violet trai|
|story-point-1|A|13.0|71229/175|SKILL.md view_image timeline|You circled XR-784.|
|story-point-0|A|13.3|72613/192|SKILL.md timeline view_image|XR-784|
|story-point-1|C|17.2|190758/729|ls  Skill Read timeline cysms Read|You circled XR-784.  At 1.5s, a zoomed frame shows the red oval around XR-784. XR-748|
|story-point-0|C|17.5|111119/850|ls  ffmpeg Read|You circled XR-784.  The timeline logs your stroke at 1.167–1.967s, and in the second|
|story-flash-0|C|15.0|150684/763|ls  ffmpeg Read ffmpeg|The flash is RETRY 42.  It's visible in the contact sheet (story.png) at 1.233s, in t|
|story-flash-1|A|11.8|71458/175|SKILL.md view_image timeline|RETRY 42|
|files-point-0|C|11.2|117820/532|ls  timeline Read Read Read|You circled XR-784, the middle of the three IDs on the Account settings screen.  The |
|files-point-0|A|12.1|74010/183|SKILL.md view_image|XR-784|
|story-flash-1|C|18.2|227331/849|Skill Read timeline cysms cysms Read|The text that flashes between "Saving" and "Saved" is RETRY 42, in all caps with a sp|
|story-flash-0|A|28.1|175734/565|SKILL.md timeline get_metadata ffmpeg video_view ffmpeg|text RETRY 42 job K2F8 |
|files-point-1|A|12.4|74956/190|SKILL.md timeline view_image view_image view_image|XR-784|
|files-flash-0|A|11.3|68548/161|ffmpeg view_image view_image view_image|RETRY 42|
|files-flash-0|C|11.9|117847/512|ls  timeline Read Read Read|The text that flashes between "Saving" and "Saved" is RETRY 42, in all caps.  On the |
|files-point-1|C|17.2|246040/868|Skill ls  Read Read Read cysms Read|You circled XR-784.  The "Account settings" screen lists three similar IDs: XR-748, X|
|files-flash-1|A|13.1|75203/191|SKILL.md timeline view_image view_image view_image|RETRY 42|
|files-flash-1|C|16.5|154857/778|Skill ls  Read Read Read|The text that flashes between the two states is RETRY 42, in capitals with a space be|
|tool-point-1|C|17.2|188665/843|Skill cysms cysms Read Read|You circled XR-784.  The recording logged one circling stroke, from 1.17s to 1.97s, c|
|tool-point-0|A|24.5|173007/468|ffmpeg SKILL.md get_metadata video_view ffmpeg|XR-784|
|tool-point-1|A|17.7|119255/301|SKILL.md cysms cysms ffmpeg|XR-784|
|tool-point-0|C|29.3|258551/1166|ls  ffmpeg Read ffmpeg ffmpeg ffmpeg ffmpeg|I couldn't read the ID. Extracting a frame from the recording needs ffmpeg, and the s|
|tool-flash-0|C|20.3|258602/1197|ls  timeline Read Bash ffmpeg ffmpeg Read|I can't tell you what flashes yet. I haven't seen any frames of the recording.  - Tim|
|tool-flash-0|A|15.2|97399/248|ffmpeg ffmpeg ffmpeg|RETRY 42|
|tool-flash-1|C|25.7|346087/1073|Skill cysms cysms timeline cysms Read cysms Read|The text that flashes is RETRY 42.  The screen reads "Saving" until about 1.19s. "RET|
|tool-flash-1|A|24.6|169250/457|SKILL.md cysms cysms cysms ffmpeg ffmpeg| RETRY 42 job K2F8 |
|pairs-point-1|C|12.6|111265/504|Skill Read Read|You circled XR-784.  The circle appears from about 1.17s to 1.97s around the middle o|
|pairs-point-0|A|15.5|96190/255|ffmpeg timeline view_image ffmpeg|XR-784|
|pairs-point-0|C|16.5|150646/763|ls  ffmpeg Read ffmpeg|I couldn't run the frame check: the command needed approval and this session is non-i|
|pairs-flash-0|C|12.9|110740/650|ls  timeline Read|The text that flashes between "Saving" and "Saved" is RETRY 42.  In the storyboard, t|
|pairs-point-1|A|19.9|146553/334|SKILL.md view_image timeline cysms ffmpeg|XR-784|
|pairs-flash-1|A|11.1|71272/148|SKILL.md view_image|RETRY 42|
|pairs-flash-1|C|15.1|187556/702|Skill Read Read cysms Read|The text that flashes is RETRY 42.  The screen reads "Saving" at 0.000s and "Saved" a|
|pairs-flash-0|A|23.3|148723/497|SKILL.md timeline ffmpeg ffmpeg ffmpeg ffmpeg ffmpeg|RETRY 42|
|frames-point-0|A|11.5|72353/150|ffmpeg view_image|XR-784|
|frames-point-1|A|12.0|72589/173|SKILL.md view_image view_image|XR-784|
|frames-point-0|C|12.1|117835/486|ls  timeline Read Read Read|You circled XR-784, the middle one of the three IDs.  The red circle in the 1.167s fr|
|frames-point-1|C|13.4|197625/659|Skill ls  Read Read Read|You circled XR-784, the middle one of the three IDs on the Account settings screen.  |
|frames-flash-0|C|11.8|117869/602|ls  Read Read Read Read|The text that flashes between the two states is RETRY 42, in all caps.  The recording|
|frames-flash-0|A|12.1|72367/155|ls  view_image|RETRY 42   job K2F8|
|frames-flash-1|C|11.9|155032/655|Skill ls  Read Read Read|The text that flashes between the two states is RETRY 42, in all caps.  - 0.000s: the|
|frames-flash-1|A|12.8|74987/183|SKILL.md view_image view_image view_image|RETRY 42|

## Shared bench follow-up · tested

Run from repository root

```sh
python3 experiments/harness/bench.py --agent claude --agent codex:gpt-6.3-astra \
  --fixture pointed-button --fixture sidebar-flash \
  --condition experiments/conditions/astra-frames --unprompted --jobs 4 --out /tmp/astra-bench
```

For the second run a temporary condition kept the same paste, bin and preparation and omitted SKILL.md. This harness injects the skill text. It does not test discovery. The grader was GPT-6.2 Sol. Counts are those reported by the bench. Codex wrappers can hide individual image calls. These times exclude staging and grading.

|Agent|Skill text|Fixture|Verdict|Seconds|In/out|Calls|
|---|---|---|---|---:|---:|---:|
|Claude|yes|button|right|11.71|36855/799|3|
|Claude|yes|sidebar|right|21.81|79955/1591|6|
|Astra|yes|button|right|11.49|58347/178|1|
|Astra|yes|sidebar|right|12.10|62283/258|2|
|Claude|no|button|right|15.55|45352/1223|4|
|Claude|no|sidebar|partial|25.47|69252/1803|6|
|Astra|no|button|right|15.41|69651/335|3|
|Astra|no|sidebar|right|23.15|101262/572|9|

Claude used cysms . grid 12.2 12.7 6 with the skill. Without it Claude wrote FFmpeg and Python to measure the sidebar. It named the previous filter while describing the click, and missed the destination in the graded request. It still identified the collapse and recovery. The grade is stricter than a motion-only test.

Pilot reproduction notes. Redirect probe.py stdout to /tmp/astra-probes.out. Repeat with the Astra model and prefix the run names with astra for /tmp/astra-model.out. Redirect trial.py story files tool, trial.py pairs and trial.py frames separately to /tmp/astra-{trial,pairs,frames}.out. Run python3 results.py. The original pilot preceded the adapter's memory cap and the CLI timestamp correction. Raw provider logs can include local paths or tool configuration and stay outside the repository.
