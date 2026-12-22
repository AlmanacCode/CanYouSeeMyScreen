# Recording reliability on macOS 27

## The missing words

The [incident timeline](delivery-audit.md) shows 165 formatted characters in
Wispr and a 72-character insertion. History had the words. The editor only got
the recording path. The app used the gap between Function and Control to guess
whether another dictation owned the words. At 788 ms it treated a single hold
as two sessions. Locking then changed responsibility for the session without
making the same change to paste interception. Any change in the editor used
to count as success.

The app now follows the observed session ID from the Function press, rechecks
it at promotion and stop, and assembles one complete message. A previous ID
retiring after a slip cannot be adopted. A clipboard change and a successful
paste are separate outcomes. The app checks the target, selection, text and
clipboard before posting, then looks for the complete new message. It never
retries a paste with an unknown outcome. See [the provider checks and budgets](wispr-flow.md).

## What failed during live tests

* The old app delivered a modified drag when Function went up before Control.
  The initial mouse-down now governs the drag and mouse-up even after capture
  ends. Stop consumes the entire click. A real right-click remains a right-click.
* Wispr supplied an extra leading and trailing space when dictating after
  existing text. The first selection test protected the draft but rejected
  the new copy. The comparison now allows a single boundary space on each
  side and a changed initial case after a confirmed helper interception.
  An unrelated clipboard value still takes precedence.
* A clipboard restore could appear as an unreadable string between writes.
  A sample must describe a single pasteboard revision before it can authorize
  restoration. A new gesture or explicit copy ends restoration.
* Silence left the helper marked pending even with both history fields
  explicitly empty. A null field still leaves the result unknown.
* A test process exited mid-hold after losing focus. Its private modifier
  state could never produce a release. The recorder detects an exited
  sender, seals the take and withholds delivery. The first forced-exit
  retest stopped capture but left push-to-talk active after a hands-free
  stop request. Repeating it with an ID-checked dismissal stopped both,
  saved the partial take with Apple and posted nothing.
* Inspecting a slow editor could extend a recording. Capture and pointer
  collection now stop before the accessibility read.
* The tutorial accepted a path alone and allowed the hands-free lesson to
  succeed without Space. It now checks the canonical payload and actual lock.

## Evidence

Run `scripts/test.sh` from the repository. The final run passed 121 tests,
including 20,000 randomized shortcut sequences. For the real microphone,
screen, helper, clipboard and AppKit editor checks see the
[live test instructions](../../Tests/Wispr/README.md). These runs used
posted events and synthesized speech played into the Mac microphone.

* In the actual T3 composer, Function preceded Control by 788 ms. Space
  followed at 8.536 s, release at 8.615 s and Function stopped at 20.262 s.
  The editor contained all three phrases and the unique path once, matching
  the clipboard at 616 ms. The test cleared its unsent text. An independent
  Electron test counted one paste. These tests ran during development.
* The AppKit editor counted pastes, compared the draft, folder and transcript,
  and checked audio and video track lengths within one second of the hold.
  Both key orders, early Space, Function stop, a 38.88 s hands-free take
  stopped with both keys, click Stop, cancellation, a 40 ms slip, retry
  after 300 ms, silence and two consecutive recordings passed. Independent
  Function dictation followed each successful scenario without creating a take.
* A nonempty draft received one full paste. An edit or selection made after
  release survived and the full message was copied. The draft took 2.92 s
  on one run, including 2.81 s until formatted history. Apple with Wispr
  running and automatic paste disabled in a separate Wispr run both passed.
* Across three attached displays the recorded image changed with the pointer.
  Three strokes on three display IDs were present in an eight-second movie.
  On the final build the mouse probe received two left clicks, one right
  click, an unmodified drag to the intended endpoint, and the expected
  in-recording events. The generated brief includes the three press times.
* The bundled CLI returned a phrase timestamp, a pointer close-up and a video
  span. The connected Codex, Claude, Cursor and Gemini integrations were
  updated through the app installer. Upgrade checks preserve edited skills.
* The final signed build repeated the delayed hold in the native editor. It
  delivered once at 609 ms with all three phrases. The forced exit produced
  an interruption at 1.5 s, a dismissal request 6 ms later and a saved
  partial take at 19 ms. Both providers were idle afterwards.
* Ran the release executable twice with `--check-windows` and a scratch
  recording. Both runs printed `Window check passed`. They exercised the
  tray, settings, 15 library tiles, player and fresh-launch preference reads.
  The first tray submit took 86–87 ms rounded up, subsequent submits 17–24 ms.
  These measure CPU submission, not time to photons. Inspected native setup
  renders with `--setup-state`, including replay with actual media. The
  original filled confirmation symbol rendered as a solid dot. The outline
  version visibly preserves its checkmark.

## Diagnosing a report

Run `scripts/status.sh` for the dev app’s grants. Run
`scripts/diagnose.sh 10m` for local unified logs. Select a duration up to 24h.
The script reads the existing system log. Nothing is uploaded. It reports the
recording identifier, event categories, offsets from release, input counts,
provider state, character count, copy-only decisions and insertion verification.
The test phrase did not appear in the captured diagnostics. Review metadata
before sharing it. Log availability depends on macOS retention.

The [shortcut audit](input-audit.md), [media audit](media-audit.md) and
[window audit](ui-audit.md) describe the other changes. The private-source
interruption behavior above supersedes the earlier limitation for a sender
that exits. A live sender that simply never releases is still ambiguous.

## Boundaries

The local Wispr integration depends on its settings, history and helper
behavior. A helper event identifies a process, not a session. Concurrent
independent dictations from that helper remain ambiguous. The editor can
also change between the last check and the operating system delivering a
key. These runs establish complete delivery in the cases observed. They
cannot prove exactly-once delivery in every editor. Some live probes lost
focus and were rerun. Synthetic input does not reproduce a particular
physical keyboard, trackpad, remapper or all sleep and hardware disconnects.
Permission tests used existing grants and simulated transitions. Existing
grants were never revoked. No public release was performed.
