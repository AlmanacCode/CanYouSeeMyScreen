# App foundations: build, platform, layout, shipping

Researched and tested on 2026-12-20. The test Mac is an Apple M3 Pro with
macOS 27.2.1 (26B131). It has Swift 6.0.2 from the Command Line Tools with the
macOS 15.1 SDK only. Xcode is not installed. The spikes are in
[`spikes/foundations/`](../../spikes/foundations/README.md).

Each claim has one of three marks:

- **Tested**: a spike was run on this Mac. The result is given.
- **Read**: taken from a linked document.
- **Guess**: our own inference, not checked.

The build plan that follows from this page is in
[drafts/architecture/foundations.md](../drafts/architecture/foundations.md).
Transcription has its own page:
[transcription-apple.md](transcription-apple.md).

## Summary

| Question | Answer | Basis |
| --- | --- | --- |
| Build system | SwiftPM is the source of truth. One script makes the `.app` bundle. A generated Xcode project is optional, for previews and Instruments. | Tested |
| macOS floor | macOS 26. | Read (adoption data, APIs); guess (ship date) |
| Toolchain | Xcode 27.x (Swift 6.4, macOS 27 SDK). Swift 6 language mode. | Read; this Mac cannot build for 26 yet |
| Modules | One package: `CYSMSCore`, `CaptureCore`, `Transcription`, `DesignSystem`, `AgentSetup`, the app, and the CLI. | Tested (layout compiles and bundles) |
| CLI | Plain Swift with Foundation and no ArgumentParser. Arm64 and x86_64 joined with `lipo`. Copied to `~/.local/bin`. | Tested |
| Signing | Developer ID for every build, including development builds. Hardened runtime. Never ad hoc. | Tested |
| Shipping | A notarised DMG with Sparkle 2 updates. Later, a Homebrew cask. | Read; DMG tested, notarisation not |

## 1. Build system

### What was tested

| Approach | Result on this Mac |
| --- | --- |
| **SwiftPM + bundle script** (`spikes/foundations/app-spm`) | **Works.** `swift build -c release` builds the app, the CLI, the shared core, the design-system module and the capture module. `scripts/bundle.sh` then builds the `.app`: Info.plist, an `.icns` made from `design/logo` with `iconutil`, Host Grotesk with its `OFL.txt`, the CLI in `Contents/Helpers`, and a Developer ID signature with the hardened runtime. **Cold release build 43 s. Incremental build 1–3 s. Bundle and sign 0.4–2 s.** The app is 956 KB. |
| **XcodeGen** (`spikes/foundations/xcodegen`) | `xcodegen generate` takes 75 ms and makes a project with the same targets. It cannot build here: `xcodebuild` needs full Xcode. XcodeGen's `info:` and `entitlements:` keys rewrite those files on each generate. They blanked our shared Info.plist and entitlements ([quirk](../quirks/xcodegen-rewrites-plist.md)). Use the `INFOPLIST_FILE` and `CODE_SIGN_ENTITLEMENTS` build settings instead. |
| **Hand-made `.xcodeproj`** | Not tried. Merge conflicts in `project.pbxproj` are the usual reason teams leave it (guess). |
| **Tuist** | Not installed; not tried. It does the same job as XcodeGen with more machinery (guess). |

Things SwiftPM alone cannot do without Xcode (tested):

- **Asset catalogs.** `actool` is not in the Command Line Tools, so `.xcassets`
  cannot be compiled. Make the icon with `iconutil`. Ship colours and images as
  code or loose files.
- **`#Preview`.** The macro fails because `PreviewsMacros` is missing. The
  `@Observable` and `@State` macros compile.
- **Universal binaries in one step.** `swift build --arch arm64 --arch x86_64`
  needs `xcbuild`. Build each `--triple` separately and join them with `lipo`.
  The x86_64 cold build took 44 s
  ([quirk](../quirks/swiftpm-universal-needs-xcode.md)).

With Xcode 27 installed, `swift build` gains the Xcode toolchain and SDK, but
none of the three limits above goes away when building outside Xcode (guess).

### Recommendation

**SwiftPM is the source of truth.** `Package.swift` lists every module. One
script, `scripts/bundle.sh`, makes the `.app`, and CI runs the same script.
Reasons:

- It builds and runs today without Xcode (tested).
- There is no generated or hand-edited project file to keep in step. That
  suits an open-source repository with agent contributors.
- Opening `Package.swift` in Xcode gives previews, the debugger and
  Instruments for each module (read:
  [Xcode: creating a standalone Swift package](https://developer.apple.com/documentation/xcode/creating-a-standalone-swift-package-with-xcode)).
  The `.app` comes only from the script, so permission prompts and signing
  always behave the same.
- Keep the XcodeGen `project.yml` out of the repository unless a contributor
  needs an app target in Xcode. It works, but it is a second description of
  the same build.

## 2. macOS floor and toolchain

### What each floor gives (read)

| Floor | What it adds for this app | Source |
| --- | --- | --- |
| 15 | `SCRecordingOutput` (screen, system audio and microphone straight to a file), `captureMicrophone`. Without it the app must write the file itself. | [ScreenCaptureKit updates](https://developer.apple.com/documentation/updates/screencapturekit) |
| 26 | **`SpeechAnalyzer` / `SpeechTranscriber`**: on-device speech about four times more accurate than `SFSpeechRecognizer`, with word timing, and no Speech Recognition prompt. `Observations` async sequence. Swift 6.2 main-actor default mode. | [SpeechAnalyzer](https://developer.apple.com/documentation/speech/speechanalyzer), [Asking permission](https://developer.apple.com/documentation/speech/asking-permission-to-use-speech-recognition), [Observations](https://developer.apple.com/documentation/observation/observations) |
| 27 | `SCClipBufferingOutput` (save the last N seconds without stopping), `CaptureInputSequenceProvider` (feed the microphone straight to the speech analyzer). SwiftUI `@State` as a macro. | [SCClipBufferingOutput](https://developer.apple.com/documentation/screencapturekit/scclipbufferingoutput), [Speech updates](https://developer.apple.com/documentation/updates/speech) |

Adoption (read, [TelemetryDeck macOS versions](https://telemetrydeck.com/survey/apple/macOS/versions/),
week of 2026-11-23; the sample leans towards developers): macOS 26 about 61%,
macOS 27 about 32%, macOS 15 about 7.5%. macOS 27 runs only on Apple silicon.
macOS 26 also runs on four Intel Macs
([macOS Golden Gate](https://en.wikipedia.org/wiki/MacOS_Golden_Gate),
[macOS Tahoe](https://en.wikipedia.org/wiki/MacOS_Tahoe)).

### Recommendation: macOS 26

- A 26 floor reaches about 9 in 10 Macs. A 27 floor reaches about a third
  today (read).
- The two things the product is judged on are both better at 26 than at 15.
  Speech accuracy is about four times better, with word times (read). There is
  no extra privacy prompt in setup (read; not yet tested on a clean account).
- Nothing in macOS 27 is needed for V1. Use `if #available(macOS 27, *)` for
  `CaptureInputSequenceProvider` and clip buffering if they prove faster
  (guess).
- A 26 floor still allows the four Intel Macs that cannot run 27. They have no
  notch and are slow at on-device speech (guess). Build a universal binary;
  there is no reason to block them.

**This Mac cannot build for a 26 floor yet.** The 15.1 SDK has no
`SpeechAnalyzer`. Building needs the Command Line Tools for Xcode 27.3, or
Xcode 27. Both need the owner's password. The spikes therefore use a 15 floor
and `SFSpeechRecognizer`.

### Toolchain (read)

- Xcode 27.0–27.3 ship **Swift 6.4** and need macOS 26.6 or later on the build
  Mac. Xcode 27 does not run on Intel Macs
  ([Xcode 27.3 release notes](https://developer.apple.com/documentation/xcode-release-notes/xcode-27_3-release-notes)).
- GitHub's `xcode-27` runner image has Xcode 27.0–27.3 and CLT 27.3. It
  became generally available on 2026-11-23
  ([runner images](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md)).
  `macos-latest` still defaults to Xcode 26.6.
- Use the **Swift 6 language mode** in every target (tested: the spikes use
  `swiftLanguageModes: [.v6]`). With Swift 6.2 and later, also set
  **default isolation to `MainActor`** for the app and UI modules, but not for
  `CaptureCore`, `Transcription` or the CLI (read:
  [Swift 6.2 released](https://www.swift.org/blog/swift-6.2-released/); not
  testable on Swift 6.0).

## 3. Module layout

Tested: the layout below (minus `Transcription` and `AgentSetup`) builds as
one package and bundles. The CLI links only `CYSMSCore`; it stays 53 KB.

```
Package.swift
Sources/
  CYSMSCore/        Recording format, paths, the manifest, settings keys. Foundation only. App and CLI share it.
  CaptureCore/      ScreenCaptureKit + microphone + writer. Real-time; no UI.
  Transcription/    The engine interface and the Apple, Wispr Flow and later engines.
  DesignSystem/     Tokens (colour, type, spacing, motion), fonts, the shared components (Key, Button, Panel).
  AgentSetup/       Agent detection, the skill installer, the CLI installer. Reads the vendored agents.json.
  CanYouSeeMyScreen/ The app: notch, panel, library, setup, settings. Composes the modules above.
  cysms/            The CLI. Links CYSMSCore only, plus AVFoundation for frames.
Resources/          Fonts with OFL.txt, agents.json, the skill folder.
Tests/              One target per module that has logic worth testing.
scripts/            bundle.sh, package.sh, snapshot-agents.
```

Rules:

- **`CYSMSCore` is the contract between the app and the CLI.** The on-disk
  layout of a recording is defined once, here.
- **`DesignSystem` holds every shared component.** Feature code draws no key,
  button or panel of its own. This matches the owner's rule of one font
  family, square buttons and one key drawing everywhere.
- **Only the app target knows about AppKit lifecycles.** Modules are testable
  alone.
- The existing spikes (`capture`, `shortcut`, `notch`) map onto
  `CaptureCore`, an `Input` area of the app (or its own module once it grows)
  and `DesignSystem`/`Motion`.

## 4. Swift 6 concurrency on the real-time path

Tested: `spikes/foundations/app-spm/Sources/CaptureCore/CapturePipeline.swift`
compiles in Swift 6 strict mode:

- ScreenCaptureKit delivers samples on **one serial queue the sink owns**.
  The sink is a `final class` marked `@unchecked Sendable`. The comment states
  the invariant: every stored property is used only on that queue. The code
  checks it with `dispatchPrecondition`. No actor hop happens per frame.
- The UI receives only small `Sendable` value snapshots, sent with
  `Task { @MainActor in … }`.
- The session that starts and stops capture is `@MainActor`. Only control
  runs there, never the sample path.
- Swift 6.0 reports "sending 'stream' risks causing data races" on
  `SCStream.startCapture()`. Use `@preconcurrency import ScreenCaptureKit`
  until the SDK annotates it
  ([quirk](../quirks/screencapturekit-swift6-sending.md)). Check again with
  the macOS 27 SDK.

Guess: use an actor for slow, shared state, such as the recording library and
the transcript store, and not for anything that runs per frame or per audio
buffer.

## 5. The CLI

### Start-up time (tested)

`spikes/foundations/cli-startup` built five variants. Each was launched 300
times per round in three interleaved rounds with `posix_spawn`, warm.

| Variant | Median start-up | Binary |
| --- | --- | --- |
| `/usr/bin/true` (floor of the test) | 1.0–1.1 ms | — |
| Swift, no Foundation | 1.6–1.7 ms | 53 KB |
| Swift + Foundation | 2.6–3.3 ms | 54 KB |
| + JSONDecoder of a manifest | 4.0–4.6 ms | 54 KB |
| + AVFoundation and ImageIO linked | 3.8–4.4 ms | 56 KB |
| + swift-argument-parser | 5.0–5.8 ms | **1.6 MB** |

Results are in [`bench/results.txt`](../../spikes/foundations/cli-startup/bench/results.txt).

- **No ArgumentParser.** It doubles start-up and makes the download 30 times
  larger. A command set this small fits a hand-written `switch` with one
  `usage` text.
- **`-static-stdlib` is not possible** on Apple platforms (tested; SwiftPM
  rejects it). The Swift runtime comes from the OS.
- Developer ID signing with the hardened runtime added about 0.3 ms (tested).
- Every variant starts well under 10 ms. An agent will not notice the start-up
  time. The work, frame extraction and grids, is what to optimise (guess).

### Universal binary (tested)

Build `--triple arm64-apple-macosx26.0` and `--triple x86_64-apple-macosx26.0`,
then `lipo -create`. Sign the CLI with the hardened runtime **before** signing
the app (read:
[notarisation requirements](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)).

### Putting `cysms` on the PATH (tested)

- `/usr/local/bin` is the only folder on the default PATH that a user might
  write to. On this Mac it is owned by root and **not writable without an
  admin password** (tested). On Apple silicon, Homebrew lives in
  `/opt/homebrew`, so `/usr/local/bin` is often root-owned (guess).
- `~/.local/bin` is not on a fresh account's PATH. A login shell with an empty
  profile gets only `/etc/paths` (tested).
- **A symlink into the app bundle breaks when the app is moved** (tested:
  `No such file or directory`, exit 127). It survives an update in place at
  the same path (tested).
- **A copy of the binary keeps working after the app moves or is deleted.**
  It links only system libraries, and its signature stays valid (tested). The
  copy has the `com.apple.provenance` attribute and no quarantine attribute
  (tested).

**Recommendation:**

1. Setup copies `Contents/Helpers/cysms` to `~/.local/bin/cysms`. No admin
   password is needed.
2. If `~/.local/bin` is not on the user's login-shell PATH, setup adds one
   line to `~/.zprofile`. It does this only after asking, and only once.
3. On each launch the app compares versions and re-copies the CLI if it is
   out of date.
4. The skill tells agents to run `cysms`. If that fails, they run
   `~/.local/bin/cysms`, so agents that start a non-login shell still work.

This is what `uv` and `claude` do (guess). Offering `/usr/local/bin` with one
admin prompt is the alternative. It is one more permission and one more
screen.

## 6. Signing, notarisation and permissions

### Grants survive rebuilds only with a real identity (tested)

macOS stores each privacy grant (Screen Recording, Microphone, Accessibility,
Input Monitoring, Speech) against the app's **designated requirement**
([TN3127](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements)).

- **Ad hoc signature:** the requirement is the code hash. After a code change,
  the rebuilt app **does not** satisfy the old requirement, so every grant is
  lost (tested with `scripts/requirement-survives-rebuild.sh`).
- **Developer ID signature:** the requirement is the identifier plus the Apple
  anchor plus the team. A rebuilt app **does** satisfy it, so grants survive
  (tested).
- **One ad hoc build can break a working setup.** The speech spike had a
  Speech Recognition grant from a Developer ID build. One ad hoc rebuild with
  the same bundle ID asked for permission again. After that, the Developer ID
  build was also stuck waiting for a prompt that nobody answered (tested). The
  cause is not known: the tccd logs are redacted
  ([quirk](../quirks/adhoc-signature-loses-permissions.md)).

**Rule: sign every build with one stable identity, development builds
included.** The spike's `bundle.sh` stops when no identity is set. It signs ad
hoc only with `CYSMS_ADHOC=1` (tested: exit 64 without either). Development
builds use the same identity with their own bundle ID (`….dev`). They then
keep their own grants and never change the grants of the installed app
(guess).

### Notarisation (read; not run)

- `notarytool` and `stapler` are in the Command Line Tools (tested: present).
  Full Xcode is not needed.
- Credentials are an App Store Connect API key (`--key`, `--key-id`,
  `--issuer`), the best choice for CI, or a keychain profile made with
  `notarytool store-credentials`
  ([Customizing the notarization workflow](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow)).
  **No profile exists on this Mac** (tested), so the DMG was signed but not
  notarised.
- Requirements: Developer ID, the hardened runtime on the app **and** on the
  CLI, a secure timestamp, and no `get-task-allow`
  ([requirements](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)).
- `spctl -a` rejects the signed app with "Unnotarized Developer ID" (tested).
  This is expected before notarisation.

### Entitlements and Info.plist (read; the spike uses them)

- `com.apple.security.device.audio-input` is needed under the hardened
  runtime, or the microphone is silent
  ([entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.device.audio-input)).
- There is **no entitlement for screen recording**. Only the privacy setting
  controls it
  ([hardened runtime](https://developer.apple.com/documentation/security/hardened-runtime)).
- Usage strings: `NSMicrophoneUsageDescription`,
  `NSScreenCaptureUsageDescription`, and
  `NSSpeechRecognitionUsageDescription` only if `SFSpeechRecognizer` is used.
  Without that key the app crashes on `requestAuthorization`
  ([doc](https://developer.apple.com/documentation/bundleresources/information-property-list/nsspeechrecognitionusagedescription)).
- No App Sandbox. The app reads other apps' settings (Wispr Flow) and writes
  into agents' skill folders (guess: the sandbox would block both).

### Screen Recording quirks to design for

- Apple's sample says the app must restart after the grant
  ([Capturing screen content](https://developer.apple.com/documentation/screencapturekit/capturing-screen-content-in-macos)).
  Not tested on macOS 27 here, because granting needs the owner. Build
  **Quit and reopen**. **Tested:** a shell helper waits for the old process to
  exit and then calls `open` on the same bundle with `--relaunched`. The new
  copy was running **0.27–0.30 s** after the request (3 runs).
- The "requesting to bypass the system private window picker" alert appears
  about once a month for apps that capture without the picker. Approvals are
  keyed by the app's path, so install in `/Applications` and update in place
  (read: [Michael Tsai](https://mjtsai.com/blog/2024/08/08/sequoia-screen-recording-prompts-and-the-persistent-content-capture-entitlement/),
  [a 26.2 report](https://github.com/anthropics/claude-code/issues/114275)).
  Not observed here.
- The keyboard permissions for fn + control are covered in
  [shortcut.md](shortcut.md).

## 7. App lifecycle

All tested in `spikes/foundations/app-spm` (`--selftest`):

- **No Dock icon:** `LSUIElement = YES`. The activation policy starts as
  `.accessory` (1). Switching to `.regular` (0) and back returned `true` both
  times. Use `.regular` only while a normal window (library, settings) is
  open (read:
  [setActivationPolicy](https://developer.apple.com/documentation/appkit/nsapplication/setactivationpolicy(_:))).
  The focus and menu-bar glitches reported when switching were not observed.
  The selftest does not show windows, so this is still a guess.
- **Open at login:** `SMAppService.mainApp`. Status is `notFound` (3) before
  the first registration, `enabled` (1) after `register()`, and
  `notRegistered` (0) after `unregister()`. The system Background Items list
  shows the app name and the developer name from the certificate. Use the
  Developer ID build, or that list shows a bare identifier (tested; read:
  [SMAppService](https://developer.apple.com/documentation/servicemanagement/smappservice)).
  Whether a notification appears when the item is added was not checked.
- **One copy only:** at launch, look for another running app with the same
  bundle ID. If one is found, activate it and quit. Tested: `open -n` on a
  running copy left one process (the same PID).
  `LSMultipleInstancesProhibited` is about several users, not this case
  ([doc](https://developer.apple.com/documentation/bundleresources/information-property-list/lsmultipleinstancesprohibited)).
- **Fonts:** register the bundled Host Grotesk at launch with
  `CTFontManagerRegisterFontsForURL` (process scope). Tested: it resolves to
  `HostGrotesk-Regular`. `ATSApplicationFontsPath` also works, but needs the
  files in a fixed folder (read).
- **Icon:** `.icns` from `design/logo/app-icon-1024.png` with `iconutil`
  (tested). Making a macOS 26 Liquid Glass icon needs Icon Composer, which
  comes with Xcode (read: [Apple icon guidance](https://developer.apple.com/design/human-interface-guidelines/app-icons)).
  This is an open choice for the owner.

## 8. Distribution and updates

- **DMG:** `scripts/package.sh` uses `hdiutil` with APFS and ULFO, plus an
  Applications link, then signs the DMG with a timestamp. Tested: **989 KB,
  5.2 s**. Notarisation runs when `CYSMS_NOTARY_PROFILE` is set. That path has
  not been run.
- **Updates: Sparkle 2.** The current release is 2.11.0 (2026-12-13). It
  needs macOS 12 or later and works under the hardened runtime with Developer
  ID and no extra entitlements. Use EdDSA keys from `generate_keys` and an
  appcast from `generate_appcast`
  (read: [releases](https://github.com/sparkle-project/Sparkle/releases),
  [documentation](https://sparkle-project.org/documentation/)). It is
  available as a SwiftPM package, and the bundle script copies
  `Sparkle.framework` into `Contents/Frameworks` (guess; not built here).
- **Hosting:** release assets in a private GitHub repository need sign-in.
  Until the repository is public, host the DMG and appcast elsewhere, or wait
  (read: Sparkle docs; GitHub behaviour is a guess).
- **Homebrew cask:** this needs notarisation, and the repository needs 75
  stars (225 if the owner submits it), and must be at least 30 days old. Until
  then, use our own tap
  (read: [Acceptable casks](https://github.com/Homebrew/brew/blob/master/docs/Acceptable-Casks.md)).
  A cask can install the CLI as a `binary` stanza that points into the app
  (guess). This is the owner's question 11.

## 9. Skills and agents (read)

From the earlier table
([Skill-locations](../../design/archive/2026-12-20-show-rejected/Skill-locations.md)),
checked again on 2026-12-20 against
[vercel-labs/skills](https://github.com/vercel-labs/skills), which is MIT
licensed:

- The latest release is **1.11.0** (2026-12-14). `main` has PR #3126
  (2026-12-17), which moves about 44 agents to the shared
  `~/.agents/skills`. It has not been released. **Pin to a release tag, not
  `main`.**
- To install, write the real folder to `~/.agents/skills/<name>`. That covers
  Codex, Gemini CLI, Cursor, OpenCode, Amp, Copilot CLI, Windsurf/Devin and
  about 40 others. Add a symlink at `~/.claude/skills/<name>` for Claude Code
  (respect `CLAUDE_CONFIG_DIR`). Add one at `~/.gemini/config/skills/<name>`
  for Antigravity. This is what `skills` on `main` does
  ([installer.ts](https://github.com/vercel-labs/skills/blob/main/src/agents/installer.ts)).
- Snapshot the agent table into `Resources/agents.json` with a script pinned to
  a tag. Keep the MIT notice. Make the script fail when it meets a
  detection function it does not know, so that drift is noticed.
- Write `SKILL.md` to the strict spec: a lowercase `name` equal to the folder
  name, and a `description` of at most 1,024 characters that says when to use
  the skill first. Codex no longer shows descriptions by default, so the name
  must make sense alone
  ([Agent Skills spec](https://agentskills.io/specification),
  [Codex skills](https://developers.openai.com/codex/skills)).
- **Logos:** Anthropic and Google require approval in advance before their
  logos are used. OpenCode and GitHub allow "works with" use. Ask before
  shipping coloured logos
  ([Anthropic](https://www.anthropic.com/legal/trademark-guidelines),
  [Google](https://partnermarketinghub.withgoogle.com/brands/google/trademarks-and-terms/terms-and-conditions/),
  [OpenCode](https://opencode.ai/brand),
  [GitHub](https://brand.github.com/foundations/logo)).
  The owner asked for real coloured logos. This is a decision for the owner.

## 10. Licences (read)

- **Host Grotesk** and **JetBrains Mono** are both SIL OFL 1.1 with no
  Reserved Font Name. They may be bundled if each copy carries the copyright
  notice and `OFL.txt`. Ship them in `Contents/Resources/Fonts/` (the spike
  does this) and list them on an Acknowledgements page
  ([Host Grotesk](https://github.com/google/fonts/tree/main/ofl/hostgrotesk),
  [JetBrains Mono](https://github.com/JetBrains/JetBrainsMono/blob/master/OFL.txt)).
- **Project licence** (owner's question 12): MIT is the norm for small Swift
  Mac utilities (Maccy, Rectangle, Stats, Sparkle). Apache-2.0 adds a patent
  grant (MeetingBar). GPL-3.0 projects (Ice, Loop, VoiceInk) cannot be reused
  in MIT code. Our dependencies are Sparkle (MIT) and the skills table (MIT),
  and both fit either choice. Not legal advice.
- Never copy code from GPL notch apps (boring.notch, Atoll). DynamicNotchKit
  and NotchDrop are MIT ([research](https://github.com/MrKai77/DynamicNotchKit)).

## 11. CI (read; not run)

- GitHub Actions `xcode-27` runner: run `swift build`, `swift test`,
  `scripts/bundle.sh`, and `scripts/package.sh` with the Developer ID
  certificate imported into a temporary keychain. Notarise with an App Store
  Connect API key stored as secrets (guess, standard).
- The `macos-15` images start deprecation in 2026 and are unsupported by
  2027-11-29. Do not build on them
  ([runner images](https://github.com/actions/runner-images)).

## What is still unverified

- Building for macOS 26 and 27 with Swift 6.4. This needs CLT 27.3 or Xcode 27.
- A full notarisation round trip. This needs notary credentials.
- Screen Recording: whether a relaunch is needed after the grant on 27, and
  how often the monthly alert appears. This needs the owner to click through.
- `SpeechAnalyzer` permission behaviour on a clean account.
- Glitches when switching the Dock icon with windows shown, and the login-item
  notification text.
- Sparkle in the bundle script.
