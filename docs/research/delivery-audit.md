# Wispr and recording delivery audit

Review of the installed development build and source before the ownership rewrite, December 21. No keyboard, GUI or live dictation tests in this review.

## What failed

I read the macOS unified log with `/usr/bin/log show --predicate 'subsystem == "dev.almanac.cysms"'` and queried only the matching History row using `sqlite3 -readonly`. Timings are rounded. History describes a helper attempt. It cannot tell us what ultimately remained in the editor.

- Control completed the shortcut 788 ms after Function. The recorder classified the matching Function hold as an existing dictation.
- Space came 8.536 s into capture. One key lifted 79 ms later. The bridge logged a promotion and still followed the same UUID.
- At stop, the helper attempted to paste after 679 ms. Wispr produced 165 characters and recorded 166 intended paste characters for T3 Code. It reported `NOT_EXTRACTED` and `dictated_text_not_found`.
- At 995 ms the recorder logged a target with no interception. It posted only 72 characters at 1,000 ms and accepted an editor change at 1,028 ms. The final clipboard had the full 237 characters.
- The recording ended before the paste. The log proves what the recorder posted. The user's report establishes that only the link was visible. The precise reason the helper's first paste failed is unknown.

## Causes and required invariants

These are source findings in the original implementation. Follow-up tests should verify the installed revision independently.

1. **Gesture identity.** `FlowSession.init` imposed a 500 ms gap even when the live UUID matched the same held Function press. A second 2 ms comparison inferred key order from dates. Pass the actual key order and press lifetime. Track the session already present before a gesture separately from a session that appeared during it. A later Control press alone cannot prove or disprove ownership. A stale Function press must not attach to a custom shortcut.
2. **One owner.** `FlowTake.follow` and `WisprFlow.start` disabled suppression for joined dictation. Promotion updated the origin and joined flag but left the filter forwarding paste. Derive filter policy and stop authority from one owner. Persist the actual intercepted or forwarded decision at key-down. Reading mutable suppression later can rewrite history.
3. **Lock while keys are still down.** `observe` could wait 150 ms for the next poll after the first second. React to Space immediately for an identified hold. Latch a request arriving before identification. Do not repeat a promotion with an uncertain outcome. A restart can lose the beginning of a sentence. Use full buffered local speech when a known interruption makes the second transcript incomplete.
4. **Unrelated dictations.** `finish` can wait indefinitely while an unrelated UUID stays active, then attach unrelated words. Preserve that session and avoid its History result and helper event. A replacement UUID also invalidates the old claim. Save this take independently using local speech. Avoid inserting into or overwriting an unrelated dictation.
5. **One insertion.** `RecordingPaste.deliver` counted a helper key as evidence of words. `Editor.paste` accepted any edit. For an owned take, intercept the companion and post one complete payload. For uncertain helper delivery, preserve the full message for manual copy. Never send a suffix without proof that precisely the expected words were inserted at the intended position. Never retry a post of unknown effect.
6. **Intent through completion.** Snapshot editor identity, secure status, value and selection at release where available. Recheck focus and content before posting. Recheck cancellation after suspension. A new gesture should retire any stale publication and clipboard restoration. Once posted, distinguish unverified from confirmed. Compare the intended added text and unique recording path against the original range, allowing only demonstrated editor normalization. A preexisting occurrence, unrelated keystroke, unreadable AX value or helper event does not prove insertion.
7. **Clipboard safety.** A change counter plus equality of plain text cannot attribute a write. The old restore watch could replace a fresh user copy of the same string, including richer formats. It could survive a new manual Copy. Bound restoration to a specific take and evidence of the helper transaction. Stop on any unrelated change. Never replace mixed or non-text data based on a matching plain text flavor alone. No general pasteboard compare-and-swap exists in this code.
8. **Timeouts.** Time limits can bound latency. They cannot establish UUID identity, that an editor accepted text, or that a helper will never paste. Record these outcomes separately. The original two-second inactive NULL-row rule and two-second filter expiry are heuristics. A helper process ID identifies the process, not the take. A recorded key event cannot distinguish two overlapping dictations from that process.

## Interface boundary

I used `plutil` to inspect Wispr Flow 1.6.1898. It advertises the `wispr-flow` URL scheme. I found no bundled sdef or intentdefinition files with `find`. The installed integration sends a start or stop link without a session ID, reads local preferences and SQLite, and filters the companion by process ID. These observations do not establish a supported session-specific callback or a future compatibility guarantee.

The [Wispr voice API](https://api-docs.wisprflow.ai/introduction) offers direct audio transcription via REST or WebSocket with API credentials or generated tokens. That would return text separately from insertion but would change the product's account, service and privacy requirements. The existing installed-app option should identify unsupported versions honestly and keep the independent Apple path usable.

## Acceptance checks

- Reproduce the measured timing above, including the late Space and quick release. Also test Control first, Function first, long holds without Space, Space before identification, both stop gestures and Escape during processing.
- Compare the movie's actual stream durations, final transcript, exact added editor text and clipboard contents after the helper's restore. Assert one path and one copy of the words. Exercise a nonempty draft, selected text, repeated words, and the intended T3 composer without sending anything.
- Repeat with a previously running independent dictation, a changed UUID, missed helper event, local fallback, no audio and a new plain Function dictation immediately after recording. Verify no lost opening speech and no interference with the next dictation.
- Test focus changes, same-editor cursor movement, user edits, clipboard replacement including non-text data, secure and unreadable fields, disabled auto-paste, and cancellation after release. Require honest status for ambiguous effects and no duplicate attempt.
- Separate posted HID input, actual hardware, scratch field and real editor evidence. Record durations, lengths, outcome and reason only. Keep dictated text and editor contents out of diagnostics.
