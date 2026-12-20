# Jobs, failures and one-step evidence

Design guesses except where marked tested. One step means one useful view. A shell returning a filename still needs an image reader.

|Question|First useful view|How it can go wrong|
|---|---|---|
|What is happening?|Opening, changed and final full frames|A final frame hides how the state arose|
|What did I circle?|Frame while ink is complete plus the preceding clean view|Ink covers the label. First changed frame may show only a dot|
|Which ID?|Native crop including adjacent rows|Tested. Half-size transcription confused short strings|
|What flashed?|Frames where a region changed and changed back|Tested. Even 16 samples skipped three frames|
|How did it move?|Same box over a short dense grid with actual timestamps|Repeated samples of one frame exaggerate duration|
|Move this there|Ordered utterances, pointer pauses and before/after positions|A click can navigate away. Save the preceding display too|
|Compare two versions|Two endpoints in one grid with identical bounds|After display changes, pixel coordinates lose meaning|
|Which corrections stand?|Timed clauses in order grouped by display and quiet gaps|An isolated matching word can resurrect a canceled instruction|
|No drawing or speech cue|Largest local changes through the entire recording|Pointer-only ranking ignores keyboard or automatic effects|

**Guessed implementation.** During capture keep video presentation times, display transforms, physical pointer samples, clicks and ink. Use one monotonic clock. Reduce each frame to a luma thumbnail and keep local differences. Ignore pointer-sized noise only for ranking. A small region returning to its earlier appearance after a few frames should outrank sustained scrolling. Save start, end and a time-distributed selection. Preserve the video when ranking misses. No raw key values, window titles or accessibility dump by default. They can duplicate sensitive text and add permissions.

At release publish the transcript and directory. Finish selected images in the background. Search timed speech with ordinary text tools. Partition long speech at pauses and display changes, retaining absolute time and corrections. Test local OCR lazily on a selected box if agents still misread. Keep recognizer confidence separate from visual evidence. Avoid full-screen OCR indexing until repeated lookup wins on real tasks. Difference masks help choose moments but remove the stable context needed to name a control. On-demand grids keep that context. None of these ranking or cost hypotheses has been validated on a long, busy desktop.
