# Foundations: what the build team should follow

**Status: proposed, 2026-12-20.** Not yet approved by the owner. Evidence is
in [app-foundations.md](../../research/app-foundations.md) and
[transcription-apple.md](../../research/transcription-apple.md). Each line
below says whether it was tested on this Mac or read in a document.

## Choices

1. **Build with SwiftPM.** One `Package.swift`. `scripts/bundle.sh` makes and
   signs the `.app`, and CI runs the same script. Open the package in Xcode
   for previews, the debugger and Instruments. Keep no generated or
   hand-edited project file in the repository. *Tested: cold build 43 s,
   incremental 1–3 s, bundling 0.4–2 s.*
2. **Set macOS 26 as the minimum.** It gives `SpeechTranscriber` and reaches
   about 90% of Macs. Use macOS 27 APIs behind `#available` checks. *Read.*
3. **Use Xcode 27.x (Swift 6.4) with the macOS 27 SDK and the Swift 6
   language mode.** Set default `MainActor` isolation for the app and UI
   modules only. *Read; the language mode is tested on Swift 6.0.*
4. **Modules:**
   - `CYSMSCore`: the recording format, shared by the app and the CLI.
   - `CaptureCore`
   - `Transcription`
   - `DesignSystem`: every shared component.
   - `AgentSetup`
   - the app
   - `cysms`

   *Tested: this layout builds and bundles.*
5. **Real-time path.**
   - One serial queue per capture session, owned by the sink. The sink is
     `@unchecked Sendable` and states the queue invariant in a comment.
   - Only `Sendable` value snapshots go to the `MainActor`.
   - No actor hop per frame.

   *Tested: compiles in strict mode.*
6. **CLI.**
   - Plain Swift with Foundation and a hand-written argument `switch`. No
     ArgumentParser.
   - Universal binary: build one `--triple` per architecture and join with
     `lipo`.
   - Sign it before the app.

   *Tested: 2.6–3.3 ms start-up and 53 KB, against 5–6 ms and 1.6 MB with
   ArgumentParser.*
7. **Install the CLI** by copying it to `~/.local/bin/cysms`. Add that folder
   to `~/.zprofile` only if needed and only after asking. Re-copy the CLI when
   the app updates. *Tested: a symlink into the app breaks when the app
   moves; a copy keeps working; `/usr/local/bin` needs admin.*
8. **Install the skill.**
   - Put the real folder in `~/.agents/skills/<name>`.
   - Add symlinks in `~/.claude/skills/` and `~/.gemini/config/skills/`.
   - Read the agent table from a vendored `agents.json`, pinned to a
     `vercel-labs/skills` release tag (MIT).

   *Read.*
9. **Sign every build, development builds included, with the Developer ID
   identity and the hardened runtime.** Never sign ad hoc. Give development
   builds their own bundle ID. *Tested: ad hoc builds lose every grant on
   rebuild, and Developer ID builds keep them.*
10. **Entitlements:** `com.apple.security.device.audio-input` only, with no
    sandbox. Usage strings for the microphone and the screen. *Read.*
11. **App lifecycle.**
    - `LSUIElement` set, so there is no Dock icon. Switch to `.regular` only
      while a normal window is open.
    - `SMAppService.mainApp` for open at login.
    - A single-instance check at launch.
    - Quit and reopen through a helper, for after the Screen Recording grant.

    *Tested: reopening took 0.27–0.30 s.*
12. **Fonts:** bundle Host Grotesk (and JetBrains Mono if used) with their
    `OFL.txt`. Register them at launch. *Tested; licence read.*
13. **Icon:** an `.icns` made from `design/logo` with `iconutil`. *Tested.*
14. **Ship** a notarised DMG with Sparkle 2.11 updates. *Read; the signed DMG
    is tested: 989 KB in 5.2 s.* Add a Homebrew cask once the repository is
    public and meets Homebrew's rules (75 stars and 30 days old). Use our own
    tap before then.
15. **CI:** the GitHub `xcode-27` runner. It runs build, test, bundle,
    package, and notarise with an App Store Connect API key. *Read.*
16. **Transcription.**
    - Hide every engine behind `TranscriptionEngine` / `TranscriptionSession`.
      Words carry times on the recording's clock, as `settled` and
      `tentative` words. `prepare` runs before key-down. *Tested: compiles.*
    - The default engine is `SpeechTranscriber`, streaming. *Read; not
      testable until the macOS 26 SDK is installed.*
    - Measure developer speech before V1. If Apple misses it, offer a
      downloadable local model (Parakeet through FluidAudio). *Tested: Apple's
      older engine got 4 of 24 developer terms right; whisper `small.en` got
      21 of 24, adding about 0.3–0.7 s.*
    - Do not use `SFSpeechRecognizer`. *Tested: fast, but poor on developer
      speech, and it needs an extra prompt.*

## Measured delay after release (tested, text-to-speech audio)

| Engine | 3–5 s clip | 16–18 s clip |
| --- | --- | --- |
| `SFSpeechRecognizer` on-device, streaming | 40–115 ms | 406–1,662 ms |
| whisper.cpp `base.en`, warm | about 134 ms | about 321 ms |
| whisper.cpp `small.en`, warm | about 325 ms | about 664 ms |
| `SpeechTranscriber` | not measurable on this Mac yet | — |

## What needs the owner

1. **Install Xcode 27 (or at least the Command Line Tools for Xcode 27.3).**
   This needs his password. Without it there is no macOS 26 SDK, no
   `SpeechTranscriber`, no asset catalogs and no previews. The first task
   after installing is to measure `SpeechTranscriber` on the same clips.
2. **Notarisation credentials.** Create an App Store Connect API key, or run
   `xcrun notarytool store-credentials` once. Store them as CI secrets.
3. **Grant permissions for the remaining checks.** Screen Recording: whether a
   relaunch is still needed on macOS 27, and how often the monthly alert
   appears. Also answer the Speech Recognition prompt that is waiting for the
   spike.
4. **Record 20 real dictation clips** for the transcription test. The current
   clips are synthetic voices.
5. **Agent logos.** He asked for real coloured logos. Anthropic and Google
   require approval in advance. Should we ask them, or show a plain glyph for
   those two?
6. **Project licence** (open question 12). MIT is the norm for Mac utilities.
   Apache-2.0 adds a patent grant.
7. **`brew install`** (open question 11). This is possible once the
   repository is public and meets Homebrew's rules. Our own tap works before
   then.
8. **Default transcription engine** once measured. If Apple's engine is weak
   on developer speech, does a 450–600 MB download for a better engine fit
   setup?
9. **macOS 26 as the minimum.** This leaves out macOS 15 (about 7.5% of
   Macs).
