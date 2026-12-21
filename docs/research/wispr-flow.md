# Wispr Flow and the clipboard

## One session

The app reads the installed helper and preferences. The Fn event timestamp identifies the active push-to-talk session even if Control comes much later. When there is no matching session after the short adoption window, the app requests hands-free dictation. An unrelated active session is left alone. Lock promotes an adopted Fn session using the configured shortcut. An explicit cancellation dismisses the owned active UUID. For a slip, Fn release ends an adopted push-to-talk session without sending Escape. A hands-free session started through a link still needs a stop. When Apple is selected and Fn has already triggered Wispr, the app dismisses only the matching push-to-talk session and never opens a start link.

A read-only SQLite connection looks up that UUID in History. A missing or processing row and a raw row with speech are pending. A raw row with empty ASR text or a no-audio row completes immediately as silence. A formatted row supplies the saved words. The history actor runs separately from capture. The writer needs the transcript before it can publish the final folder name. A missing result after two seconds or unavailable Wispr uses the already-running Apple recognizer and records the reason. When the helper key arrives before the row commits, the remaining history wait is capped at 100 ms. A helper event carries no UUID and never supplies transcript text.

## Two applications insert text

For a spoken Wispr take the companion inserts the words. The keyboard tap observes its Command-V and lets it through. The editor still needs time to read the clipboard. The app checks the original text field for a change before posting the recording line. The backup is a formatted row with an observed editor change. A 250 ms limit bounds waiting for the edit. With automatic paste turned off, only the matching helper key pair is intercepted. A new Fn gesture retires that candidate.

Apple and silent takes insert the complete message once. A silent message begins with the recording label. The app checks the same focused accessibility element and process before posting Command-V to that process. A changed value containing the insertion confirms delivery within 350 ms. Secure input, a missing text target or missing access leaves a copy. Editors without readable accessibility values may receive text without confirming it.

The clipboard ends with the full message. For two seconds after a spoken Wispr result the app watches for clipboard changes. This task is independent of the keyboard observer and remains alive after publication. It skips an intermediate clear, repairs returns to the old text, the exact current recording suffix or this dictation, and stops when it sees unrelated content. The next publication cancels the old watch. Another copy of precisely the previous text is indistinguishable from a restore. The clipboard has no atomic comparison and replacement. A delayed helper, a change of focus during delivery, non-text contents or another writer racing the write can still defeat the heuristic.

## Evidence

The signed app's public unified log records folder, milliseconds relative to release, engine, UUID, status transitions, helper, insertion and clipboard events. It records lengths only. Use `/usr/bin/log show --predicate 'subsystem == "dev.almanac.cysms"' --last 5m`. The signed scratch editor check observed the formatted row at 447 ms, helper at 454 ms, visible words at 500 ms and the line at 534 ms. A restore at 985 ms was repaired. A silent example showed only the recording line at 329 ms. See [contextual capitalization](../quirks/wispr-contextual-capitalization.md).

The live harness uses posted events and synthetic speech in a focused scratch editor. It checks normal Fn dictation afterward. It requires an authorized live window, a signed development installation and the shared live lock. Set `CYSMS_LIVE_UNTIL` to the authorized local end time in `YYYYMMDDHHMM` format. The runner reserves 90 seconds before starting each scenario. Results do not establish behavior with physical fingers, every accessibility implementation or a different Flow release.

## Quick retry experiment

A signed development build received a 40 ms hold and another chord at each gap below. The probe played the same synthesized sentence each time. The history status was read by UUID. Times measure release to the recording line appearing in a scratch text view.

| Gap | Slip dismissal | Wispr result | Engine | Line visible in ms | Clipboard at 3 s |
| --- | --- | --- | --- | --- | --- |
| 300 ms | Escape | NULL twice | Apple | 2,152 and 2,104 | Both complete |
| 600 ms | Escape | Formatted twice | Wispr | 507 and 513 | Both complete |
| 1,000 ms | Escape | Formatted twice | Wispr | 551 and 555 | Both complete |
| 1,500 ms | Escape | Formatted twice | Wispr | 490 and 559 | Both complete |
| 300 ms | Natural Fn release | Formatted four times | Wispr | 564, 580, 565 and 561 | All complete |
| No retry | Natural Fn release | No words inserted | None | No paste | Unchanged twice |

Both isolated slips left the scratch editor empty and Wispr idle at three seconds. A normal Fn dictation worked after each slip. One additional run labelled as a standalone slip actually retried after 300 ms and inserted a complete result in 620 ms. The probe now distinguishes the two cases explicitly.

In the failed 300 ms trials the app sent Escape 42 and 37 ms after the first release, before the next Fn press. No cancel stop link was sent in any of the eight trials. Both retry rows remained NULL. The fallback supplied one sentence and saved its reason. In the first natural-release comparison, Wispr accepted a new hands-free request and produced the words. The measurements support avoiding Escape after a slip. They do not establish the internal cause in Wispr or an exact time threshold.

## Clipboard readback

The signed scratch harness ran five silent-then-spoken and five spoken-then-spoken sequences. The second take started Control first. Every read three seconds after the recording line appeared matched that take's text and folder exactly. In all 15 spoken rows Wispr added one trailing space to the inserted text. Nine also changed the initial to lowercase. No other words, case, quotes or punctuation changed.

The table shows the second take in each sequence. The last two columns come from the paste log. The watch length is the plain-text character count at the end of the two-second restore watch.

| Previous take | Folder suffix | Words ms | Line ms | Restore repaired ms | Watch length |
| --- | --- | ---: | ---: | ---: | ---: |
| Silent | 1925-3 | 435 | 489 | 955 | 103 |
| Silent | 1926-2 | 441 | 493 | 958 | 103 |
| Silent | 1926-4 | 497 | 548 | 1,018 | 103 |
| Silent | 1927-2 | 442 | 491 | 960 | 103 |
| Silent | 1927-4 | 470 | 519 | 978 | 103 |
| Spoken | 1928 | 496 | 545 | 1,007 | 101 |
| Spoken | 1928-3 | 423 | 475 | 943 | 103 |
| Spoken | 1928-5 | 526 | 577 | 1,050 | 103 |
| Spoken | 1929-2 | 473 | 522 | 993 | 103 |
| Spoken | 1929-4 | 470 | 524 | 994 | 103 |

A separate setup observation saw 74 characters after a 97-character write. Length alone cannot identify the old value. In particular, it cannot distinguish a previous recording from the temporary suffix. The old watch retired on the first clipboard change. The revised watch survives an intermediate clear and known temporary writes. A genuinely newer unrelated copy ends it. The scratch results above verify these sequences, not the exact cause of the earlier observation.
