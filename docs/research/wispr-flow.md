# Wispr Flow on the Mac

## What worked

**Measured, Flow 1.6.1898, terminal harness.** The missing join key was in
`config.json`. While recording, `prefs.activeDictationSession.uuid` matched
`History.transcriptEntityId`. Fn alone only warms capture. On the chord, a live
UUID stamped within 500 ms of Fn is eligible for adoption. The engine gives
a pending Fn start until 350 ms from Fn to appear. It refuses older sessions.
With no session, it installs a paste filter, sends `wispr-flow://start-hands-free` without activation,
and waits up to two seconds for a new session stamped after dispatch. The
stop link is `wispr-flow://stop-hands-free`. The engine refuses to stop a
different UUID. It reads only that key's formatted text through read-only
SQLite, resetting the statement between polls. No history copy or preference
write. [Session details](../quirks/wispr-session-uuid.md).

**Measured.** With the built-in speakers and microphone, output 69, input 29,
a 600 ms lead, normal-rate speech and 400 ms tail worked. A separate
one-second lead probe caught “purple” on the clipboard. The earlier 2.55 s
experiment did not isolate the cause of its miss.

**Measured, original slow path.** The companion sent Command-V with its own process ID. The tap
drops its V down and up, leaving ordinary user pastes alone. The probe's
editor stayed empty. Two 800 ms waits lost the clipboard race. Waiting for
two changes, capped at 1.8 s after formatting, kept all 20 app pastes intact
one second later. [Restore details](../quirks/wispr-clipboard-restore.md).

## Fn-first retest

**Measured on 1.6.1898.** The scratch editor now has a standard Paste menu
item. Ten solo controls proved it accepts actual Flow pastes. A second ten
checks tried to acquire a session already started by the harness without
a matching Fn timestamp. All returned busy and preserved the existing
dictation. No version comparison is used. The config decoder requires the
session key, including when null. SQLite prepares the exact column query.
The engine checks for both running processes and an active tap.

**Measured method.** Branch tests post key changes to the HID event tap.
They call the engine at the chord and finish it on release directly.
They bypass the monitor's synthetic flag reconciliation. “Right” checks
the spoken color marker, or both markers for a lock. The editor should
stay empty for our takes. For outside takes it should receive the words.
The clipboard should hold the full recording paste after three seconds,
or its initial value after outside dictation and cancellation.

| Measured branch | Right | Expected editor | Correct clipboard |
|---|---:|---:|---:|
| Fn first, release Fn first, 170 ms lead | 10/10 | 10/10 | 10/10 |
| Fn first, release Control first, 170 ms lead | 10/10 | 10/10 | 10/10 |
| Control first, 550 ms lead | 10/10 | 10/10 | 10/10 |
| Fn only | 10/10 | 10/10 | 10/10 |
| Busy, no matching first key | 10/10 busy | 10/10 | 10/10 |
| Fn then lock, separate markers, 550 ms lead | 10/10 | 10/10 | 10/10 |
| Fn then lock, continuous markers, 170 ms lead | 10/10 | 10/10 | 10/10 |
| Cancel with arrow, 170 ms lead | 10/10 discarded | 10/10 | 10/10 |

**Measured.** The continuous test spoke “Purple button orange menu” and
triggered promotion 625 ms into playback. All ten kept their UUID and both
color markers. The first batch stopped after eight when the focus/idle
guard fired. The remaining two ran separately. No claim about every syllable.
The initial cancellation run left bare text on the board ten times. The
retest dismissed the matching session, guarded a possible late result and
checked the initial clipboard after cancellation. All ten ended idle.

**Measured.** The first early-copy attempt lost 1/10 Fn-up-first clipboard
checks. It could observe an empty board while a writer was filling it.
The revised publisher checks the temporary value too and gives an empty
item six milliseconds to settle. Across the final 20 Fn-first holds, the
median and worst stop-to-formatted-row times were 428 and 671 ms. The
publisher finished at 453 and 715 ms. The paired delay between the row
and copy was 32 and 46 ms. The scratch probe sampled the clipboard every
2 ms. The observed interruption was 3.2 ms median and 5.7 ms worst.
Zero samples mean the poll missed the transition. The counter advanced
three times after initial publication in each of those 20 trials.

**Unverified.** Clipboard managers may see intermediate entries. A paste
during the repair interval can read the wrong text. A copy identical to
the previous content cannot be distinguished from Flow's restore. An
unrelated different copy ends the repair watch. Other Flow versions are
untested. A session already in progress at a genuine busy check keeps
control of its own paste. Live Apple fallback requires Speech permission.

## Run it from the repository root

**Measured harness.** These tests speak aloud. Keep the scratch editor focused.
They save and restore the general pasteboard. They leave Flow's own history
alone, including the rows Flow creates. The pasted test folder is a string
fixture. Only the integration command generates a temporary movie.

```sh
swift build
scripts/test.sh
zsh Tests/Wispr/run.sh branch fnUp 10 170
.build/debug/wispr-check branch ctrlUp 10 170
for mode in control solo busy locked; do .build/debug/wispr-check branch "$mode" 10; done
.build/debug/wispr-check branch cancel 10 170
.build/debug/wispr-check branch locked 10 170
.build/debug/wispr-check timing
zsh Tests/Wispr/run.sh integration
zsh Tests/Wispr/run.sh 22
zsh Tests/Wispr/run.sh pair
zsh Tests/Wispr/run.sh gesture 5
zsh Tests/Wispr/run.sh gesture 180
zsh Tests/Wispr/run.sh alignment
```

**Measured before the speed change, 22 consecutive trials.** Each numbered line prints missing and
extra distinct words ignoring case and punctuation, character count, seconds
to engine return, clipboard change times, editor character count and paste
equality. Word sets do not check word order. The cancellation publishes
nothing, so its equality check against a hypothetical paste is false.

| Cases | Right word set | Different | Empty | Editor insertions | Paste retained |
|---|---:|---:|---:|---:|---:|
| 1–14 | 14 | 0 | 0 | 0 | 14 |
| 15, teal logo | 0 | 1 | 0 | 0 | 1 |
| 16–20 | 5 | 0 | 0 | 0 | 5 |
| 21, silence | — | — | 1 | 0 | path only |
| 22, cancelled | — | — | 1 | 0 | no publication |

**Measured.** Take 15 lost two expected words and added one. No previous
transcript was reused. Silence hit the four-second deadline at 4.024 s.
Cancellation stopped Flow and discarded its result. Flow can still retain
that audio in its own history. First clipboard change median 479 ms, worst
629 ms. This is a proxy for text arrival. Engine return including restoration
median 1,494 ms, worst 1,644 ms, respectively 1,244 and 1,394 ms above the
250 ms target. Capture finalization and publication are additional work.

**Measured.** Coordinator exposed transcribing true, false, then copied
in the integration run. **Unverified UI.** The pill should show
“Transcribing…” while that flag is true. Its rendering is separate work.

## Availability and privacy

**Measured in code and fixtures.** Setup writes `transcriptionEngine` via
`Dictation.Choice.selected`. Without a preference, installed Flow wins.
Apple starts alongside it and receives every audio chunk. The recording
stores the winning engine and any failure in transcript.json. Fake engines
verified preparation, start and finish failures, a complete ten-chunk
fallback and failure of both engines. The path still publishes with empty
speech when both fail. The harness reported Speech authorization 0.

**Unverified live states, implemented checks.** Missing app, stopped app,
missing account email, local policy `never_store`, missing session key,
busy session, unavailable companion or tap, unreadable schema, unconfirmed
start, changed UUID and timeout have distinct failure codes. A stopped
app stays stopped. Cold launch is unmeasured. An email is only a sign-in
hint. Enterprise overrides and expired sessions may instead time out.
There is no version gate.

**Documented.** [Flow privacy](https://docs.wisprflow.ai/articles/3467817258-security-and-compliance-faq)
describes cloud audio processing. [Hands-free dictation](https://docs.wisprflow.ai/articles/6391241694-use-flow-hands-free)
warns at 19 minutes, stops and transcribes at 20, then enforces another
stop around 21 if needed. [MCP](https://docs.wisprflow.ai/articles/9551372685-connect-an-mcp-client-to-wispr-flow)
covers Notetaker meetings.

**Unverified.** No supported no-paste dictation result surfaced in the
[developer overview](https://wisprflow.ai/developers), help search or bundle
inspection. Internal extension callbacks and recording action URLs were
visible. No callable third-party transcript API, CLI, App Intent, callback URL
or reliable pill transcript was established. A simultaneous outside start,
late paste after timeout, changed helper PID, or other clipboard writer
can defeat this private integration.

## Shortcuts and closely spaced takes

**Measured.** The dedicated pair started the second session 1.0007 seconds
after requesting stop on the first. Only the first contained “purple”, only
the second contained “orange”, and the editor stayed empty. This exercised
two engine sessions. The app still rejects a new chord while publishing.

**Measured.** A posted Control-first chord, Space, release and the next chord
produced down, lock, up over 180.8 seconds. The result included all seven
color markers spoken throughout, with zero editor characters. This tests
marker coverage, not verbatim accuracy. The harness issued engine calls
alongside the real monitor and recorded its events separately.

**Measured by bundle inspection.** Fn is push-to-talk, Fn+Space hands-free
and Fn+Control Lens. The disabled Lens handler returns early and may notify.
The separate push-to-talk handler can start listening first. The start link
ignores non-idle states and stop requires a locked session. The hands-free shortcut
can promote an unlocked recording. On lock we post Control-up followed by
Fn+Space. A final tap filters our tagged synthetic events before the editor.
The original ten promotion trials kept the same UUID through release.

**Unverified on hardware.** After permissions, focus a blank editor, hold
Fn then Control, say “move the purple button”, release Fn then Control and
wait for Copied. Expect an empty editor until you paste the words and path.
Repeat with Space and keep speaking after release.

## Timing and integration checks

**Measured.** Replayed ten existing speech benchmark WAVs (five scripts,
two voices) through Flow. Compared with the corresponding archived Apple
on-device final results using a case-insensitive sequence diff on letters
and digits. Missing tokens per clip were 12/47, 1/14, 2/7, 1/17, 2/10,
9/47, 2/14, 2/7, 0/17 and 4/10. The diff took 0.042–0.329 ms. That leaves
35/190 tokens without a direct Apple match across nine clips. This measures
coverage, not actual timestamp error. The inputs differ because Flow heard
speaker playback. The app preserves Flow spelling and aligns whitespace tokens
to Apple words after stripping case and punctuation. Matched words keep
Apple times. Missing runs divide the interval between anchors evenly and
set interpolated=true. With no Apple words the recording has no times.

**Measured proxy.** The original Apple recognizer log only retained one
full set of word times. Relaunching SpeechSpike requested Speech permission.
The timing command instead used Apple synthesis markers for the same ten
voice/script combinations. It hid adjacent pairs and scored the internal
split against the real marker. Across 150 splits mean absolute error was
129 ms, worst 524 ms. **Unverified.** This is not timing error against live
recognizer segments or a claim about human speech.

**Measured.** `zsh Tests/Wispr/run.sh integration` drove down and up directly
through the coordinator with posted Fn then Control, real screen and microphone capture. It read
the published temporary recording back, found engine wispr-flow and the
spoken “purple”, and confirmed the complete paste three seconds later with the
editor empty. Release to publication took 645 ms. It removed its temporary
recording. This check requires terminal capture permissions.

**Measured.** The signed dev bundle passed strict codesign verification.
`scripts/status.sh` reported missing Accessibility and Screen Recording,
Microphone and Speech not requested. Signed-app dictation remains unverified.

**Measured limitation.** The five-second Control-first posted hold emitted
down then cancel, even though the separately driven engine returned its
marker. No intervening key event reached the monitor. Combined session flags
were 537133056, which includes Control (262144) but lacks Fn (8388608).
The monitor reconciles those flags every 100 ms. A posted event cannot
prove a hardware hold. The locked run pressed Space before that check.
