# Live recording checks

Use an authorized idle Mac with an unlocked, disposable desktop. Close sensitive
windows on every display first. This exercise makes real screen and microphone
recordings and speaks test phrases through the current audio output. Wispr uses
its normal account and history. Recordings remain in the library under normal
retention rules. Use speakers audible to the microphone, not headphones.

Start the signed development app and Wispr Flow first. Complete permissions and
setup. Select Wispr, enable automatic paste and use the default Function +
Control shortcut. The probe does not install, restart or reconfigure either app.
The launching terminal must be able to post keyboard events.

From the repository root, set the local end time of the authorized testing
window and pass one or more scenarios. For example, for a 20-minute session:

```sh
CYSMS_LIVE_UNTIL=$(date -v+20M +%Y%m%d%H%M) Tests/Wispr/run.sh fn control delayed handsfree cancel slipOnly slip300
```

The runner stops on failure and reserves 90 seconds before the deadline for
each new scenario. Leave the scratch window focused. The probe checks focus
before each posted input. If interrupted, verify that both apps have stopped
recording before retrying. It restores the original clipboard only when it
still recognizes test content. Avoid copying anything during a run.

| Scenario | Gesture |
| --- | --- |
| fn, control | Hold with either modifier first. |
| selection | Select existing text after release. Only the clipboard should change. |
| delayed | Function, 788 ms to Control, Space 8.536 s after Control, release after another 79 ms, Function alone to stop 20.262 s after Control. Listen for blue, green and purple at different stages. |
| handsfree | Space after 90 ms, fingers up another 15 ms later. Function alone stops. |
| locked | Long hands-free take stopped by the chord. |
| cancel, slipOnly | Escape or 40 ms accidental hold. Expect no new clip, paste or clipboard change. |
| slip, slip300, slip600, slip1000, slip1500 | Accidental hold followed by another chord after the indicated milliseconds. Default 300 ms. |
| pair | Begin a second take as soon as the first delivery is visible and its media has been checked. |
| silent, silentFirst, spokenFirst | Require quiet surroundings. Check the path-only message on silence. |
| off | Start with automatic paste disabled. Verify clipboard-only delivery. |
| local | Start with Apple selected and Wispr running. Verify Apple output. |
| apple | Start with Wispr selected but its process closed. Check Apple fallback. No independent Wispr check here. |

For each saved take, the text field and clipboard must match the stored
transcript and the new folder. The field must receive one paste per automatic
delivery. The audio and video tracks must each be within one second of the
measured hold. A separate Function dictation must reach the scratch field
without adding a recording. Logs omit clipboard contents, paths and transcript
text. Use the app's local logs to investigate a failure.

These are posted private-source events and an AppKit editor. They cannot
prove physical keyboard behavior, input handling in a particular Electron
editor or screen content on multiple displays.

## Mouse and real editing

Run `mouse clickStop draft edit selection pair` to cover a complete editing session.
The mouse case uses a draggable control in the scratch editor. It clicks once,
right-clicks, then drags with both keys held. It releases Function halfway
through the drag and keeps Control down through mouse-up. It checks the
receiving view's event types, modifiers and final position, plus the saved
mouse events and stroke. Mouse-up after recording stops belongs only to the
editor. The clickStop test moves to the last attached display and clicks the
dev app's hands-free panel. This test includes half a second of pointer setup
in the printed delivery time.

Draft appends to an existing sentence. Edit types after release while the
recording is finishing. Selection changes the selection in that interval.
Only draft should paste automatically. Pair immediately reuses the editor.

Use `scripts/diagnose.sh 10m` to see what happened. Start with the end of the
gesture, then match its recording name to the capture, speech and paste events.
The millisecond offsets are relative to release, so negative times describe the
hold. A posted paste is an attempt. Only a verified editor readback establishes
that the full message arrived.

The `typing` scenario uses the US keyboard layout. It releases the chord 15 ms
after Space, moves over the scratch pad and types 24 alternating uppercase and
lowercase letters. It checks the exact draft before speech, the complete paste
after Fn, and a separate Wispr dictation.

`writing` exercises backspace, arrow keys, Command-Right and Shift-Return in
a US-layout text view. `switch` clicks a disposable second application process,
confirms that it became frontmost and returns to the original editor before
stopping. The probe checks the owner of the target window before posting the
click. The requests vary by task. Each spoken take checks a relevant word,
then compares the entire pasted result to the saved transcript and path.
The independent Fn check runs separately after the recording assertions.

The `list` scenario dictates a numbered list and compares the clipboard and editor with the saved plain text.

Use `displays` with multiple screens. It traces a circle on each screen, then checks the recorded display IDs and drawing coordinates.
