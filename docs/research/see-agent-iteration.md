# How agents used the recording CLI

The earlier walkthrough audit reconstructed a timed transcript with a script. A separate reviewer decoded video to identify a brief reversal of motion. Both were useful baselines for choosing tasks. No private imagery or transcript is included here.

## What changed after each pass

1. A fresh agent investigated a remark about a possible race condition. The timeline and event list led it to the actual click roughly nine seconds earlier. It identified the intermediate loading states and distinguished observation from cause. It had to convert seconds into minutes. Use one clock for events and panels.
2. Another agent found the logo reversal with a 40 ms sampling interval after 100 ms sampling missed it. It overlooked the consecutive frame option and converted pixel positions into percentage crops by hand. Put the frame command in the overview and skill, and give mark crops as reusable arguments.
3. A fresh agent found adjacent frames showing the reversal at three different moments via the CLI alone. A second reviewed two short recordings, including the progression of a subtitle. It noticed the initial app was unknown for a fraction of a second. Report the first observation with its time instead of guessing.

## Checks

Run `scripts/test.sh`. The synthetic movie has a frame every tenth of a second. Check the next page starts at 1.600 seconds after the first 16 frames. Presentation timestamps require mapping through the movie edit list. Compare `see REC 19..20 --frames` and its continuation with presentation times from an independent decoder. On the long recording all 28 timestamps matched within half a millisecond including the frame held at the start.

For three recordings, compared whitespace-separated words in the timeline against the stored text. All 18, 36 and 1,625 words survived in order. With the same folder paths, o200k_base text counts for the overview changed from 350 to 221, 506 to 328 and 3,006 to 3,098. Counts exclude images and subsequent calls. These are small exploratory trials, with no claim of general speedup or exhaustive detection.

Time rows describe proximity. A speaker can explain something after the screen changes. A mark is a geometric candidate. Its suggested crop includes a margin and may miss the intended object. Short intervals can expose motion but cannot identify its cause. The original compressed video, including baked-in ink, remains the resolution limit.
