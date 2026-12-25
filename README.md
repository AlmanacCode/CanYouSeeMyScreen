<p align="center">
  <img src="design/readme-banner.png" alt="Can You See My Screen? — Hold fn + control, draw on your screen, and talk. Your agent sees what you meant." width="100%" />
</p>

<table>
<tr>
<td align="center" valign="middle" width="250">
  <a href="https://github.com/AlmanacCode/CanYouSeeMyScreen/releases/latest/download/CanYouSeeMyScreen.dmg"><img src="design/download-mac.svg" alt="Download for Mac" width="220" /></a>
</td>
<td valign="middle" width="650">

```sh
brew install --cask almanaccode/tap/canyouseemyscreen
```

</td>
</tr>
</table>

**Show your coding agent what’s on your screen in one shortcut.**

Hold `fn + control` to record your screen and voice. Move your pointer to draw. Let go to paste your words and a local recording reference into your agent’s chat.

## Demo

[![Watch the 64-second demo on YouTube. Rohan circles the spot for a mute button in Duck Game Friends.](design/demo.jpg)](https://www.youtube.com/watch?v=Y9Vh-3S7oY0)

“Can we add a mute button over here?” Watch how the agent figures out where *here* is.

[Watch on YouTube](https://www.youtube.com/watch?v=Y9Vh-3S7oY0) · [Download the MP4 (33 MB)](https://github.com/AlmanacCode/CanYouSeeMyScreen/releases/download/v0.4.4/CanYouSeeMyScreen-demo.mp4)

## Install with your agent

Paste this into Claude Code, Codex, or Cursor on your Mac:

> Install Can You See My Screen with `brew install --cask almanaccode/tap/canyouseemyscreen` if Homebrew is available.
> Otherwise [download the latest DMG](https://github.com/AlmanacCode/CanYouSeeMyScreen/releases/latest/download/CanYouSeeMyScreen.dmg), mount it, and drag **Can You See My Screen.app** into `/Applications`.
> Open it so I can grant Microphone, Screen Recording, Accessibility, and Speech permissions, then verify `see --help` works.

## Why not just send frames or raw video?

Sending raw video or 1 fps screenshots to a coding agent breaks down fast:

- **Full-res 1 fps screenshots** burn ~50,000 visual tokens per recording (~218K for a 3-minute walkthrough).
- **Native MP4 readers** downsample frames aggressively (missing small UI text and brief flashes), drop audio on several harnesses, or refuse `.mp4` entirely (Claude Code).
- **Multi-command CLIs** go unused — in real agent sessions, agents ignored 7+ specialized subcommands and fell back to `ffmpeg` loops.

So we built **`see`**: one coarse-to-fine command that pairs a pre-built overview sheet of your main events (marks, post-click results, app/screen switches) with your clean timestamped transcript, then lets the agent zoom into any second or region on demand.

### Blind benchmark (25 real recordings, 3 frontier models)

Every model answered the same frozen set of real UI, interaction, and bug-report questions blind, graded under an identical rubric:

| Reader | Old 13-verb CLI (`0.3`) | New `see` (1 command) | Avg tokens / recording | Saving vs. naive 1 fps |
| --- | ---: | ---: | ---: | ---: |
| **GPT-6.3 Astra** | 17/25 (68%) | **21/25 (84%)** | **3,189** | **93.6% cheaper** |
| **Claude Opus 5.6** | 13/25 (52%) | **18/25 (72%)** | **5,670** | **88.6% cheaper** |
| **Gemini Neon** | 19/25 (76%) | **16/25 (64%)**\* | **4,759** | **90.4% cheaper** |
| **Pooled** | **49/75 (65.3%)** | **55/75 (73.3%)** | **4,539** | **90.9% cheaper** |

\* *Wrong answers across all 3 models dropped from 6 → 4 (Neon's `Partly` grades were over-claiming root causes rather than missing visual evidence; all 3 models hit 8/8 marks on the multi-circle edit checklist).*

## How you use it

1. **Hold `fn + control`** — starts recording the display under your pointer and your microphone (shortcut is customizable in Settings).
2. **Move to draw** — circle, box, or underline anything on screen without clicking. Your blue trail is captured directly in the video.
3. **Press `Space` to lock hands-free** — tap `fn` (or click the notch indicator) when you're done. Press `Escape` to cancel.
4. **Release to paste** — your transcript and local folder mention land right in your focused chat box:

```text
Make this completion toast match the one we have in Tasks
@~/Movies/CanYouSeeMyScreen/2026-12-21-2218
```

**Already talking in Wispr Flow?** With the default shortcuts and Wispr selected, press `fn + Space` to start dictating hands-free. Tap `Control` by itself, or hold it while you talk, when you want to show your screen. Tap `fn` to finish both. The message includes your full Wispr dictation. Video and captions start with the screen recording. If Wispr fails, Apple can recover only speech captured during the video.

The app lives quietly in the notch (or menu bar on external displays) with no Dock icon by default.

### Share a recording

Click the notch and choose a recent recording.

- **Copy** offers your words and the local folder reference along with the MP4. The receiving app chooses which format to paste.
- **Share** opens a preview with playback and subtitles. Choose **Copy video** for just the MP4 or **Share…** to open the macOS share sheet.

Copy and Share include subtitles by default when a transcript is available. You can turn them off for one video or change the default in **Settings → Recording → Shared videos**. The original stays unchanged.

## How your agent reads it (`see`)

Setup installs the `see` binary at `~/.local/bin/see` and the `see-my-screen` skill for **Claude Code, Codex, Cursor, Gemini CLI, GitHub Copilot, OpenCode, Amp, and Windsurf**.

```sh
see                             # latest 10 recordings (duration + first words)
see REC                         # overview image and full transcript alongside event counts
see REC 10                      # before / during / after 0:10
see REC 9..14                   # 6 panels across 0:09–0:14 (add --every 0.5 for denser steps)
see REC 9..14 --events          # click locations, mark crops and window changes (text only)
see REC 9..10 --frames          # consecutive frames with movie timestamps, up to 16 per sheet
see REC "copy button"           # every spoken match, pictures for the first three
see REC 13 28 41 50             # pack chosen timestamps into 1 contact sheet
```

Times accept seconds or `m:ss.sss`. Open the file on the `Sheet:` line. Add `--zoom` to a picture query for a steady crop around the pointer or use `--zoom x,y,w,h` in percentages of the video. Use `--full` for the pixels in the recorded video.

Speech times are approximate. If a remark refers to something that just happened, check the preceding clicks with `--events`. Use `--frames` for short transitions that evenly spaced samples may miss. The first panel shows the frame already on screen at the start. Follow the continuation when more frames remain.

Every recording folder (`~/Movies/CanYouSeeMyScreen/<take>`) also pre-builds `overview.jpg` and `README.md`, so even an agent that reads the folder directly without running the CLI gets the same overview.

## Privacy & local-first

- **100% local by default.** Recordings, frames, transcripts, and pointer events stay in `~/Movies/CanYouSeeMyScreen/` and are deleted after 24 hours (configurable in Settings).
- **Update checks.** Once a day the app asks GitHub whether there is a newer version. Nothing about you or your recordings is sent, and you can turn it off in Settings.
- **No keylogging.** Plain keyboard typing is never recorded — only your shortcut, pointer path, clicks, and frontmost app/window switches.
- **Your choice of speech engine.** Run **Apple Speech** completely on-device, or connect your own local **Wispr Flow** app.

## Install & permissions

Requires **macOS 15 (Sequoia) or later** on Apple silicon.

- **Homebrew:** `brew install --cask almanaccode/tap/canyouseemyscreen`
- **DMG:** Download from [Releases](https://github.com/AlmanacCode/CanYouSeeMyScreen/releases/latest) and drag **Can You See My Screen** into `/Applications`.

First-run setup walks you through four macOS permissions: **Microphone** (voice), **Screen Recording** (display capture while holding the shortcut), **Accessibility** (global `fn + control` shortcut), and **Speech Recognition** (on-device timing & transcription).

## Build from source

Requires macOS 15+, Swift 6 (Xcode Command Line Tools), and a **Developer ID Application** certificate in your keychain so macOS privacy permissions persist across rebuilds:

```zsh
export CYSMS_SIGN_IDENTITY="<your-developer-id-sha1>"
scripts/bundle.sh              # build dev app and install to ~/Applications
scripts/bundle.sh --no-install # build into .build/bundle/ only
scripts/test.sh                # run test suite
```

For signed & notarized release DMGs, see [docs/releasing.md](docs/releasing.md).

## License

Released under the [MIT License](LICENSE). Third-party notices are in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
