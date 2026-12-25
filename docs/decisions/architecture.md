# Architecture

**Status: coordinator's synthesis, 2026-12-20.** It merges the four native
studies. Items marked *owner* wait on the owner; build the default until he
answers. The recording format, CLI verbs and skill text are not here yet: they
wait on the agent comparison in `docs/research/agent-reading/matrix.md`.

Evidence: [shortcut](../research/shortcut.md) ·
[capture](../research/capture.md) ·
[notch and motion](../research/notch-and-motion.md) ·
[foundations](../research/app-foundations.md) ·
[transcription](../research/transcription-apple.md) ·
[Wispr Flow](../research/wispr-flow.md)

## One package, at the repo root

SwiftPM only. `scripts/bundle.sh` makes and signs the `.app`. No project file
is kept in the repo. Swift 6 language mode, strict concurrency, no warnings.

| Module | Owns | Starts from |
|---|---|---|
| `Recording` | The recording folder on disk: its files, names and types. The only code that reads or writes a recording. Shared by the app and the CLI. | new |
| `Shortcut` | The system-wide key gesture. Emits `down`, `up`, `lock`, `cancel` with timestamps. Knows nothing about capture. | `spikes/shortcut` |
| `Capture` | Screen and microphone into a finished movie, plus the pointer, click and key sidecars. One session at a time. | `spikes/capture` |
| `Transcription` | `TranscriptionEngine` and Apple speech. Words carry times on the recording's clock. | `spikes/foundations/speech` |
| `Wispr` | Everything about Wispr Flow, an app we do not control: its settings, history, paste, and what a recording may ask of it (`Claim`). Knows nothing about recordings or other engines. | `Transcription` |
| `Coast` | The design system: colours, type, geometry, keycaps, buttons, rows, the coast backdrop. Every screen draws with these and nothing else. | `spikes/notch` (Coast) |
| `Motion` | The notch pill, the flight into the notch, the drawing ink, the sound wave. | `spikes/notch` (Motion) |
| `AgentSetup` | Finding installed agents, installing the skill and the CLI. | new |
| `App` | Setup, the tray, Recordings, Settings, and the one object that wires the modules together. | `spikes/foundations/app-spm` |
| `cysms` | The command-line tool. Plain Swift and Foundation, no ArgumentParser (3 ms start against 6 ms). Depends on `Recording` only. | `spikes/foundations/cli-startup` |

Rules:

- A module never imports a sibling's internals. `App` is the only place two
  modules meet.
- A component that appears on two screens lives in `Coast` once. A keycap, a
  button or a row is never redrawn in a screen file.
- Colours and sizes come from `Coast` tokens taken from the prototype. No
  literal colour or font size outside `Coast`.
- The spikes are source material. Move the code, delete the spike. Nothing in
  the package depends on `spikes/`.

## The recording, end to end

1. **Idle.** Nothing runs: no screen stream, no microphone, no timers. The
   event tap is the only live thing. The capture stream is built but stopped.
2. **First key of the shortcut goes down.** `Shortcut` reports it. `Capture`
   may warm up here (see "open" below).
3. **Second key goes down.** `Shortcut` emits `down`. `Capture` takes a
   screenshot on the spot as frame zero (measured: correct first frame at
   59 ms) and starts the stream. The pill appears in the same frame the event
   arrives. The recording is provisional: any other key cancels it and leaves
   no file.
4. **Space while holding** is swallowed and emits `lock`. The same shortcut
   again emits `up`.
5. **Release.** `Capture` finishes the movie and renames it into place
   (measured: 66 ms after stop for 5 s, 98 ms for 5 minutes). `Transcription`
   returns the final text. `Recording` writes the folder. Only then does the
   path go on the clipboard and the pill show Copied.
6. **After the paste is ready,** anything slower (stills, flash detection,
   text finding) runs in the background and never delays step 5.

The clipboard text is exactly:

```
<what the person said>
Here's my screen recording:
~/Movies/CanYouSeeMyScreen/2026-12-20-0941/
```

## Decisions taken from the studies

- **Shortcut:** an active session `CGEventTap`, which needs Accessibility. It
  rearms after macOS disables it, and stays off while a password field has
  focus. No capture, disk or logging work happens inside the tap callback.
- **One capture at a time.** Overlapping starts are what made ScreenCaptureKit
  refuse or hang (0 of 6 overlapping, 12 of 12 sequential). `Capture` owns a
  single session and queues nothing.
- **The pointer is not in the video.** Its position is saved 60 times a second
  and drawn back for playback. The drawing ink is in the video.
- **Video:** hardware H.264, sRGB, one-second keyframes. The size is open
  until the small-text test runs.
- **Windows:** one indicator window and one drawing window per display.
  Moving displays retires the old pill before showing the new one.
- **Flight into the notch:** Metal, 320 ms. Pill: 280 ms,
  `bezier(0.24, 0.82, 0.27, 1)`.
- **One colour:** everything that says "recording" uses the chosen drawing
  colour. There is no recording red.
- **Signing:** every build, development builds included, is signed with the
  Developer ID identity passed in `CYSMS_SIGN_IDENTITY`. Ad hoc builds lose
  every permission on rebuild. The identity's name and team are never written
  to a file. Development builds use their own bundle ID.
- **No Dock icon** (`LSUIElement`). The app becomes a regular app only while a
  normal window is open.
- **CLI install:** copied to `~/.local/bin/cysms`, re-copied on update.
- **Skill install:** the real folder in `~/.agents/skills/see-my-screen`, with
  symlinks for agents that look elsewhere.

## Open

- **Microphone warm-up** *(owner)*. Starting the microphone on the chord loses
  about a quarter of a second of speech. Starting it on the first key keeps
  the first word but lights the orange microphone dot on a lone key press.
  Default until answered: warm up on `fn` only, never on `control` alone, and
  stop within 300 ms if the second key does not arrive.
- **Default transcription: decided, Wispr Flow.** The owner has said this
  three times and it is not open. When Wispr Flow is installed it is the
  default engine; Apple on-device is the other choice and the fallback when a
  Wispr take returns nothing. The first study stopped at "no supported way to
  get its text back"; that is a problem to solve, not a reason to change the
  default. What is known to work on this Mac: Wispr's own links start and stop
  a dictation, and its local history holds the text. See
  [Wispr Flow](../research/wispr-flow.md). The Wispr choice in setup says that
  Wispr sends audio to its servers.
- **macOS minimum** *(owner)*. Proposed: 26. The package targets 15 until the
  new tools are installed, because the current SDK cannot name 26.
- **Menu-bar icon contrast** *(owner)*. On a light menu bar seven of the eight
  colours fail 3:1. Proposed: a small black rounded square behind the icon
  while recording.
- **Video size and bitrate.** Decided by the small-text reading test.
- **Frame pacing.** Unproven; re-measure on a quiet Mac in the real app.
- **A real `fn` key.** Every shortcut test so far used simulated presses.

## Decided after the correctness audit (2026-12-21)

Source: [audit-correctness.md](../research/audit-correctness.md).

- **A take is discarded only when the person cancels it.** Every other ending
  (a save error, a stream error, sleep, a display change, quitting, a lost
  microphone) keeps whatever movie exists and says what happened. A finished
  movie is a durable checkpoint: nothing after it may delete it.
- **No keyboard events are stored in a recording.** The shortcut module reports
  gestures (down, lock, up, cancel) and pointer events only. Key codes typed
  while a hands-free recording runs never reach the trace or the folder. If
  agents later prove they need "the person pressed command S", it comes back
  as named shortcuts with a modifier held, never plain typing.
- **The clipboard belongs to the person.** Superseded on 2026-12-20 by "Paste
  where the cursor is" below: the proof-based repair lost every race with
  Wispr Flow in real use and left a stale paste on the clipboard.

## Decided by the owner (2026-12-21, on pausing)

- **A fallback from Wispr Flow is never silent.** When a take is transcribed by
  Apple on-device because Wispr Flow returned nothing, the app says so every
  time, with the reason (not running, signed out, history unreadable, timed
  out, busy), and saves the reason with the recording. The point is that the
  person knows and can fix it. Owner: "it should say that this is happening so
  that we know and we can fix it."
- **Wispr Flow's cloud transcription is not something the app warns about.**
  People using Wispr Flow already signed up for it. This supersedes the line
  above that the Wispr choice in setup says audio goes to Wispr's servers, and
  it is no longer a release blocker. Not yet applied in the app: the Wispr row
  still carries that sentence.

## Decided by the owner after his first real session (2026-12-20)

Evidence: nine takes in his recordings folder and Wispr Flow's own history for
the same minutes. Every take had zero strokes, two silent takes waited four
seconds and blamed Wispr, Wispr's own paste leaked into his editor, and the
clipboard still held a three-minute-old paste.

- **Drawing is moving the pointer while the keys are held. No click.** Owner:
  "The drawing that I want is not on click. I want it on hover, just movement
  of the cursor. And same with the tutorial." The lesson drew on movement and
  the real path drew only on click-drag, which is why nothing was ever drawn.
  Clicks pass through to the app underneath; nothing is swallowed except a
  click on the notch's stop control while locked.
- **Either key first.** fn and control, in any order, any gap apart, start one
  take. Owner: "I'm pressing Function and Control close by and it should still
  count."
- **Paste where the cursor is, by default.** When a take ends, the words and
  the recording line are pasted into the app in front and are also on the
  clipboard. Owner: "It's not just that it's automatically copied; it's also
  automatically pasted." A setting turns pasting off (copy only).
- **Work with Wispr Flow, do not fight it.** Wispr pastes the words itself, as
  it always does; the app adds the recording line after it and leaves the
  whole paste on the clipboard. The app no longer blocks Wispr's paste or
  proves clipboard ownership. This replaces the swallow filter.
- **A silent take is a normal take.** No speech is not an error, costs no
  wait, and pastes just the recording line.
- **A lesson never rejects what the person did.** The only gate is holding the
  keys and letting go. Guides are suggestions, never tests. A lesson never
  cancels a take.
- **720p by default.** Owner: "By default, keep it at 720p." The earlier
  small-text concern stands as a known cost: 1080p stays one click away.
- **No modal alerts in the take path.** What happened is said in the notch, in
  one plain sentence, and saved with the recording.
- **One log.** Everything logs to the `dev.almanac.cysms` subsystem so a bad
  session can be read afterwards:
  `log show --predicate 'subsystem == "dev.almanac.cysms"' --last 1h`.

## After the owner's second session (2026-12-20, evening)

- **Escape ends a take.** Owner: "I pressed Escape over here and that stopped
  Wispr Flow but that should also stop our thing as well." Escape during a
  held or locked take is the person's explicit cancel: discarded, nothing
  pasted. Changed 2026-12-24: **the key goes to whoever owns the words.** While
  Wispr may still act on the take, the person's own Escape reaches it, once,
  and we never send another. When the words are ours we take the key, so it
  cannot stop an agent or close something in the app underneath.
- **The trail draws in lock mode too.** Owner: "In the lock mode I'm not
  getting that trail." One rule: while recording, moving the pointer draws.
  This is the coordinator's reading of an observation, not an explicit ask.
- **The agent's time to understand is a product metric.** Owner: "I don't want
  to wait 43 seconds for the agent to just be able to make sense of this" and
  "both time and tokens." Target: at most two tool steps from paste to a
  correct answer with no skill installed. Measurements and the definition of
  "making sense": docs/research/agent-reading/efficiency.md.
- **The folder, the notes and the command are NOT decided.** The coordinator
  proposed a layout and a verbless `cysms` grammar from its own judgement and
  the owner rejected the method: "Don't just make it on your own. Discuss,
  think about it, look at the agents, and then based on that, based on what
  they were trying to accomplish, figure it out." The design must be derived
  from recorded agent behaviour (what each agent was trying to find out at
  each step, what it reached for, what it lacked), across models, and
  discussed with the owner before it is built or installed. What is in the
  tree today is a candidate under test. The owner did ask for one thing
  directly: a decently sized subtitle on the frames, with an on/off.
- **Every practice recording is kept.** Setup no longer trashes an earlier
  practice take when a lesson is repeated; a recording is discarded only on
  the person's cancel or a slip.
- **Deleting deletes.** Owner (2026-12-24): "when we delete something, it
  shouldn't go to the trash. It should just delete those videos. Otherwise they
  keep getting piled up." A recording someone deletes leaves the library at once
  and its space is freed when the 8 second Undo ends. Expired recordings are
  erased directly, and Escape discards a take of any length. One exception: a
  damaged movie found at launch may be repairable, so it goes to the Trash.
- **Antigravity is a second install location of the Gemini agent**, not a
  ninth agent. The setup screen stays at eight.

## Borrowed speech (2026-12-24)

Approved by the owner.

- **A failure is not the person letting go.** If the screen fails, a dictation
  the person started is left alone and Wispr types it. One we started is
  stopped, and its words are saved with the recording.
- **Neither half is pasted as the whole.** If Wispr stops early in a dictation
  that began before the video, both texts are saved and nothing is pasted.
- **`Takes` will be where the parts of a take meet**, replacing "`App` is the
  only place two modules meet" once that module exists.
- **Imports are checked.** `scripts/check-imports.py` runs before the tests.
  SwiftPM's own check misses a module reached through another one.
