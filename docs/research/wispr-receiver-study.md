# Can Wispr finish a screen-assisted dictation for us?

December 21, 2026 · Wispr Flow 1.6.1898 · macOS 27.2.1 · Stage Manager enabled, three displays

## Decision

Keep keyboard focus with the user. An invisible field can receive real Wispr output. It can also take a person's keystrokes and lose the transcript to another app. Closing the field on a focus change cannot recall a paste Wispr has yet to issue.

The best integration point would be inside Wispr, after formatting and before insertion. Ask for an approved modifier on ordinary dictation, with the same stable ID throughout, a destination-change policy, and explicit cancellation. The current installation cannot use that interface. Keep the existing bridge isolated while exploring it. There is no evidence yet for a tenfold improvement.

## What actually ran

A disposable Swift/AppKit harness ran separate processes for an original NSTextView, an accessory NSPanel and, when needed, a second regular app. The original app saved the clipboard, installed a unique marker, and returned the saved items only when it recognized its own marker or test phrase. It checked for an idle Flow session and recent input before each run. The tests used the installed Flow desktop app, its hands-free start/stop links or synthesized Fn events, and the Mac speaking “Make the purple button bigger.” The receiver used nonactivatingPanel, canJoinAllApplications, moveToActiveSpace, makeKey and a plain NSTextView. Some runs used 1% opacity. Each field counted paste calls and checked its resulting content. Times below are local observations in milliseconds from initiating stop, rounded. They are examples, not latency guarantees.

| Scenario | Result |
|---|---|
| No panel, hands-free | Original editor got one paste at +499 ms. A second baseline took 485 ms. |
| Hands-free, panel before stop | Receiver got one paste at +488 ms. Original stayed frontmost and regained key status after dismissal. |
| Hands-free, panel after stop | At +205 ms the panel was key. It received the paste at +505 ms. |
| Hands-free, panel on another display | Receiver got the paste at +496 ms when opened before stop, +485 ms when key at +198 ms. |
| Fn release | Receiver got the paste at +447 ms. On another display it became key at +182 ms and received the paste at +418 ms. |
| Ordinary letter during processing | Test X at +169 ms went into the receiver. At +428 ms the dictation followed. Receiver held 31 characters, original held zero. Reading just the paste would still lose the typed letter. |
| Second window in same app | Second window reported key at +143 ms. Receiver still got the paste at +458 ms. The original did not regain key status. |
| Different app, panel left up | Alternate app confirmed frontmost at +281 ms. It received the full phrase at +536 ms. Original and receiver remained empty. |
| Different app, panel yields on app change | Receiver relinquished at +138 ms. Alternate app confirmed frontmost at +300 ms and got the phrase at +443 ms. |

Only synthetic text went into the test editors. A frontmost application and a keyboard recipient can differ. These tests do not establish that every Stage Manager animation was absent. No physical keyboard, real T3 draft, full-screen Space transition, secure field, or multi-minute dictation was exercised in this harness. Flow can retain test dictations in its own History.

## Can we change what Wispr pastes without a panel?

We tried changing the clipboard while the test field was empty, focused, and the pasteboard version unchanged. A strict literal phrase comparison missed twice. A looser test-only check for the known phrase fragment succeeded twice, for hands-free and Fn. The original received a single 47-character paste including a test reference. Flow restored the clipboard marker. In those two successes only 35 ms and 37 ms separated observing the clipboard change from paste. Adding 75 ms of delay missed the paste. This cannot safely identify an arbitrary user's text. Do not ship clipboard polling or phrase matching as attribution.

A separate review of mixed live and test recorder logs found 49 paired helper and formatted-row observations. The formatted row was seen earlier 25 times, in the same millisecond 8 times and later 16 times. Eight more formatted results lacked an intercepted paste. The log records observation order, not exact database commit time. A helper process ID alone cannot identify a dictation.

## Integration evidence

Read-only inspection of the installed app.asar, .webpack/main/index.js, found modifyDictationRoute, a completion modifier that can return replacement paste text, and a built-in Dictation route. Search for dictationCompletedModifierResult and Extension mods are disabled. The local cached extension-system flag was false. A modifier request ID is not evidence of a stable dictation ID. No feature flags were changed. No credential reuse, private endpoint calls, or extension installation. No session-specific result callback was found in the hands-free link handler.

* [Apple's panel focus documentation](https://developer.apple.com/documentation/appkit/nspanel/becomeskeyonlyifneeded) and [Stage Manager window behavior](https://developer.apple.com/documentation/appkit/nswindow/collectionbehavior-swift.struct/canjoinallapplications) explain why an overlay can stay outside the layout while receiving keyboard input.
* [Wispr paste guidance](https://docs.wisprflow.ai/articles/7971211038-fix-text-not-pasting-after-dictation) asks users to keep the intended field focused through insertion. Copy Last Transcript lacks take identity.
* [Wispr API access](https://api-docs.wisprflow.ai/quickstart), [streaming specification](https://api-docs.wisprflow.ai/websocket_api) and [billing](https://api-docs.wisprflow.ai/usage_billing) describe an approved, separately metered service for caller-supplied audio. No documented operation joins a running desktop Fn session. Audio captured from Control onward cannot recover the earlier words. Recording every Fn-only session would change the product's privacy boundary.

## Acceptance criteria

Every recording survives independently of paste. For a combined automatic insertion, bind the completed text to this take and verify the intended editor, selection and content before delivery. Never infer success from a key event. Confirm one combined insertion. On ambiguity keep a per-take Copy action, avoid automatic retry, and respect a newer clipboard. A partner modifier must handle normal Fn upgraded mid-sentence, hands-free, cancellation, failed capture, fast consecutive takes, and a user switching apps after stop. Test against actual target editors and record wrong-target writes, duplicates, lost typing and manual recovery separately.

## Is the helper's paste event a better signal?

A separate scratch executable used a session event tap to suppress the first Command-V down/up pair from the installed Flow companion PID. It read the clipboard outside the tap, checked the known test phrase, then checked again for the same frontmost app, original key window, empty field and unchanged clipboard version before posting a single targeted Command-V. There was no panel or History query. The test reference was a placeholder. There was no production recording or automatic verification of real session ownership.

* Synthetic Fn release, 75 ms of added work after reading the payload. The helper event was observed at +401 ms. The scratch field got exactly one combined paste at +505 ms. Flow restored the marker afterward.
* Hands-free repeat, 75 ms of added work. The helper event was observed at +433 ms. One combined paste reached the scratch field at +544 ms. Flow restored the marker.
* Two app changes. The tap intercepted the helper and both original and alternative editors remained empty in both trials. One run also exceeded the fixture length limit. The repeat had a matching 30-character payload, unchanged clipboard and wrong foreground app.
* A 750 ms delay let Flow restore the clipboard. The version check blocked delivery. No text appeared. A separate hands-free start attempt did not establish a session within the harness deadline. These are reasons to retain a recoverable result independently of automatic insertion.

This is strong evidence for the existing interception boundary in Sources/Transcription/FlowPaste.swift. It does not establish the clipboard as an authoritative transcript source. A paste event names a process, not the take. Never ship the harness's known-phrase condition. The product still needs a session-bound transcript and a verified destination. The simplest removable responsibility is maintaining the combined clipboard after a successful automatic insertion, if the user accepts an explicit Copy action for re-use. That would change today's contract.

## Specific partner question

Can an approved local extension modify normal Fn dictation after formatting, with a stable dictation ID available both during capture and on completion? Can it return the original text unchanged for unrelated sessions, append one local reference for a matching saved take, and decline insertion if the target changed? What are the deadline, timeout behavior, offline behavior and third-party distribution requirements? This is a separate request from transcription API access.
