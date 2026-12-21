# Candidate A · evidence for discussion

This is a test candidate against `46d58a6`. The target of two tool steps
and a fivefold reduction in agent time and tokens has not been demonstrated.

## What prompted the changes

**Trace** means the owner's recorded session or the coordinator's walkthrough.
**Measured** means a recorded trial or a local check. **Guess** means an
expected effect. The proposed changes came from the coordinator's brief.

| Change | Behavior and evidence |
| --- | --- |
| Move JSON and cache to data/, remove duplicate transcript.txt | **Trace.** A reader listed files and read four overlapping text sources before opening two PNGs. **Guess.** One visible brief stops that detour. The reader can still explore data/. |
| Numbered speech and actions next to paths, one issue line, one example | **Trace.** Matching an event list to a separate picture list cost another lookup. **Guess.** Telling a reader the brief is complete leads to one batch of image reads. |
| Roughly one picture per six seconds, 1–12, favor drawing and speech, spread estimates | **Trace.** Eight early clicks crowded out 22–55 s. **Measured on copies.** Five frames now fall inside that gap. Three pictures became one on the short take. **Guess.** Those are the right pictures and count. |
| Time, number and sentence below native pixels, ring removable with caption | **Owner request.** Subtitles with an off switch. **Measured.** [Legibility tests](image-legibility.md) found occlusion errors and lost detail in sheets. **Guess.** A strip saves cross-referencing and the chosen size works across clients. Estimated words can describe the wrong instant. |
| Skill asks for README, then listed images together, no data/, CLI for gaps | **Trace.** The slow session did not load a skill. **Measured.** [Project skills](matrix.md#what-the-readers-did) were picked up in the baseline. **Guess.** This wording or a second Gemini install location changes T3 behavior. A temporary-home test verifies file installation only. |

## Old verbs and what actually ran

I checked all 816 [trial rows](../../../experiments/results/results.jsonl).
Counts are distinct rows containing a literal command in Bash, commandExecution
or run_command arguments, including compound shell commands. I checked both
`cysms VERB DIR` and `cysms DIR VERB`. These were prototype trials with
different tools available. A call need not have succeeded. Zero means no
observed use of that verb in these trials. It does not establish lack of need.
The [pilot](pilot.md) often records only “cysms”, without its arguments.

| Removed verb | Job in 46d58a6 | Observed trials and evidence |
| --- | --- | --- |
| show | Read or grep the timeline | 0. Row 253 piped a bare directory invocation to grep. |
| status | Check movie and index readiness | 0. Shell git status calls excluded. |
| frame | Extract exact times or IDs, crop, compare, hide ring | 140. 68 verb first, 72 folder first. Rows 18, 36 and 4. |
| grid | Find a moment with evenly spaced thumbnails | 49, all folder first. Rows 30 and 45, also [pilot](pilot.md#L83). |
| motion | Find change peaks or a before/during/after strip | 10, all with --strip. Rows 59, 202 and 241. |
| clip | Export a span as video or audio | 0. Native movie reads are separate. |
| words | List timed words | 0. Reading transcript files is separate. |
| audio | Export the microphone track | 0. No standalone audio command observed. |

Prototype `look` and `strip` also appeared. I did not count those as uses of
other verbs. The [matrix help](matrix.md#cli) describes options, not usage.

## What the candidate syntax assumes

| Form | Underlying task and evidence |
| --- | --- |
| No arguments, path, dot, latest or library name | Listing and path resolution largely carried over. **Guess.** A reader needs to find a take without the pasted path. |
| REC | **Measured.** A bare path was used to summarize a recording, including row 253. **Guess.** Readers will discover this before listing files. |
| REC seconds, m:ss or '#3' | **Measured.** Row 36 requested a specific second and row 18 used named targets. **Guess.** Omitting frame, accepting a clock or quoting a numbered moment is easier. |
| REC time pointer or X,Y,W,H | **Measured.** Rows 18 and 36 requested focus and a box. **Guess.** Positional crops are clearer. The old paired comparison has no direct equivalent. |
| REC start..end | **Measured.** Grid and motion were used. **Guess.** Separate evenly spaced images can replace a sheet or change peaks. They can miss flashes. |
| REC phrase | **Guess.** Returning speech times will save readers from searching the transcript. |
| --plain | **Measured.** Readers asked for clean crops, including row 18. **Guess.** One switch should hide both ring and caption. |
| --video | **Measured.** Some readers [tried movies](matrix.md#neon-reads-short-video-directly). **Guess.** They will request an excerpt through this flag. |

## What would count as evidence

Watch fresh readers with and without a skill start from the same pasted path.
Record their first command before help, wrong guesses, retries, approvals,
extra file reads, number of turns to the first useful image and time to a
correct answer. Compare tokens and correctness on the same tasks, including
a late correction, small covered text, two similar targets, a short flash
and a long take with delayed timings. Separate readers who never need a CLI
from readers who need one and fail to find it. Check whether the images
actually opened together and whether the answer honored the last correction.
