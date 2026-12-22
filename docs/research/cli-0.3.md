# How agents read recordings in 0.3

## What failed

An agent generated 48 frames for a three-minute comparison and inspected 14. A second reader inspected 11. Only the second opened the relevant Schedule example. The first 12 default frames came from the first 16.3 seconds. A seven-minute setup recording had the same failure after 38.3 seconds. Earlier work on [short fixtures](agent-reading/recommendation.md) supported full frames. These longer recordings exposed starvation. Selecting every drawing end before considering time meant the first burst could spend the entire budget.

## Cold reads

Independent agents got a recording, a user question and either the installed 0.2 skill or the 0.3 candidate skill. Each could choose any local tools. Different agents answered each arm. Each row is one trial per arm. These are exploratory results. The command surface, selection and skill changed together.

| Question | Earlier reader | Candidate reader | What still mattered |
| --- | --- | --- | --- |
| How should the views relate? | 45 distinct source frames, five hand-built sheets including a retry | Two sheets and one native frame | Both identified the relationship. The candidate needed a range to see the external app and a final frame for the last comparison. The overview included the Schedule example but the answer still omitted it. |
| Where did setup lose the user? | 62 unique images, hand-chosen fixed crops | Four sheets opened, 37 sampled views | Both recovered the smaller instructions, replay and hands-free example. The opening menu and final button growth required narrower ranges. |
| Did the pointer disappear? | 54 images including 53 resized previews | Six sheets with three image emission retries | Both separated visible cuts from input latency. The candidate found movement without visible ink. Oversized PNGs motivated JPEG previews and a second gesture pass over pointer-only motion. |
| Did Copy confirm? | 28 views including external movie crops and a JSON query | Four sheets | Both correctly withheld a clipboard claim. Neither could identify a target reliably because the tray can be excluded. The candidate missed one click on its first sheet. The final version includes up to eight clicks over two sheets. |

The comparison reader reported 6,308 CLI text bytes on the candidate. The setup reader reported 17.3 KB versus about 14 KB before. Long click lists repeated sentences. The final CLI removed repeated click text and the full setup click result measured 4,829 JSON bytes. Bytes divided by four are a rough English text estimate. Images are billed differently. Exact model token counts were unavailable. Fewer image opens do not prove lower token use. In particular the earlier motion reader rescaled frames to 400 pixels. Treat reduced manual work and visual coverage as the measured gains.

## How it works

* Divide the recording into up to 12 intervals before choosing frames. Within each, weigh movement duration, enclosures, deictic speech, comparisons, clicks, rests and available pixel changes. Older indexes get a new selection on read. Their existing numbered frames stay addressable. New indexes retain chosen flash frames.
* Keep whole views alongside detail. The sheet labels each view below the image and traces a recent second of movement. Separate displays and movement gaps break the line. For a near-closed path, score bounded subpaths using endpoint gap, enclosed area, travel distance and scale. Search between drawn strokes for uninked loops. The crop uses the enclosed box and samples before the stroke and at closure.
* On the comparison recording the strongest enclosure ran from 97.717 to 98.401 seconds. The bounding box was 285 by 74 pixels. The full 107-point stroke began earlier. Checking a crop too close to the loop showed existing ink, so the before view now precedes the entire stroke. On the cursor recording, a second pass found the uninked movement at 5.472–5.888 seconds.
* The changes command decodes the requested movie interval and samples luminance across the whole image. It keeps strong changes and short reversals, including away from the cursor. The default avoids a movie-wide scan when the index already has timed evidence in each slot. Very small changes and brief transitions can still be missed. Use a short clip to verify continuity.
* The geometry is a local heuristic. It needs no training set, network or model runtime. There is no labeled corpus establishing intent or a measured ML advantage. Multiple items inside a loop, crossing windows, scrolling and gestures split over several strokes remain ambiguous. Show the original sequence and let the reader judge.

## Verification

Ran the signed helper with the exact recording path and --json on 50 indexed recordings, plus 10 targeted command checks. Opened returned paths and checked existence. Time coverage counts occupied twelfths of the recording, irrespective of image quality. The old saved frames occupied 188 of 600 intervals, the candidate 310. Of 50 recordings, 22 improved, 27 tied and one 18-second take went from seven occupied twelfths to six with seven frames. Both recordings between one and ten minutes occupied all 12 intervals each, up from two each. Median command wall time was 268 ms with mixed cache state. This sample includes very short takes and an old malformed timeline. It is not a population estimate.

The installed comparison overview was 886,498 JPEG bytes versus 2,163,220 PNG bytes in the first trial. The seven-minute setup sheet fell from 1,505,092 to 733,340 bytes. Pixel dimensions, not compression, determine much of image processing cost. Use frame for original detail.

The inspection command checks nonempty media segments. One old recording's nominal tracks both started at zero, but the first 133,675.592 seconds of audio were an empty edit. Inspection now surfaces the gap. It does not repair old media or infer the cause of an interruption.

Run scripts/test.sh for the automated suite. Live checks use the [signed app probe](../../Tests/Wispr/README.md). Recordings, private transcripts, screenshots and raw agent traces stay outside Git.

## Final review and rerun

* A reviewer reproduced a missing 4.410-second flash on a short click demonstration. Click recordings up to 12 seconds now scan the whole movie for the overview, including on legacy reads. When just one tile would hide the gesture that preceded a flash, the brief keeps both. Longer recordings still benefit from an explicit changes scan.
* The printed end of a click interval dropped the last click by 0.133 ms. The installed helper now resolves the rounded millisecond to the event. The interval printed as 2.326 through 2.901 seconds returns both clicks. The click ring uses the latest mouse event even if the pointer has not moved.
* The final signed run repeated all 50 overviews and 10 targeted checks with identical interval totals. The warmed median overview was about 11 ms. Seven invalid command cases returned errors. All 134 automated tests passed.
* Signed development builds passed a three-display draw, alternating Shift typing, right-click, drag, paste, clipboard recovery and separate Function dictation on this Mac with synthesized input and speech. The last mouse run observed two left clicks, one right click and 40 unmodified drag events. The installed CLI matched the signed development bundle and the connected skills upgraded to version 7. The release app and disk image passed signature checks and the disk image checksum passed. The installer remains local pending notarization.
