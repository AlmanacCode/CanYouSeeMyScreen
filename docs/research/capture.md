# Screen and microphone capture

## Recommendation

Prepare display metadata and a stopped ScreenCaptureKit stream. Start it on the chord, stop accepting samples on release, and publish the path when the writer completes and the temporary MP4 has been renamed. A recent frame or file at a known path is insufficient proof of completion. Run transcription during the hold and join its completion with the writer. The spike neither drives the real shortcut nor times the clipboard or speech recognizer.

Use a fixed **1920×1080 or 1280×720 SDR canvas**, 30 fps default, aspect fit, 1-second maximum keyframe interval, frame reordering disabled and required hardware encoding. Start with **H.264 at 8 Mb/s for 1080p and 4 Mb/s for 720p**. Keep the capture and transfer curve sRGB. On six corresponding sRGB chart frames, H.264 detected 380 row tokens at 73.9 MB/min, HEVC Main 347 at 74.2 MB/min, and HEVC 4:2:2 Main10 363 at 69.4 MB/min. This is one screen-text workload. HEVC Main had the lowest flat colour error on the live displays. H.264 scored highest on text while meeting the flat-patch colour bound.

## How to reproduce

```sh
cd spikes/capture
swift build -c release
.build/release/capture-spike permissions
.build/release/capture-spike record --seconds 5 --res 1080 --fps 30 --mic
python3 benchmark.py                    # synthetic matrix, updates the table
python3 benchmark.py --quick --live     # adds short live trials
python3 benchmark.py --long-live        # adds 60 s and 300 s live trials, sequential
python3 quality.py                      # controlled text quality and bitrate sweep
python3 colour.py                       # controlled colour sweep
```

The command defaults to `~/Movies/CanYouSeeMyScreen/`. Use `--output` for scratch runs. The Python harnesses use temporary directories and remove media afterwards. They require `ffmpeg` and `ffprobe`. Tests ran on macOS 27.2.1, Apple M3 Pro, Swift 6.0.2, macOS 15.1 SDK. The main panel is a 3024×1964 Retina LCD. The two external panels are 3840×2160 and run at 60 Hz.

Live first-frame timing is request to the first successful writer append. The system writer row uses the first screen callback as a proxy because its file input is opaque. Synthetic first-frame timing includes chart generation and cannot be compared with shortcut latency. Stop-to-ready ends at the final rename or ScreenCaptureKit completion delegate. The independent probe opened the published file and FFmpeg decoded one frame near 90% of its duration. Probe wall time includes launching a second process. Stop is timed from actual release observation. The nominal 60 s fragmented trial produced 63.62 s of media because the command’s scheduled stop woke late. CPU time is for the benchmark process. It excludes WindowServer, capture daemons and energy. Synthetic peak RSS includes 30 uncompressed chart frames.

## Startup and idle

- **Measured.** In the first short pass, cold start including enumeration was 503 ms. Preparing the stopped stream moved 166 ms off the path and yielded 343 ms to the writer. A stream already capturing and discarding yielded 120 ms in one run, and 475 ms with mic in another. Before the broader permission failure, prepared trials yielded 174 and 205 ms. Three expanded cold trials yielded 326, 365 and 1,003 ms.
- **Measured.** One 8 s bare process interval used 0.5 ms CPU with 8.6 MiB peak RSS. A prepared interval during a contended session reported 1,771 ms CPU. A later isolated 8 s pass used 17.7 ms CPU / 27.3 MiB peak RSS prepared, 30.9 ms / 28.2 MiB while capturing and discarding screen frames, and 135.3 ms / 29.3 MiB with the microphone also active. These measure the CLI process. Idle app CPU/RSS, warm system CPU, GPU energy, sharing item and indicator persistence remain unverified. `powermetrics` needed authorization, so power was unmeasured.
- **Recommendation.** Keep sample producers off at idle. Cache metadata and assemble the stream before the chord if idle profiling supports it. Benchmark two parallel starts for the screen and AVCaptureSession mic. A post-key-down buffer can absorb encoder initialization after capture starts. It cannot recover anything before the OS produces the first sample.
- **Unverified.** Paid-product latency, event-tap-to-key latency and stitching the screenshot into a live stream. The independent screenshot probe returned 233 ms for its first capture and 43–45 ms on its next two captures. This might buy a first frame, but it still needs a proof that the snapshot and stream join without a wrong frame or extra delay.

## Stop and file layout

- **Measured.** First short pass, plain 5 s MP4 completed in 56 ms with a prepared stream, fragmented MP4 in 28 ms, and SCRecordingOutput in 30 ms. The cold/plain trial took 169 ms. An expanded prepared/plain pass took 22–23 ms. All successful short files passed a separate process probe and tail decode.
- **Measured.** On synthetic 5, 60 and 300 s material, plain finalization took 81, 72 and 103 ms. With 1 s fragments it took 87, 82 and 163 ms. The plain file is the starter choice. Test fragmentation separately if crash recovery becomes a requirement.
- **Live duration trials.** Overlapping 60 s and five-minute live comparisons failed with capture refusal, stream interruptions or timeouts. A later isolated 60 s HEVC+sRGB run with mic and display sleep inhibited produced an independently probed file in 32.8 ms. An isolated five-minute HEVC run closed in 98.4 ms and independently probed at 300.55 s. Mostly static H.264 60 s trials produced 63.62–63.63 s of actual media. The fragmented and system writers closed in 92.6 and 140.1 ms, and both passed an independent tail decode. Five-minute live trials succeeded for plain AVAssetWriter. Fragmented and system output remained unverified at five minutes after interrupted attempts. Motion, encoder and codec settings differ across these live takes. Use the synthetic trials for the like-for-like container comparison. The controlled writer-duration tests above establish finalization without a live source.
- **Design.** Writer uses a hidden filename inside a unique recording folder. Only successful writer completion exposes `recording.mp4` at its final path. Put the folder path on the clipboard after both file and transcript are available. A file that must be complete cannot be promised at the exact key-up event.

## Encoding and clock

- **Measured.** The full codec/resolution/frame-rate matrix is below. No software fallback was requested from AVAssetWriter. Decoder tests verify dimensions and codec via ffprobe and decode a near-tail frame. No hardware telemetry, power readings, arbitrary-time seek distribution, or quality-mode rate control comparison was collected.
- **Measured.** One live warm-mic capture reported 35 idle notifications and 105 written frames in 4.8 s. A synthetic 60 s sequence with only two samples remained playable for 60 s. Preserve source presentation timestamps, append the last image near the end of static segments when necessary, and close both tracks on the same host clock. For predictable arbitrary seeks during a very long unchanged screen, test a periodic repeated frame or bounded decoder lookback.
- **Measured OCR.** The 1080p30 chart comparison used the first decoded frame and counted Vision-recognized `row_N` tokens. The source returned 80. H.264 at 2/4/8/12 Mb/s returned 61/70/62/72, and HEVC returned 69/67/73/75. The order is noisy across rate settings. These token counts are a proxy for legibility. They do not measure transcription or a model's ability to read arbitrary app text.

## Scaling, displays, windows

- **Documented.** ScreenCaptureKit can produce the final raster and preserve aspect ratio. Use aspect fit across display switches so the same output dimensions can carry a vertical or ultrawide display. A 1920×1080 canvas can carry a full 16:10 screen with pillarboxes. An ultrawide has smaller text at this fixed width and top/bottom bars. [SCStreamConfiguration](https://developer.apple.com/documentation/screencapturekit/scstreamconfiguration)
- **Implemented.** The recorder resolves the display under the pointer, and exposes a filter switch that keeps the writer and clock. It records filter acknowledgement and the time between a previous frame and one after the acknowledgement. That metric alone cannot prove which screen the pixels came from. `window-probe --output TEMP` creates covered and visible test windows, then switches to a second display when available.
- **Measured.** A successful switch from the Retina panel to a 4K monitor took 50.4 ms to acknowledge. The first post-acknowledgement frame was 66.7 ms after the last frame sampled immediately before the call. At 30 fps that spans two frame intervals. Decoded pixel probes found the expected red and blue on the first display and magenta on the second. The exact first target-frame time was not identified. Click rendering and move-trigger latency from real mouse input remain unverified.
- **Measured.** The covered red pixel decoded as (253, 0, 0) with the green pill excluded, and the blue drawing pixel as (0, 0, 255). Exclude individual pill/panel window IDs with `SCContentFilter(display:excludingWindows:)`, and leave the drawing window eligible. Windows created after preparation require refreshed metadata. The SDK exposes `showsCursor` and `showMouseClicks`. The latter is documented for BGRA. [Apple ScreenCaptureKit sample](https://developer.apple.com/documentation/screencapturekit/capturing-screen-content-in-macos)

- **Measured alternative.** With animated windows, one stream acknowledged in 45.3 ms and spanned 67.7 ms between rendered samples around the switch. Two running streams changed routes in 0.002 ms and spanned 26.1 ms. Both feed one file. In one two-second run, the single-/dual-stream process CPU times were 208/184 ms and stop times 12/19 ms. Capture service power was unmeasured. Extra acquisition starts after the chord and involves the adjacent display before the pointer gets there. Use one stream at first. If the two-frame gap is visible, test preparing just the adjacent display during the hold near a boundary, with explicit coverage for that extra screen acquisition.
- **Measured scaling.** On a 4K text chart encoded with HEVC, Vision read **42 / 46 / 48** tokens at 1080p via ScreenCaptureKit resize, encoder resize and Core Image Lanczos respectively. At 720p it read **29 / 26 / 32**. Process CPU in each ~0.8 s 1080p run was 45 / 48 / 64 ms. Post-scaling gave the best score with 18 ms extra process CPU. Stream scaling is the default for mixed displays. Prefer post-scaling if its quality gain holds across native-size handoffs and motion on actual displays.

## Microphone

- **Measured.** A 5 s ScreenCaptureKit run produced 405 buffers, an AAC track and native PCM CAF sidecar. First mic sample arrived at 447 ms versus 265 ms for the first video append. An improved probe resamples into a compact PCM sidecar while recording. The 60 s run produced mono 16 kHz signed 16-bit CAF at 1.93 MB. The same file carried mono 48 kHz AAC. An optional native-PCM callback lets a speech worker start during the hold. Use `--mic-id` with the ID returned by the permissions/device command. An explicit built-in device ID trial produced 418 microphone buffers and a playable AAC track.
- **Measured.** One cold/warm default-device trial per standalone producer. AVCaptureSession first buffers took 148.3 / 2.5 ms. AVAudioEngine took 141.6 / 49.7 ms with a requested tap size of 256. Warm time is from opening the discard gate after a 1 s lead-in. These measurements do not establish orange-dot behavior, five-minute drift or whether starting the mic separately improves end-to-end sync.
- **Design.** Keep one host-clock timeline. Present PCM buffers to the speech engine while recording. For SpeechAnalyzer, ask `bestAvailableAudioFormat` for the installed module and convert to it using AVAudioConverter. Keep compact audio separately only if needed. A 16 kHz mono PCM stream is a candidate for a known compatible recognizer, not a universal requirement. The sample producer that arrives first starts the current movie timeline. The 5 s startup experiment preceded that change. In the 60 s run, audio started 31.8 ms after video and ended 24.8 ms after video. At five minutes those offsets were 41.3 and 33.8 ms, a 7.5 ms change in measured track skew. Microphone sample duration agreed with its host timestamp span within 0.002 ms and there were zero dropped audio buffers. This measures clock agreement. A physical clap or beep with an onscreen change is still needed to measure audiovisual alignment to what the user heard and saw. [SpeechAnalyzer format API](https://developer.apple.com/documentation/speech/speechanalyzer/bestavailableaudioformat%28compatiblewith%3A%29)
- **Unverified.** Acoustic/display ground truth, hot unplug and fallback, and live Apple Speech consumption. Use visible and audible markers at both ends to measure real drift. Track timestamps alone are insufficient.

## Permissions and robustness

- **Measured.** The ad hoc SwiftPM executable launched from the T3 shell returned `screen=true microphone=3` (authorized), and short screen/mic captures worked. Later calls returned ScreenCaptureKit `-3801`, or hung despite preflight remaining true. The implementation now bounds its wait on the capture operations and stops a stream if it starts after the request expired. No TCC settings were changed.
- **Documented.** Preflight with `CGPreflightScreenCaptureAccess()` and `AVCaptureDevice.authorizationStatus(for: .audio)`. Settings is **Privacy & Security → Screen & System Audio Recording**. Apple’s reference sample asks users to restart after granting. macOS documents the orange microphone dot, and the purple Control Centre dot for system audio. [Screen Recording pane](https://support.apple.com/guide/mac-help/control-access-screen-system-audio-recording-mchld6aa7d23/27/mac/27) · [Privacy indicators](https://support.apple.com/en-za/guide/mac-help/mchl50f94f8f/27/mac/27)
- **Unverified.** Fresh request wording, reminder cadence, active screen-sharing menu item, retry in the same process after a fresh grant, and stable versus ad hoc signing retention for a packaged app. The shell's responsible process can differ from a launched app. Changing the CLI binary while the same host reports preflight true does not answer that test.
- **Measured.** The first 100 ms live request returned `empty`. The later lifecycle probe verified immediate and 100 ms stops left no folder and two consecutive recordings each produced a nonempty MP4. Each duplicate start returned `busy`. Implementation rejects overlapping starts, drops short clips and removes an unsuccessful clip's temporary folder. The product minimum is still a choice. The spike uses 150 ms of media.
- **Measured.** A 30 s synthetic run on a disposable HFS+ image with 15 MiB free returned AVFoundation `-11807` with POSIX `ENOSPC`. No final or temporary MP4 remained. **Unverified.** Display unplugging, lid close, sleep/lock, fullscreen games and protected content. Treat capture interruption as an explicit end/error with no published partial path.

## SDK gaps

The installed **15.1 SDK** includes SCRecordingOutput, ScreenCaptureKit microphone and ID selection, click highlighting, and the original HDR capture presets. Newer APIs unavailable in this build include macOS 26 [SCScreenshotConfiguration](https://developer.apple.com/documentation/screencapturekit/scscreenshotconfiguration) with rectangle/multi-display and optimized screenshot output, and [SCRecordingOutputConfiguration.mixesAudioWithMicrophone](https://developer.apple.com/documentation/screencapturekit/screcordingoutputconfiguration/mixesaudiowithmicrophone) for the system writer. These are follow-up tests on a current SDK. Screen-only plus mic has no need to mix system audio. [ScreenCaptureKit updates](https://developer.apple.com/documentation/updates/screencapturekit)

## Colour

<!-- colour:begin -->
### Recommended colour path

**Measured.** Use ScreenCaptureKit BGRA in sRGB, hardware H.264 High 8-bit 4:2:0, an sRGB transfer tag, Rec.709 primaries and Y′CbCr matrix, and video range. sRGB and Rec.709 share primaries. They have different transfer curves, which describe how numbers map to brightness. The recommended file reports `bt709 / iec61966-2-1 / bt709 / tv` in ffprobe. A source with saturated P3 colours still loses gamut when captured as sRGB.

H.264 live worst flat sRGB error was ΔE76 **2.03** on Retina (red) and **1.88** on 4K (teal). HEVC Main measured **0.68** on Retina (twilight) and **0.78** on 4K (recording red). Independent ScreenCaptureKit window screenshots measured worst **0.39** and **0.45**, respectively. H.264 reached its first append in **143–146 ms** and its final file in **9–14 ms** after stop for this static ~0.8 s card. HEVC Main took **133–134 ms** and **12–25 ms**. These colour-card times do not establish general display recording latency or the file-size rate for scrolling content.

An independent FFmpeg raw Y′CbCr readback with the tagged matrix and transfer reached worst ΔE 0.93 on the synthetic HEVC sRGB card. The agent PNG is decoded through AVFoundation, drawn into a named sRGB context, saved with ImageIO, and reopened to check the attached profile and pixels. The decoded movie and reopened PNG matched at every sampled flat patch. Use this path or an equivalent colour-managed conversion. Merely adding an sRGB tag to pixels decoded in another transfer or gamut will change their appearance.

### Candidate measurements

Measurements below use the 4K display so the first pass is unaffected by a permission dialog over the built-in test card. File bytes and timings refer to short flat-card trials with different frame counts. Full and video describe the *input* range in the test name. The written range is shown separately. Main10 was tested with a flat 8-bit authored card. It verifies the written profile and quantization, not 10-bit source accuracy under HDR.

| Capture / codec / input | 4K worst sRGB patch ΔE76 | Bytes | First / ready ms | Written primaries / transfer / matrix / range / pixels |
|---|---:|---:|---|---|
| srgb / h264 / rgb | 2.72, twilight | 13,176 | 168 / 13 | bt709 / iec61966-2-1 / bt709 / tv / yuv420p |
| srgb / hevc / rgb | 0.78, recording red | 19,950 | 142 / 15 | bt709 / iec61966-2-1 / bt709 / tv / yuv420p |
| 709 / h264 / rgb | 5.61, near black 16 | 14,960 | 161 / 20 | bt709 / bt709 / bt709 / tv / yuv420p |
| 709 / hevc / rgb | 5.61, near black 16 | 33,711 | 136 / 7 | bt709 / bt709 / bt709 / tv / yuv420p |
| p3 / h264 / rgb | 25.69, sRGB green | 5,156 | 158 / 32 | smpte432 / iec61966-2-1 / bt709 / tv / yuv420p |
| p3 / hevc / rgb | 24.14, sRGB green | 27,484 | 153 / 15 | smpte432 / iec61966-2-1 / bt709 / tv / yuv420p |
| srgb / hevc Main10 / rgb | 0.80, gray 64 | 6,719 | 168 / 19 | bt709 / iec61966-2-1 / bt709 / tv / yuv420p10le |
| srgb / hevc / full | 5.45, twilight | 30,271 | 160 / 10 | bt709 / iec61966-2-1 / bt709 / pc / yuvj420p |
| srgb / hevc / video | 5.46, twilight | 7,335 | 171 / 24 | bt709 / iec61966-2-1 / bt709 / tv / yuv420p |
| srgb / hevc Main10 / full | 18.66, sRGB green | 18,132 | 151 / 11 | bt709 / iec61966-2-1 / bt709 / pc / yuv420p10le |
| srgb / hevc Main10 / video | 18.66, sRGB green | 7,184 | 162 / 27 | bt709 / iec61966-2-1 / bt709 / tv / yuv420p10le |

4:4:4 input failed the hardware-required AVAssetWriter path for both HEVC and H.264 on this build. HEVC Main 4:2:2 10-bit worked on the synthetic card and wrote `Rext/yuv422p10le`. It matched all flat source sRGB patches and a synthetic 2 px red line measured ΔE 0.48. A 4K live 4:2:2 trial reached first frame in 150 ms and returned its file in 21 ms. Its agent-side playback compatibility, bitrate and energy under text motion are still unverified. This does not rule out all VideoToolbox profiles. The P3 candidate wrote P3 primaries, yet produced a worst sRGB patch error around **24 ΔE** on the 4K display. Correct tags are necessary and still require matching pixel conversion. Rec.709 transfer changed near-black (16,16,16) to (26,28,26) on the 4K test. Matching sRGB transfer produced (15,15,15). There was no colour reason to choose Main10 here. It added bytes on some tests and did not improve the worst flat error.

### Flat patches and line widths

The per-patch table is for the lower-error HEVC Main variant. Values use ΔE76 in Lab with a D65 white point and signed RGB deltas on a 0–255 scale. For P3 patches the sRGB rows compare against a clipped, representable target. The original-gamut loss is reported separately. The PNG and decoded movie columns agreed in both tests, so one column represents both. Screenshot is a separate window-only ScreenCaptureKit capture. For flat patches, the reported RGB per component is the median of 25 interior samples. Lines use the most saturated of three nearby pixels.

| Patch | Retina movie/PNG ΔE · ΔRGB | 4K movie/PNG ΔE · ΔRGB | Retina screenshot ΔE · ΔRGB | 4K screenshot ΔE · ΔRGB |
|---|---:|---:|---:|---:|
| twilight | 0.68 · (+1, +0, +1) | 0.68 · (+1, +0, +1) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| teal | 0.40 · (+0, +1, +1) | 0.40 · (+0, +1, +1) | 0.23 · (-1, +0, +0) | 0.23 · (-1, +0, +0) |
| sage | 0.36 · (+1, +0, +0) | 0.36 · (+1, +0, +0) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| honey | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| terracotta | 0.53 · (+0, +0, -1) | 0.53 · (+0, +0, -1) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| red | 0.45 · (+1, +0, +0) | 0.45 · (+1, +0, +0) | 0.00 · (+0, +0, +0) | 0.45 · (+1, +0, +0) |
| rose | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| lilac | 0.65 · (+1, +0, +1) | 0.65 · (+1, +0, +1) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| recording red | 0.48 · (+0, +0, -1) | 0.78 · (-1, +1, -1) | 0.39 · (+0, +1, +0) | 0.39 · (+0, +1, +0) |
| sRGB red | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| sRGB green | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) | 0.09 · (+3, +0, +0) | 0.09 · (+3, +0, +0) |
| sRGB blue | 0.03 · (+1, +0, +0) | 0.14 · (+5, +0, +0) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| black | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| near black 4 | 0.55 · (-2, -2, -2) | 0.55 · (-2, -2, -2) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| near black 16 | 0.37 · (-1, -1, -1) | 0.37 · (-1, -1, -1) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| gray 64 | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| gray 128 | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| gray 192 | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| near white 235 | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| near white 251 | 0.67 · (+0, +1, +0) | 0.67 · (+0, +1, +0) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| white | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| P3 red | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| P3 green | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| P3 orange | 0.18 · (+0, +0, +1) | 0.76 · (-1, +1, +0) | 0.01 · (+0, +0, +0) | 0.01 · (+0, +0, +0) |
| line 1 px | 37.55 · (-45, +32, +41) | 71.93 · (-87, +62, +81) | 27.44 · (-31, +25, +32) | 22.98 · (-26, +21, +27) |
| line 2 px | 36.40 · (-41, +29, +44) | 1.93 · (-2, -5, -5) | 6.82 · (-7, +7, +9) | 2.71 · (+0, -4, -6) |
| line 3 px | 0.81 · (-2, -1, +0) | 2.72 · (-2, +4, +4) | 1.85 · (+0, -3, -4) | 0.90 · (+0, -1, -2) |
| line 4 px | 1.89 · (+0, -2, +3) | 3.45 · (-2, +4, +6) | 0.50 · (+0, -1, -1) | 1.98 · (+0, -4, -4) |
| line 8 px | 1.43 · (+0, +0, -3) | 1.10 · (-1, -2, -3) | 0.39 · (+0, +1, +0) | 0.39 · (+0, +1, +0) |


Across the P3 samples, comparing the decoded sRGB movie back in P3 against the original P3 values gave **30.7 ΔE** for red, **38.2** for green, and around **32** for orange. This is the gamut limit, not a file-tag repair. If preserving wide gamut is a strict launch requirement, this pipeline remains incomplete. Keep a separately validated P3 workflow before advertising full wide-gamut fidelity.

The 1 px red stroke had ~38 ΔE on Retina and ~72 on the 4K panel in the tested alignment. Even the direct screenshot showed substantial 1 px stroke error from raster sampling. At 3–8 source point widths, movie errors were ~0.8–3.5 ΔE in this test. For current drawing tools, keep the narrowest rendered stroke at least 3 output pixels on the target display and test fractional scales. Screen downscaling and 4:2:0 chroma averaging both affect thin lines and coloured text.

| H.264 patch | Retina ΔE · ΔRGB | 4K ΔE · ΔRGB |
|---|---:|---:|
| twilight | 0.58 · (+1, +0, -1) | 0.68 · (+1, +0, +1) |
| teal | 0.82 · (+2, +0, +1) | 1.88 · (+2, +0, +3) |
| sage | 1.54 · (+3, -1, +0) | 0.36 · (+1, +0, +0) |
| honey | 1.53 · (-2, +1, +2) | 0.45 · (+1, +0, +0) |
| terracotta | 1.58 · (+0, +0, -3) | 1.58 · (+0, +0, -3) |
| red | 2.03 · (+3, +0, -2) | 1.04 · (+1, +0, +2) |
| rose | 0.84 · (-2, +0, +0) | 0.00 · (+0, +0, +0) |
| lilac | 0.65 · (+1, +0, +1) | 0.65 · (+1, +0, +1) |
| recording red | 0.78 · (-1, +1, -1) | 0.78 · (-1, +1, -1) |
| sRGB red | 0.07 · (+0, +1, +0) | 0.50 · (+0, +1, +2) |
| sRGB green | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| sRGB blue | 0.03 · (+1, +0, +0) | 0.14 · (+5, +0, +0) |
| black | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| near black 4 | 0.55 · (-2, -2, -2) | 0.55 · (-2, -2, -2) |
| near black 16 | 0.37 · (-1, -1, -1) | 0.37 · (-1, -1, -1) |
| gray 64 | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| gray 128 | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| gray 192 | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| near white 235 | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| near white 251 | 0.67 · (+0, +1, +0) | 0.67 · (+0, +1, +0) |
| white | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| P3 red | 0.50 · (+0, +1, +2) | 0.00 · (+0, +0, +0) |
| P3 green | 0.00 · (+0, +0, +0) | 0.00 · (+0, +0, +0) |
| P3 orange | 0.18 · (+0, +0, +1) | 0.01 · (+0, +0, +0) |
| line 1 px | 42.00 · (-42, +36, +56) | 78.30 · (-101, +61, +86) |
| line 2 px | 40.78 · (-46, +33, +49) | 0.50 · (+0, -1, -1) |
| line 3 px | 7.42 · (-8, -1, +10) | 7.01 · (-9, +5, +8) |
| line 4 px | 1.36 · (-2, -3, -4) | 3.19 · (-5, -2, +3) |
| line 8 px | 1.43 · (+0, +0, -3) | 0.50 · (+0, +1, +1) |

**Automated check.** Run `python3 colour.py --assert-live --displays 1 2` with the actual display IDs. It fails if any flat sRGB patch in the PNG or direct screenshot exceeds ΔE76 4. Pass `--assert-codec hevc` for the HEVC variant. The threshold leaves headroom above both observed results. Verify file tags and keep the wide-gamut and thin-stroke rows visible. The test does not identify display light output as a hardware colorimeter would.

**Unverified.** HDR/EDR pixels, display light output under Night Shift and True Tone, and actual QuickTime, Finder and browser rendering. The current movie and PNG checks verify declared profiles and the AVFoundation/ImageIO decode. The same-window move probe repositioned its AppKit window from Retina to 4K during recording. The filter acknowledged in 43 ms. The gap across the static move was 873 ms between observed complete frames, an upper bound confounded by the idle frame schedule. This records the end state and does not certify the instant when the first target pixel arrived.

<!-- colour:end -->

## Pointer, clicks and ink

Prefer a clean video with a **60 Hz pointer position sidecar** and an optional marker in the player and CLI. A compositor can draw a ring just outside the selected text and leave the original pixels available. QuickTime plays the base movie and would show no sidecar pointer. The QuickTime UI was not opened for this comparison.

Keep the drawing window in the MP4 to match the product decision, and log vector strokes separately. Store timestamps, width, colour and display-relative points. Baked ink hides underlying pixels. If an agent must see clean pixels at the exact same time, the source needs to be a clean video with ink added on playback or export. A second MP4 track would duplicate encoding work. Dual tracks and full playback compositing were not benchmarked.

| Mode | Frames | Points | Nearest PTS median / p95 / worst ms | CPU ms per 5 s | Sidecar bytes | JSON write ms |
|---|---:|---:|---|---:|---:|---:|
| Baked baseline | 94 | 0 | — | 171.8 | 4 | 3.25 |
| Baked + 60 Hz | 80 | 294 | 3.66 / 6.51 / 10.99 | 201.7 | 16,670 | 1.01 |
| Clean + 60 Hz | 73 | 298 | 8.05 / 8.62 / 8.67 | 163.3 | 16,898 | 0.93 |
| Clean + 30 Hz | 90 | 150 | 0.64 / 16.36 / 16.73 | 229.5 | 8,501 | 1.31 |
| Clean + 10 Hz | 89 | 50 | 25.09 / 44.44 / 61.05 | 158.0 | 2,833 | 1.15 |

Five-second runs used a live, changing desktop. Polling at 60 Hz cost **0.014–0.016 ms p95 per read**, roughly 1 ms CPU per second in the sampling call. Process CPU and movie sizes changed with screen content. Baked/no-cursor movies used 3.12 and 2.64 MB in these runs, which does not establish a compression delta. The logged position was within 11 ms of the nearest delivered frame in two 60 Hz trials. At 10 Hz it missed a full 30 fps frame interval. The alignment test pairs timestamps on the host clock. In a stationary-pointer pixel control, the baked clip had 21 dark cursor pixels in a white patch. The clean clip had zero. Moving-pointer pixel accuracy remains untested. Sidecar size extrapolates to ~0.20 MB/min.

**Cursor images.** The deprecated system cursor API and TIFF encoding took 0.23–0.25 ms per query, with 20,892 bytes per TIFF. After setting known shapes, the hand matched exactly, but arrow and I-beam did not. Use a known stock marker with a defined hotspot for playback. A later 5 s global-image run succeeded. It used 341 ms process CPU, with 1.13 ms p95 per cursor poll, and cached one system TIFF at 264 kB. It had 5.54 ms p95 nearest-frame timestamp error. The repeated global query was much costlier than positions alone. [NSCursor.currentSystem](https://developer.apple.com/documentation/appkit/nscursor/currentsystem?changes=_1)

**Release budget.** Mouse-only event taps attached. The trial delivered zero click/scroll events, so their live delivery was unverified. Queue those events at their original event timestamps during capture. The frontmost app and a candidate window title were available. Their combined lookup took **12–57 ms**. Sample on app activation or a bounded cadence during capture. A window list gives a best-effort title. Finalizing five seconds of position JSON took **0.9–1.3 ms**. Replaying the 60 Hz trace out to five simulated minutes serialized and atomically wrote 1.29 MB in **23.0 ms**. Stream batches while recording to leave headroom for the movie and transcript on release. [Quartz event taps](https://developer.apple.com/documentation/coregraphics/quartz-event-services)

Run `capture-spike pointer-probe --mode clean --hz 60 --output TEMP`, `pointer-pixel-probe --output TEMP`, or `cursor-shape-probe`.


## Measured runs

<!-- benchmark:begin -->
| Run | Media s | First video ms | First mic ms | Stop ms | Probe ms | MB/min | CPU ms | Peak MiB | Tail decoded |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---|
| live cold initial | 4.9 | 502.8 | — | 169.2 | 216.6 | 62.2 | 296.4 | 40.8 | True |
| live prepared initial | 4.7 | 343.2 | — | 56.2 | 78.8 | 61.3 | 261.1 | 41.2 | True |
| live warm initial | 4.9 | 120.4 | — | 21.7 | 49.2 | 61.8 | 210.5 | 43.1 | True |
| live microphone initial | 4.9 | 265.2 | 447.4 | 28.7 | 137.5 | 63.3 | 355.4 | 45.5 | True |
| live warm mic initial | 4.8 | 475.5 | 475.8 | 71.4 | 157.4 | 37.3 | 396.5 | 44.2 | True |
| live fragmented initial | 4.8 | 376.8 | — | 28.5 | 76.5 | 62.7 | 283.6 | 43.5 | True |
| live system writer initial | 5.1 | 175.8 | — | 30.0 | 65.8 | 174.7 | 117.3 | 31.4 | True |
| live cold | 4.8 | 1002.8 | — | 28.5 | 66.7 | 61.9 | 310.4 | 41.1 | True |
| live cold | 4.9 | 365.4 | — | 8.4 | 50.0 | 62.0 | 231.6 | 43.2 | True |
| live cold | 5.0 | 325.9 | — | 17.6 | 52.4 | 64.5 | 235.9 | 41.4 | True |
| live prepared | 4.9 | 174.1 | — | 22.4 | 111.6 | 64.7 | 232.0 | 43.5 | True |
| live prepared | 4.8 | 204.6 | — | 22.7 | 91.5 | 62.1 | 251.0 | 41.3 | True |
| live prepared | 5 requested | SCK -3801 | — | — | — | — | — | — | — |
| live warm 2s | 5 requested | TimeoutExpired | — | — | — | — | — | — | — |
| live warm 2s | 5 requested | TimeoutExpired | — | — | — | — | — | — | — |
| live fragment 60s | 60 requested | SCK -3801 | — | — | — | — | — | — | — |
| live plain 60s | 60 requested | TimeoutExpired | — | — | — | — | — | — | — |
| live native 60s | 60 requested | TimeoutExpired | — | — | — | — | — | — | — |
| live plain 300s | 300 requested | TimeoutExpired | — | — | — | — | — | — | — |
| live fragment 300s | 300 requested | TimeoutExpired | — | — | — | — | — | — | — |
| live native 300s | 300 requested | TimeoutExpired | — | — | — | — | — | — | — |
| synthetic 720p15 h264 | 5.0 | 99.8 | — | 44.6 | 53.1 | 38.7 | 196.4 | 143.0 | True |
| synthetic 720p15 hevc | 5.0 | 68.9 | — | 46.7 | 30.9 | 28.4 | 185.3 | 141.9 | True |
| synthetic 720p30 h264 | 5.0 | 89.8 | — | 44.2 | 63.1 | 32.9 | 281.4 | 141.4 | True |
| synthetic 720p30 hevc | 5.0 | 68.7 | — | 54.0 | 38.0 | 35.0 | 228.1 | 141.7 | True |
| synthetic 720p60 h264 | 5.0 | 75.8 | — | 45.5 | 56.8 | 31.6 | 369.3 | 140.7 | True |
| synthetic 720p60 hevc | 5.0 | 113.2 | — | 48.0 | 58.5 | 36.2 | 444.7 | 141.2 | True |
| synthetic 1080p15 h264 | 5.0 | 146.6 | — | 126.4 | 143.8 | 76.6 | 283.2 | 276.1 | True |
| synthetic 1080p15 hevc | 5.0 | 142.9 | — | 114.5 | 69.4 | 63.5 | 282.7 | 275.4 | True |
| synthetic 1080p30 h264 | 5.0 | 160.8 | — | 80.3 | 80.4 | 71.7 | 339.3 | 274.8 | True |
| synthetic 1080p30 hevc | 5.0 | 120.3 | — | 82.0 | 29.8 | 73.4 | 332.6 | 275.3 | True |
| synthetic 1080p60 h264 | 5.0 | 130.9 | — | 87.9 | 64.1 | 64.3 | 404.1 | 273.4 | True |
| synthetic 1080p60 hevc | 5.0 | 120.2 | — | 102.2 | 31.7 | 73.5 | 476.7 | 273.9 | True |
| synthetic plain 5s | 5.0 | 95.5 | — | 81.2 | 63.5 | 71.7 | 297.3 | 275.4 | True |
| synthetic fragmented 5s | 5.0 | 95.9 | — | 87.0 | 62.1 | 71.7 | 262.3 | 277.5 | True |
| synthetic plain 60s | 60.0 | 97.5 | — | 72.2 | 74.6 | 60.9 | 1568.1 | 275.3 | True |
| synthetic fragmented 60s | 60.0 | 135.6 | — | 82.2 | 63.2 | 60.9 | 1463.8 | 278.0 | True |
| synthetic plain 300s | 300.0 | 99.1 | — | 103.5 | 66.8 | 60.4 | 7998.7 | 275.4 | True |
| synthetic fragmented 300s | 300.0 | 134.4 | — | 162.8 | 63.8 | 60.4 | 7027.6 | 278.2 | True |
| synthetic static 60s | 60.0 | 106.1 | — | 130.6 | 62.0 | 1.1 | 143.6 | 270.0 | True |
| live h264 sRGB selected 5s | 5.0 | 206.4 | 248.4 | 66.3 | 79.1 | 23.4 | 351.8 | 50.5 | True |
| live isolated fragment 60s | 63.6 | 186.8 | 229.7 | 92.6 | 72.8 | 5.8 | 2651.3 | 52.3 | True |
| live isolated native 60s | 63.6 | 100.3 | 171.3 | 140.1 | 102.0 | 11.9 | 849.1 | 32.0 | True |
| live isolated HEVC 60s | 60.2 | 202.3 | 232.6 | 32.8 | — | 43.8 | 2007.1 | 45.5 | — |
| live isolated HEVC 300s | 300.5 | 211.3 | 262.3 | 98.4 | — | 42.5 | 13092.9 | 46.9 | — |
| live rerun fragment 300s | 300 requested | SCK -3805 | — | — | — | — | — | — | — |
| live rerun fragment 60s | 60 requested | captureTimeout("start stream") [Capture.CaptureError 0] | — | — | — | — | — | — | — |
| live rerun native 300s | 300 requested | TimeoutExpired | — | — | — | — | — | — | — |
| live rerun native 60s | 60 requested | SCK -3805 | — | — | — | — | — | — | — |
| built-in microphone by ID | 5.0 | 274.8 | 383.9 | 70.2 | 80.0 | 37.0 | 285.0 | 48.7 | True |
<!-- benchmark:end -->

## Follow-up capture gates

### 1. Physical audio onset and the first video frame

**Measured setup.** `capture-spike onset-probe --mode av-mux --trials 10 --lead-ms 200 --output TEMP` starts an AVCaptureSession on a separate queue at the simulated first modifier. The chord deadline runs independently. At the chord, an 18 ms, 2.137 kHz click plays through the normal speaker route. The test converts microphone PTS from the session clock to the host clock, cuts the first intersecting PCM packet at the chord, and feeds the normal movie writer. It then decodes the AAC track from the completed MP4 and detects the click by its frequency. The speaker, output buffer and air delay are part of the detected click offset. Track coverage at the chord is a separate number.

**Measured comparison.** Cold ScreenCaptureKit recovered the full click in 0/10 trials. Active ScreenCaptureKit with 200 ms of settling after start recovered it in 9/10, with the first saved audio roughly 17–131 ms after the chord. Cold AVCaptureSession recovered the full click in 0/10 and its first sample started about 76–106 ms after the chord. A prepared AVCaptureSession kept active for a 200 ms lead recovered it in 10/10 standalone trials. Its first sample on or after the chord was within 0.023 ms. Its median click arrived 78.0 ms after the playback request, with a 71–142 ms observed range. Some cold takes contained much quieter late ringing, which did not count as the full click.

<!-- followup-physical:begin -->
**Measured in the decoded MP4.** A 203–213 ms actual arm lead preserved the strong click in 10/10 trials and put the first saved sample within one 44.1 kHz sample of the chord. A 36–43 ms actual lead also preserved the speaker click in 10/10 because physical playback took longer to reach the mic. It failed the immediate-audio target in 10/10. The first saved sample was 35–65 ms late.

| Requested lead | Actual lead range | First audio median / worst | First writer callback median / worst | Physical click median / worst | Full click |
|---|---:|---:|---:|---:|---:|
| 200 ms | 202.8–213.4 ms | 0.011 / 0.021 ms | 6.3 / 86.1 ms | 76.0 / 112.0 ms | 10/10 |
| 35 ms | 35.6–42.5 ms | 39.3 / 64.8 ms | 46.1 / 90.3 ms | 82.7 / 92.6 ms | 10/10 |

The arm clock starts when the session start is dispatched, not after the device has already begun running. A late callback can still contain earlier host-timestamped audio. The short-lead result shows why the position of the first saved sample matters more than click detection alone for live speech.
<!-- followup-physical:end -->

**Measured indicator.** A menu-bar image taken during an AVCaptureSession-only lead-in showed an orange dot. The before and after images showed the prior blue indicator. Active microphone preparation changes what the person can see before the chord. Starting the mic on bare Fn needs an explicit product decision. Keep screen capture off and perform metadata preparation only until the chord. Choose a short, visibly honest mic arm window only if that behavior is approved. Real Fn-to-Control intervals remain unmeasured in this spike.

**Measured frame-zero test.** A colored window was red on the first modifier and blue on the chord. A live-only capture had blue in frame zero at 171 ms to first append. The pre-chord screenshot appended at 21 ms, but it showed red at media time zero and blue only in the next frame at 56.7 ms. This fails the chord-picture test. The on-chord screenshot took 50 ms, appended at 59 ms, and decoded to blue at zero and blue at the 60 ms live join. That is one stable-color success. A snapshot requested on the chord can still miss transient content before its actual sampling time.

### 2. Launch isolation and bundle permission

<!-- followup-launch:begin -->
**Measured.** `python3 launch_matrix.py` copied one build to a fixed executable path, ad hoc signed it, and verified each successful take with an independent frame decode. It then started two separate CLI processes together for each of three trials. Finally it changed the Mach-O bytes via a linker section, re-signed with the same identifier and used the same executable path and shell context. The code-directory hash changed. Preflight remained `screen=true microphone=3` in both variants.

| Condition | Successes | Failures |
|---|---:|---|
| Sequential, same signed binary | 6/6 | 0 |
| Simultaneous starts, two processes per pair | 0/6 | 3 display-enumeration timeouts, 3 stream-start timeouts |
| Rebuilt and ad hoc re-signed, same path and identifier, sequential | 6/6 | 0 |

Simultaneous starts reproduced an intermittent-failure class under controlled overlap. The two tested signing hashes worked in the shell when started sequentially. This isolates concurrency for these tests. It does not attribute all historical `-3801` or `-3805` events to the same mechanism or establish how a grant behaves after rebuilding a signed app.

**Measured permission boundary.** `python3 bundle_trial.py --output TEMP` built, ad hoc signed, verified and launched a real `LSUIElement` app through LaunchServices. Screen Capture Research (`com.almanac.research.capture-trial`) reported `screen=false` and `microphone=0` (not determined). The shell preflights were already authorized. This demonstrates different effective grants for these launch contexts.

**Blocked at the requested grant checkpoint.** The test app needs **Screen & System Audio Recording** and **Microphone** consent for its own identity. The harness requested neither grant and recorded 0/55 cycles before stopping. Retain and reuse the same signed bundle for the later run. Tasks 3–7 remain unverified in this pass because the coordinator requested a stop at the consent checkpoint.
<!-- followup-launch:end -->
