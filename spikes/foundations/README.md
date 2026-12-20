# Foundations spikes

Small builds that test the choices in
[docs/research/app-foundations.md](../../docs/research/app-foundations.md) and
[docs/research/transcription-apple.md](../../docs/research/transcription-apple.md).
They ran on 2026-12-20 on an Apple M3 Pro with macOS 27.2.1, using Swift 6.0.2
from the Command Line Tools (SDK 15.1). Xcode was not installed.

Signing scripts read the identity from `CYSMS_SIGN_IDENTITY`, which holds the
SHA-1 from `security find-identity -v -p codesigning`. Never write the
identity's name or team in a file. Without the variable, `bundle.sh` stops.
Set `CYSMS_ADHOC=1` to accept an ad hoc signature instead; an ad hoc build
loses every permission grant when it is rebuilt. `speech/scripts/run.sh` warns
and signs ad hoc.

| Folder | What it proves | Run |
| --- | --- | --- |
| `app-spm/` | SwiftPM alone builds the app, the CLI, a shared core, a design-system module and the capture-path pattern. A script bundles them into a signed `.app` with no Dock icon, a bundled font, an `.icns` icon and the CLI in `Contents/Helpers`. Also tested: a login item, a single running copy, quit and reopen, and a signed DMG. | `scripts/bundle.sh`, then `.build/bundle/CanYouSeeMyScreen.app/Contents/MacOS/CanYouSeeMyScreen --selftest` |
| `app-spm/scripts/requirement-survives-rebuild.sh` | Whether a rebuilt app still matches the code requirement that macOS saved when the user granted a permission. | Run it twice: once with `CYSMS_ADHOC=1`, once with `CYSMS_SIGN_IDENTITY` |
| `app-spm/scripts/package.sh` | Builds the DMG, signs it, and notarises it when `CYSMS_NOTARY_PROFILE` names a `notarytool` keychain profile. | `CYSMS_SIGN_IDENTITY=… scripts/package.sh` |
| `xcodegen/` | The same app described as an XcodeGen project. `xcodegen generate` works. `xcodebuild` cannot run without Xcode. | `xcodegen generate` (the `.xcodeproj` is ignored) |
| `cli-startup/` | Start-up time of a Swift CLI: bare, with Foundation, with JSON decoding, with AVFoundation, and with ArgumentParser. | `bench/run.sh` (results in `bench/results.txt`) |
| `speech/` | On-device `SFSpeechRecognizer`, fed audio in real time: the delay from the end of the audio to the final text, word times, and vocabulary hints. `TranscriptionKit` is the proposed engine interface. It compiles. | `scripts/make-audio.sh`, then `CYSMS_SIGN_IDENTITY=… scripts/run.sh audio/*.wav` (results in `results/`) |

Notes:

- The speech spike is a real `.app` started with `open`, so macOS asks the app
  for permission, not the terminal. The first run shows a Speech Recognition
  prompt. Sign it with the Developer ID identity, or each rebuild asks again
  ([quirk](../../docs/quirks/adhoc-signature-loses-permissions.md)).
- `app-spm/scripts/bundle.sh` downloads Host Grotesk (SIL OFL 1.1) into
  `.build/fonts` once. The real app commits the font and its `OFL.txt`.
- `CYSMS_ARCHS="arm64 x86_64"` fails without Xcode. Build one `--triple` per
  architecture and join them with `lipo`
  ([quirk](../../docs/quirks/swiftpm-universal-needs-xcode.md)).
