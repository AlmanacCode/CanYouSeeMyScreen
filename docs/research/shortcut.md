# System-wide hold shortcut

Use a head-insert active `CGEventTap` at `.cgSessionEventTap`. A passive observer can see the chord, but returning `nil` from an active callback lets us consume both edges of Space. Start capture provisionally on the second modifier. If the next key is an arrow or another non-lock key, pass it through and discard the capture. Until a normal stop, publish no clip, transcript, or clipboard change. The keys that begin a recording are identical to the start of a three-key shortcut. The tap cannot know which one the person intends at that point.

## Tested on this Mac

MacBook Pro M3 Pro, macOS 27.2.1 (26B131), Swift 6.0.2, Command Line Tools SDK 15.1. CoreHID is present in this SDK. APIs added after SDK 15.1 were outside the build.

Run from `spikes/shortcut`:

```sh
swift build
.build/debug/shortcut-demo self-test
.build/debug/shortcut-demo permissions
zsh run-sink.zsh wait probe lock
zsh run-sink.zsh wait 'probe appkit-loop' 'hold long'
zsh run-sink.zsh wait monitor lock
zsh run-sink.zsh wait monitor arrow
zsh run-sink.zsh wait 'probe stall' lock
zsh run-sink.zsh secure monitor hold
```

The shell process reported `ax=true listen=true post=true hid=0 secure=false`. The LaunchServices-launched **Shortcut Probe** bundle reported `ax=false listen=false post=false`, with IOHID access unknown on its first run and denied on a later run. Callback and event timestamps are printed in monotonic nanoseconds. The scratch window has to gain focus before the runner posts events.

| Interface | Granted shell process | Fresh app bundle |
| --- | --- | --- |
| Session active CG tap | Created. Saw posted key 63 with Fn flag, key 59 with Control flag, and both releases. Suppressed Space. | Creation failed. |
| Session listen-only CG tap | Created. Received several posted events, with some modifier events visible earlier in the HID tap and absent at the tail of the session tap. | Creation returned a port. Keyboard delivery with this identity was unproven. |
| HID-location listen-only CG tap | Created and received posted events. | Creation returned a port. Keyboard delivery unproven. |
| AppKit global `NSEvent` monitor | With an AppKit event loop, received Control down/up with Fn present in both modifier snapshots (`0x840000`, then `0x800000`). It did not see separate key-63 edges in this run. The plain CLI loop returned a token but logged no AppKit delivery. | Returned a token. |
| `IOHIDManager` | Open returned 0 and found one keyboard. No raw input callbacks from CG-posted events. | Found one device, but open returned `0xe00002e2` with listen permission unset. |
| CoreHID, macOS 15+ | Matched a built-in keyboard, with 55 selected elements. No raw input callbacks from CG-posted events. | Found the built-in device with 0 selected elements. Observing failed with `notPermitted`. |

`hidutil list --matching '{"PrimaryUsagePage":1,"PrimaryUsage":6}'` found only the built-in Apple Internal Keyboard / Trackpad. The Fn and Control tests used `.flagsChanged` posted at `.cghidEventTap`. That proves the Quartz path for those flags. It does not generate a physical HID report. Physical built-in and external Fn down/up remain unverified. The shipped virtual-device test returned `corehid virtual keyboard created=false` from the trusted shell. Apple documents a separate virtual HID entitlement. Some external keyboards handle Fn internally. A keyboard that emits no host event cannot be bound by these APIs.

### Space, timing and recovery

The pass-through probe sent key 49 down/up to the scratch window. The same sequence with the monitor sent no key 49 events to that window. The monitor emitted `down → lock → up`, using the second chord press to stop. Modifier transitions still reached the scratch window. The arrow test emitted `down → cancel`. On systems that translate an Fn-arrow into a navigation key, production capture should still cancel on the delivered non-lock key.

The final build passed **39** deterministic event transitions plus interruption, missed-release, and validation checks. The posted second modifier reached the head active tap in about **0.24–74 ms** across the logged sequences, including ~21 and ~25 ms at the recording callback in two runs. These are synthetic observations under the current desktop load. macOS sometimes supplied a later timestamp to the callback than the one printed by the injector, so compare printed monotonic timestamps for the same event if measuring from the injector. They do not establish hardware-to-callback latency or a reliable 16–33 ms budget. Measure actual first audio and video samples separately with warm and cold capture.

A deliberately blocked callback (`probe stall` sleeps 1 s on Space) caused event type `4294967294` (`tapDisabledByTimeout`). During the stall, queued observations reached the passive tap roughly 0.85–1.04 s late. A later chord reached the active callback after `CGEvent.tapEnable`. Keep capture, disk I/O, and synchronous logging out of the production tap. Cancel an in-flight gesture on timeout and rearm only after release.

The scratch app toggled secure input using `EnableSecureEventInput` and `DisableSecureEventInput`; both returned 0, and `IsSecureEventInputEnabled` changed false → true → false. Posted flags were still visible to the separate diagnostic tap during secure input. The production-shaped monitor deliberately emitted no shortcuts during the protected interval. Actual password-field hardware delivery was not tested. Never use a lower-level device path to keep shortcuts running during secure input.

### Permissions and system actions

Check `AXIsProcessTrusted()` and `CGPreflightListenEventAccess()` without prompting. Use `AXIsProcessTrustedWithOptions` with the prompt option on an explicit Accessibility setup action. `CGRequestListenEventAccess()` requests Input Monitoring, the listen permission relevant to IOHID and passive keyboard delivery. Apple describes Accessibility as the modifying-tap permission and Input Monitoring as the listen-only keyboard permission. The two permissions can differ by executable identity. [Apple WWDC permission walkthrough](https://developer.apple.com/videos/play/wwdc2019/701/?time=2132). Onboarding should check Accessibility and prove the active tap actually sees and swallows the training gesture. The direct shell had both permissions and the fresh app had neither, so these runs do not isolate whether this macOS build needs Input Monitoring in addition to Accessibility for the active tap. Do not infer permission from a non-nil passive port, a global monitor token, or a successful shell run.

`.build/debug/shortcut-demo probe poll` retries the missing tap every second for 30 seconds. The packaged **Shortcut Permission Probe** returned `request listen=false` and `request ax=false`. All 30 retries left both preflights false and the active tap absent. System Settings showed the Input Monitoring pane with text about monitoring keyboard input. The full prompt and the after-grant transition were not observed. No grant was made. Try polling and recreating the tap in process before falling back to relaunch. Relaunch behavior is unverified.

The monitor forwards Fn and Control so other shortcuts can still work. It only consumes shortcut-owned Space and custom trigger-key edges. Swallowing every tagged synthetic event at the session head hid those events from the session tail and scratch window, while the HID-location tap still saw all ten. A session tap therefore cannot promise exclusive ownership against an earlier observer. Globe actions (emoji, dictation, input switching) and the OS response to a physical Fn+Control+Space are unverified. `defaults read -g AppleFnUsageType` found no value, which does not identify the current setting. Do not change the user's globe setting automatically. If a tested globe action fires earlier than the tap, use a different macOS globe setting or bind a different chord.

### What the app can adopt

`Sources/ShortcutKit/ShortcutMonitor.swift` exposes `down`, `up`, `lock`, and `cancel` with timestamps. The emitter runs on the main thread. Start/stop it there, and make the callback hand capture work off promptly. Let `up` finish and `cancel` discard. The monitor handles both press and release orders, repeats, explicit suspension, tap timeout, secure input, and a 100 ms reconciliation of held modifiers and a custom trigger key. Seeing a stale held state end during reconciliation cancels the provisional recording. Loss of trust or user-disabled taps should require an explicit restart. The process state tests exercise interruptions and missed key-up, while physical sleep, lock, wake and missing-event delivery were not forced on the shared desktop. Wire the host's screen-lock lifecycle to `suspend()`/`resume()` and verify it in the packaged app. The app should also bound capture duration in case the OS never clears its modifier state.

The sample accepts two or more non-Command modifiers alone, or at least two modifiers plus a letter or number key. The allowlist excludes single-modifier, bare typing, Caps Lock, Space, function/media/navigation keys and ordinary Command-letter shortcuts. Those are conservative product choices. Reject system and application collisions in the actual picker using a practice step. Keycodes are physical positions, so display the current layout's label. Lock claims the Space pair while recording is held, including repeats. A locked modifier-only recording must see both keys released before another chord press can stop it.

Apple references: [Quartz event taps](https://developer.apple.com/documentation/coregraphics/cgevent/tapcreate%28tap%3Aplace%3Aoptions%3Aeventsofinterest%3Acallback%3Auserinfo%3A%29?language=objc), [CoreHID device notifications](https://developer.apple.com/documentation/corehid/communicatingwithhiddevices), [virtual HID entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.hid.virtual.device).
