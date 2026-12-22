# CLI field notes from the input regression

| Task | What got in the way | What would help |
| --- | --- | --- |
| Compare the two takes in the same minute | Folder names alone did not identify duration, engine, mode or interruption. I used directory order and system logs. | Compact list with duration, result, provider and reason for stop. |
| Check why the cursor vanished | The brief jumped from 2.85 s to 15.78 s during the complaint. The frames favored the ends of drawings. | Show gaps, display transitions, pointer sample gaps and motion without ink. Provide a contact sheet across a specified interval. |
| Check whether Shift stopped recording | The recording and phrase search cannot explain a stop. I correlated separate system logs by hand. | One recording-scoped diagnostic command with relative times, input health, stop reason, provider handoff and paste outcome. Never log typed keys. |
| Compare live feedback with saved video | The saved movie deliberately excludes the outline and status pill. A good movie cannot establish a responsive HUD. | State which layers are excluded and offer live presentation timing in diagnostics. |
| Pin down the desktop-switch comment | Phrase search for “changing my desktop” gave just `16.380`. I had to separately inspect the surrounding words, display samples and frames. | An optional context view with the matched text and before/after frames, preserving the scalar default for scripts. |
| Distinguish a rest from a stall | Repeated stationary samples are removed from events. A gap alone cannot prove a stall. | Report the widest interval between live observations before compaction, independently of cursor motion. |
| Check several trial recordings | Comparing providers and out-of-bounds points required a custom JSON loop. | A read-only batch check of recording integrity and per-display pointer bounds, with structured output. |
| Diagnose a recording link attached to the wrong message | The short take was valid. The next take held the intended three minutes. I had to compare message paths, lengths and helper delivery in separate tools. | Include neighboring takes, durations and the last verified paste outcome in diagnostics. Flag a clipboard conflict without storing clipboard text. |
| Investigate blank Recordings tiles | Opening a CLI frame succeeded even while the grid in the video was blank. | Distinguish saved frame availability from a successful in-app thumbnail render. |
| Check whether Copy changed after the click | A 12-second take listed 12 drawing moments and five clicks. Phrase search returned 6.147. The pointer view at 5.277 showed the library beneath the excluded tray. A two-second span returned three opaque cache paths. | Offer a before/during/after strip labeled by click time, surface excluded-layer warnings, and include the matching spoken sentence. A missing layer needs capture support or a separate screenshot. |

## 0.2 retest

Phrase and time queries with --context now return nearby words, stroke samples, display transitions and bounds warnings. The desktop-change query surfaced 53 invalid pointer samples out of 185. It still took multiple image reads to compare changes. The default brief for a 182-second take spent all 12 frames in the first 16.3 seconds. The seven-minute setup take spent all 12 in the first 38.3 seconds. Both show how chronological coverage can disappear when early drawing events consume every slot.
