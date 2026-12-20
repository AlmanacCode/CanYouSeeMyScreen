# Wispr Flow as a transcription engine

**Recommendation: use Apple's on-device transcription.** The installed Wispr build ran a hands-free dictation via its links. It recorded a history row, but exposed no request ID or transcript result to the caller. Reading another app's history or intercepting its clipboard is a poor recording contract. Keep Fn+Control available and flag the possible conflict. Offer to change the binding if Wispr Command Mode is enabled or if a real onboarding gesture shows a collision. This recommends revisiting the current decision to default to Wispr.

## What is installed

Tested with Wispr Flow **1.6.1898**, bundle `com.electron.wispr-flow`, on macOS 27.2.1. Read-only inspection used the bundle and temporary copies of the application files. No Wispr settings were edited.

- `config.json` → `prefs.user.shortcuts`: `63 → ptt`, `49+63 → popo`, `59+63 → lens`. The bundle has **separate** enumeration values for `command` and `lens`. The bundle's `Wispr Lens down` handler explicitly enters Command Mode, starts listening when idle, and stops on key release when actively listening and unlocked. It checks the account entitlement and `commandModeEnabled` first. **That setting is false on this Mac.** For an eligible account, the disabled branch ignores the recording action and may show a disabled-mode notification. The Fn-only push-to-talk action is separate.
- `popo` uses the default hands-free chord. Wispr documents Fn+Space as hands-free and Fn as push-to-talk. Its Command Mode documentation lists Fn+Control for voice editing and writing. The installed database has a `FlowLensHistory` table with conversation, app, screenshot and accessibility context columns. The physical shortcut's notification, the Fn-only overlap, and paste on a real release were not observed. The recording guard above comes from the installed handler and config. [Hands-free mode](https://docs.wisprflow.ai/articles/6391241694-use-flow-hands-free), [Command Mode](https://docs.wisprflow.ai/articles/4816967992-How-to-use-Command-Mode).
- `.build/debug/shortcut-demo wispr` returned `Wispr AX windows status=0 count=2`. `CGGetEventTapList` showed the running companion `com.electron.wispr-flow.accessibility-mac-app` with a session active tap, enabled, mask `6001c00`. `nm -um` on the Swift companion showed imports of `CGEventTapCreate`, `IOHIDManagerRegisterInputValueCallback`, `RegisterEventHotKey`, and `IsSecureEventInputEnabled`. Both the event-tap and hardware-input code paths can exist in this app. The inventory does not show which one detects this binding.
- The app registered the `wispr-flow` URL scheme. No standalone `.sdef` or Intents extension was found in the bundle scan. The `sdef` tool required full Xcode. `shortcuts list` reads the installed user's workflows. It cannot prove the absence of vendor-provided App Intents.
- The legacy `~/Library/Logs/Wispr Flow/` directory was empty. A copy of the active companion's log tail under `~/Library/Caches/` had no dictation, paste, Lens or key-down/up markers. A unified log search restricted to the Wispr process found no matching hands-free or deep-link messages. Absence of a log message cannot establish absence of recording.

## Can our tap prevent double firing?

Run from `spikes/shortcut`:

```sh
.build/debug/shortcut-demo wispr
zsh run-sink.zsh wait probe lock
zsh run-sink.zsh wait 'probe block-synthetic' lock
```

On the blocking run, the head session tap returned `nil` for all ten tagged synthetic events. The HID-location passive tap still saw them. The tail session tap and the scratch editor saw zero of them. The installed companion held an active session tap, but the experiment did not show a physical Fn+Control reaching that tap or prove that blocking the session event prevents Wispr from seeing a hardware report.

The app should not swallow all Fn and Control events just to try to suppress Wispr. It would interfere with unrelated shortcuts. When Wispr Command Mode is enabled, sharing the binding could produce a second capture or command UI, a paste, or a clipboard race. Even with the mode disabled, the shared Fn press could overlap with push-to-talk. The two apps cannot be promised clean coexistence on one chord based on these results. A separate chord avoids sharing the same complete gesture.

## Can we drive it?

| Route | What happened on this Mac |
| --- | --- |
| Synthetic keyboard | The probe saw posted Fn and Control at the active session tap. The scratch app received Control transitions. There was no verified Wispr Lens start, recognized output, or stop correlated with the injected chord. The hardware path may behave differently. |
| Hands-free deep links | The installed Electron `app.asar` contains literal start/stop URLs, and the handler routes them to separate hands-free actions with state checks. The scratch app sent both via `NSWorkspace.open` with `activates = false`. LaunchServices returned `receiver=com.electron.wispr-flow result=true` for both. That acknowledges URL delivery. A dedicated repeat trial created exactly one new formatted history row with a 2.4 s duration and zero new Lens rows, during a 2.55 s start-to-stop interval. This confirms the route can trigger dictation on this build. |
| Foreground insertion and clipboard | In the URL run with acoustic playback of a known phrase, the stop request followed start by **2.55 s**. The probe saw **two clipboard change-count increments**, **zero characters in the scratch field**, and **no known phrase**. The silent URL trial also saw two increments and an empty field. Output contents and clipboard ownership were not established by these counters. Wispr documents focused-field insertion and temporary clipboard restoration. [Hands-free mode](https://docs.wisprflow.ai/articles/6391241694-use-flow-hands-free). |
| Local database | A temporary copy of `flow.sqlite` and its WAL exposed `History.asrText`, `formattedText`, `pastedText`, `timestamp`, `duration`, and `e2eLatency`. The repeat URL trial's new row had `e2eLatency=358`, 10 formatted characters and 11 `pastedText` characters. The field stayed empty and the row did not match the known phrase. The private latency field's unit and meaning were not established. Window inventory sampled during the run stayed at two AX windows and two visible window layers. The counts cannot tell whether the pill changed state in place. The schema supplies no documented caller request ID, per-word timing, or guarantee that history is on. |
| AppleScript and Shortcuts | No app-owned transcription scripting interface was demonstrated. AppKit successfully read the app's AX window count, but that is UI access. It cannot provide a recording acknowledgment or structured transcript. |

```sh
zsh run-sink.zsh url
zsh run-sink.zsh url '' '' speak
```

The URL route has also been reported by independent desktop automation experiments. Both directions depend on Wispr's own recording state. A stop might act on a hands-free recording already in progress, and the installed app reserves the right to paste into the foreground. A supported integration would need an acknowledged start and stop, an owned recording ID, no-paste output, and a supported way to obtain text and timing. None of the examined routes provided that contract. [Independent URL experiment](https://nick-liu.com/posts/tahoe-hotkey-dead-end/).

## Audio handling

Wispr says, “Wispr Flow processes dictated audio in the cloud to turn speech into text.” Cloud processing still applies when retention is off. The app cannot claim that all data stays on the Mac with this engine. [Wispr security and privacy overview](https://docs.wisprflow.ai/articles/3467817258-security-and-compliance-faq).
