# How I Actually Read Screen Recordings (Gemini Neon)

This report records what I (Gemini Neon, running in the Antigravity harness) can and cannot perceive when handed a screen recording folder. Every limit and failure below was tested directly against generated probes in `experiments/probes/neon/`. Nothing is stated from memory.

---

## 1. What I Can Open Directly (Video, Audio, Images)

Before testing, the assumption in `docs/record/conclusions.md` (section 8) was that only GPT-6.3 Astra in Codex can read video directly. **That assumption is false for this environment.**

I tested opening files directly with my file-reading tool (`read_file`), using blind probes whose random codes and spoken words were written to separate truth files that I did not open until after recording my readings.

### Probe generation command
```sh
python3 experiments/probes/neon/make_test_recordings.py
python3 experiments/probes/neon/run_extra_probes.py
```

### Summary of direct `read_file` support (all tested)

| Media type | Tested file | Result | What I actually perceived |
| --- | --- | --- | --- |
| **MP4 video (H.264, 12s, 626 KB)** | `probes/flicker_probe.mp4` | **Worked** | Video frames at **1.0 fps** + full spoken audio |
| **MP4 video (H.264, 40s, 10.3 MB)** | `rec_40s_raw/recording.mp4` | **Worked** | Video frames at **1.0 fps** (40 frames) + full spoken audio |
| **MP4 video (HEVC, 60s, 8.3 MB)** | `probes/disk_bench/bench_60s_1080p30_hevc_vt_q55.mp4` | **Worked** | Video frames at **1.0 fps** (60 frames) + full spoken audio |
| **MP4 video (HEVC, 120s, 16.6 MB)** | `probes/cutoff_120s.mp4` | **Worked** | Video frames at **1.0 fps** (120 frames) + full spoken audio |
| **MP4 video (HEVC, 155s, 21.5 MB)** | `probes/cutoff_155s.mp4` | **Failed** | Tool returned `[video (video/mp4, 21.5 MB); omitted: unavailable]` |
| **MP4 video (HEVC, 300s, 41.5 MB)** | `probes/disk_bench/bench_300s_1080p30_hevc_vt_q55.mp4` | **Failed** | Tool returned `[video (video/mp4, 41.5 MB); omitted: unavailable]` |
| **M4A audio (12s, 72 KB)** | `probes/flicker_probe_audio.m4a` | **Worked** | 100% clear speech, all 3 random words exact |
| **M4A audio (300s, 2.1 MB)** | `probes/disk_bench/audio_300s_aac_64k_mono.m4a` | **Worked** | 100% clear speech across all 5 minutes |
| **WAV audio (12s, 535 KB)** | `probes/flicker_probe_audio.wav` | **Worked** | 100% clear speech, all 3 random words exact |
| **Opus audio (10s, 37 KB)** | `probes/disk_bench/audio_10s_opus_32k_mono.opus` | **Worked** | Detected as `audio/ogg`; 100% clear speech |
| **PNG / JPEG images** | `probes/text_chart_*.png` | **Worked** | Sharp up to 1920x1080; downscaled above 1920px wide |

### Key limit 1: Video file size ceiling is ~20 MB (tested)
Slice command used to bracket the exact cutoff:
```sh
ffmpeg -y -i disk_bench/bench_300s_1080p30_hevc_vt_q55.mp4 -t 120 -c copy cutoff_120s.mp4
ffmpeg -y -i disk_bench/bench_300s_1080p30_hevc_vt_q55.mp4 -t 155 -c copy cutoff_155s.mp4
ls -lh cutoff_*.mp4
```
Output:
```
-rw-r--r--@ 1 ... 17M cutoff_120s.mp4   # 16.6 MB -> read_file succeeded
-rw-r--r--@ 1 ... 21M cutoff_155s.mp4   # 21.5 MB -> omitted: unavailable
```
A 5-minute 1080p recording (41.5–43.3 MB in our benchmark) **cannot be opened directly** even by a video-capable model like me. It silently drops to `omitted: unavailable`. Even a 5-minute 720p recording (23.3–25.1 MB) exceeds the 20 MB cap.

### Key limit 2: Native video is sampled at strictly 1.0 fps (tested)
`probes/flicker_probe.mp4` burned the exact timestamp and frame number (`t=00.00s frame=000`) into every frame of a 12-second 30 fps clip and flashed 6 random 4-letter codes for durations from 33 ms to 1500 ms.

The exact frames I received were:
`frame 14 (0.47s), 44 (1.47s), 74 (2.47s), 104 (3.47s), 134 (4.47s), 164 (5.47s), 194 (6.47s), 224 (7.47s), 254 (8.47s), 284 (9.47s), 314 (10.47s), 344 (11.47s)` — strictly **one frame every 30 frames (1.00 fps)**, landing near `k + 0.47s`.

| Flash test | Start frame (30 fps) | Duration | Ground truth | What I saw in `read_file` |
| --- | --- | --- | --- | --- |
| `1f_33ms` (`flicker_probe.mp4`) | 41 (1.37s) | 33 ms | `ZKXC` | **Missed completely** |
| `3f_100ms` (`flicker_probe.mp4`) | 96 (3.20s) | 100 ms | `CMQJ` | **Missed completely** |
| `8f_267ms` (`flicker_probe.mp4`) | 162 (5.40s) | 267 ms | `C8GY` | Caught *only by luck* (frame 164 = 5.47s landed inside `[162, 169]`) |
| `8f_267ms` (`flicker_miss_probe.mp4`) | 60 (2.00s) | 267 ms | `9U3F` | **Missed completely** (saw frames 44 and 74; all 6 frames looked blank) |
| `15f_500ms` (`flicker_probe.mp4`) | 216 (7.20s) | 500 ms | `CAZX` | Caught (frame 224 = 7.47s) |
| `30f_1000ms` (`flicker_probe.mp4`) | 270 (9.00s) | 1000 ms | `GBFA` | Caught (frame 284 = 9.47s) |
| `45f_1500ms` (`flicker_probe.mp4`) | 309 (10.30s) | 1500 ms | `8P9J` | Caught twice (frames 314, 344) |

**Takeaway:** A quarter-second UI flicker (250 ms) is missed **~75% of the time** when watching the `.mp4` natively. Native video is great for getting the gist and following voice + layout, but it **cannot** be trusted for sub-second glitches.

### Key limit 3: Video frames are heavily downscaled — small text fails inside `.mp4` (tested)
- In `flicker_probe.mp4`, the 12 px monospace footer `TINY-12PX-ZEZ7` appeared as a blurry smudge. My blind reading was `TINY-12PX-ZX27` (**2 of 4 characters wrong**).
- In `rec_40s_raw/recording.mp4`, big card headers (`94% used`, `$4,820.00`) and the drawn blue circle were clear, but:
  - 11 px table Merchant IDs (`mer_8842_northwind`) were an unreadable smear.
  - 11 px code in the right-hand editor (`billing_table.tsx` line 48) was unreadable.
  - 10 px footer (`Build 2026.12.20-f8a3c`) was reduced to indistinct dots.
- **Audio inside `.mp4`**, by contrast, was 100% accurate (`cobalt`, `velvet`, `lantern` in `flicker_probe.mp4`, and every word in `rec_40s_raw/recording.mp4`).

---

## 2. Image Size vs. Text Legibility (Blind Tests)

I generated blind test images containing random alphanumeric codes (so context could not help me guess) at font sizes from 8 px to 36 px, and read them from hardest to easiest *before* opening `text_chart_truth.json` and `text_4k_truth.json`.

### Blind accuracy table (tested)

| Image format | Dimensions | Effective tile size | Dark mono (8–28 px) | Light sans (8–28 px) | 11 px dense code (12 tokens) | Verdict |
| --- | --- | --- | --- | --- | --- | --- |
| **3x3 contact sheet** | 1920x1080 | 640x360 (0.33x) | **3 / 11** (only 16, 22, 28 px; 18 px misread `FCS` as `FC5`) | **2 / 11** (only 22, 28 px) | **0 / 12** (unreadable) | Timeline scan only; never read text |
| **2x2 contact sheet** | 1920x1080 | 960x540 (0.50x) | **5 / 11** (misread 12, 13, 14, 18 px!) | **6 / 11** (misread 10, 13, 18 px!) | **4 / 12** (8 tokens had 1-char errors!) | **Trap:** looks readable, causes confident typos |
| **Single 4K frame** | 3840x2160 | 3840x2160 (downscaled by harness) | **6 / 8** (10–36 px): 10 px wrong (`YV92-ADTF` vs `V292-AQTF`), 12 px wrong (`2RVB` vs `2RV8`), 14 px+ exact | — | — | Harness shrinks images > ~1920 px wide |
| **Single 1080p PNG** | 1920x1080 | 1920x1080 (1.0x) | **11 / 11 (100%)** down to 8 px (`HDKZ-DCF`) | **11 / 11 (100%)** down to 8 px (`JRA8-EBK`) | **12 / 12 (100%)** | Sweet spot for full-screen reading |
| **H.264-decoded 1080p frame** | 1920x1080 | 1920x1080 (extracted from 2.8 Mbps `.mp4`) | Crisp down to 10 px (`Build 2026.12.20-f8a3c`) and 11 px code | — | Crisp | Full-res frame extraction recovers all small text lost in native video |
| **Native crop** | 580x350 / 1100x520 | 1:1 native pixels | **100%** down to 8 px, zero effort | — | — | Best for tiny text & side-by-side comparison |

### The 2x2 grid trap (important finding)
A 2x2 grid at 1920x1080 (960x540 per tile) is **more dangerous than a 3x3 grid** for coding agents. On a 3x3 grid, 11 px code is obviously unreadable, so I know to zoom in. On a 2x2 grid, 11–18 px text *looks* almost sharp, so I try to read it — and silently swap `5`/`S`, `8`/`B`, `F`/`M`, `J`/`3` (getting **8 of 12** code tokens wrong, e.g. reading `SP8BFK` as `5PBBPK` and `5859-XL5` as `5859-XLS`).

**Rule for our design:** Grids are for **finding timestamps**, never for **reading exact text**. Once you know the timestamp, always open a full `1920x1080` frame or a `1:1` native crop (capped at `<= 1920` px on the long edge).

---

## 3. What I Actually Did First on a Raw Folder (and What I Would Have Skipped)

When handed only a folder path (`experiments/probes/neon/rec_40s_raw/`) with no skill:

1. **First instinct:** Run `ls -la` on the folder.
2. **Second instinct:** Read any small `.md` or `.txt` file immediately (`transcript.txt`).
3. **Third instinct (unique to video-capable agents):** Open `recording.mp4` directly with `read_file`.
4. **What I would have skipped if nobody forced me to verify:**
   - **Small-text verification:** Watching `recording.mp4` gave me a strong sense of "I saw the whole screen and heard every word." On a real task, I am strongly tempted to guess blurry code or merchant IDs from the downscaled video frames rather than running `ffmpeg` to extract sharp PNGs.
   - **Sub-second flicker hunting:** On `flicker_miss_probe.mp4`, every single 1 fps video frame looked completely clean. If the user hadn't explicitly shouted "did you see that flash?", I would never have run a 10–30 fps extraction. Even when they *did* mention a flash, I had to guess a time window and extract 10 frames (`flicker_01.png`..`flicker_10.png`) without knowing which frame held the peak change.
   - **Raw telemetry JSON:** `capture_telemetry.json` was 27 KB (over 1,000 lines of `x, y` pointer samples). I will skip raw coordinate dumps unless they are already distilled into a short, readable timeline.

---

## 4. What Took Many Steps (and What I Got Wrong)

To answer 5 concrete questions on `rec_40s_raw/` without a helper CLI (even knowing the approximate timestamps from watching `recording.mp4`), I ran:
```sh
ffprobe -v error -show_entries format=duration -show_entries stream=width,height,r_frame_rate -of default=noprint_wrappers=1 rec_40s_raw/recording.mp4
ffmpeg -y -ss 10.0 -t 1.0 -i rec_40s_raw/recording.mp4 -vf "fps=10" baseline_tmp/flicker_%02d.png
ffmpeg -y -ss 1.0 -i rec_40s_raw/recording.mp4 -frames:v 1 baseline_tmp/top_table.png
ffmpeg -y -ss 23.0 -i rec_40s_raw/recording.mp4 -frames:v 1 baseline_tmp/bot_table.png
ffmpeg -y -ss 30.0 -i rec_40s_raw/recording.mp4 -frames:v 1 -vf "crop=620:420:1300:28" baseline_tmp/code_crop.png
ffmpeg -y -ss 37.0 -i rec_40s_raw/recording.mp4 -frames:v 1 -vf "crop=260:80:0:1000" baseline_tmp/footer_crop.png
```
Running those 6 commands took 0.84s of shell time, **plus** multiple agent turns (inspect folder -> watch video -> extract frames -> open frames -> guess/fix crops -> find the right flicker frame out of 10 PNGs -> re-extract unoccluded frames).

### Four friction points that should be one step
1. **Flicker hunting:** Extracting 10 frames/sec yields 10–30 separate PNGs. Opening them one by one burns turns and tokens; putting 10 frames in a grid shrinks text below readability. A CLI should compute frame-to-frame pixel differences across the window and immediately surface the exact peak-change frame (plus before/after).
2. **Coordinate-guessing for crops:** In my baseline command, I knew `crop=620:420:1300:28` only because I wrote the generator script. On a real user recording, I have to open a full frame first, eyeball pixel coordinates, run `ffmpeg`, realize I cut off the right edge, and crop again. The recording already knows the **cursor position and stroke bounding box** at every timestamp — I should be able to ask for a crop around the cursor or stroke by timestamp, not by pixel math.
3. **Cursor occlusion (real surprise discovered in testing!):** When I cropped around the cursor at `t=30.0s` (`code_crop.png`) and `t=37.0s` (`footer_crop.png`), **the white mouse pointer was sitting directly on top of the exact characters the user was pointing at** (covering the `0` in `2026.12.20-f8a3c` and covering `paddingLeft` on line 48). When pointing at small text, a clean view often requires grabbing the same crop 1–2 seconds *before* the cursor arrived (or before the stroke covered it).
4. **Comparing two non-simultaneous moments:** Comparing Row 1 (`t=1s`) with Row 22 (`t=23s`) required extracting and opening two full 1080p images separately. A single stacked/side-by-side native crop image (staying `<= 1920` px wide) lets me compare exact strings in one glance.

---

## 5. How I Treat a CLI I Have Never Seen

Honestly, my patience for an unfamiliar CLI is very low:

1. **First call:** I run `<cli> --help` (once).
2. **What makes me use it:**
   - The entire command surface fits in **under 30 lines** of `--help`, with 4–6 verbs maximum and one concrete copy-paste example per verb.
   - Commands accept the **recording folder path directly** (no `--recording-id` lookup ceremony) and natural timestamps (`10.4`, `0:10.4`, `10.4s`).
   - Commands that create images print **exact absolute file paths** to stdout (one per line, or with clean labels) so I can pass them straight to `read_file` on the next turn without running `ls`.
   - Fast execution (milliseconds to sub-second) and clear error messages showing valid usage when I mistype a flag.
3. **What makes me abandon it and fall back to `ffmpeg`:**
   - More than ~7 subcommands or nested subcommand trees (`tool frames extract crop --format ...`).
   - Output written to hidden/magic filenames that aren't printed to stdout.
   - Verbose JSON blobs when I asked for a human-readable overview.
   - Slow startup (e.g. a Python/Node wrapper taking 1–2s just for `--help`). Swift native binaries starting in milliseconds completely avoid this.
