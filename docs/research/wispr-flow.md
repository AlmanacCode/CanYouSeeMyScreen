# Wispr Flow and the clipboard

## Which dictation belongs to a take?

**Measured on Dec 21.** Compared shortcut, take and Wispr events from
`/usr/bin/log show --predicate 'subsystem == "dev.almanac.cysms"'` with
History timestamps, statuses, durations and word counts from `sqlite3 -readonly`.
History time and log time are proxies for the live settings and event clocks.

* Three refusals had nearby starts at −39, −37 and +2 ms from the logged
  function press. The old 0…500 ms check rejects the first two in replay.
  It accepts +2 ms. The actual active UUID and settings time at refusal
  were not logged, so that refusal remains unexplained.
* All three Space gestures reached lock. The first rows were dismissed,
  NULL and NULL. One replacement started 391 ms after the chord and
  finished formatted with 78 words. In another take Control followed
  function by 153 ms, lock followed 370 ms later, two further rows were
  NULL and the original UUID timed out after 2,018 ms.
* This supports a startup race. It does not prove which physical key,
  synthetic promotion or competing app cancelled Wispr. A session tap
  cannot hide keys from earlier observers. HeyClicky reportedly shares
  function + control. This change does not detect or reconfigure it.

## Current recording contract

A hold starts with a real Function edge. Both modifier orders work. The
second key starts screen capture. The time between keys has no upper limit.
An active session that started before Function is ineligible. An older
session can disappear while the previous tap retires. The recorder waits
for the new UUID or an idle provider and never promotes or stops that old
UUID. Session start dates come from Wispr. A clock discrepancy can still
make a valid hold ineligible. The integration cannot prove which process
initiated a concurrent start.

A cold start can defer speech startup past the first Space and Fn release.
In the 20:35 live log the lock arrived 93 ms after chord-down, a key lifted
17 ms later and the recorder first followed the hold about a second later.
On chord-down the coordinator now binds an already visible matching UUID
before starting the capture engine. The async recorder uses that same
session and helper registration. This does not guarantee promotion when
the UUID is still missing as the user lifts Fn.

The recorder remembers Space if it arrives before Wispr reports its UUID.
Once both are known it requests promotion on that same hold. Release checks
the current UUID and requests stop without waiting for local audio to drain.
The matching History row is the only source of Wispr text. Apple runs on
the recording audio and supplies local timing or fallback words.

The app intercepts a matching companion Command-V and publishes one
message with the complete transcript and folder. There is no suffix-only
paste. When automatic insertion is uncertain it keeps the full message
available to copy. An unreadable or secure target, a changed editor, or a
moved selection prevents insertion. The app checks for the actual message
in the editor after posting. It never repeats a paste on an uncertain result.

## Which delays remain and why

* 300 ms is the user gesture policy for a tap or a finger slip. Space
  commits the hold immediately. See [shortcut audit](input-audit.md).
* The 350 ms startup budget gives an asynchronous hold time to appear.
  URL activation has a two-second response budget. Neither establishes
  identity by itself. Polling exists because the installed provider
  exposes no session callback to this app.
* History has five seconds to finish even if the helper posts first.
  The [receiver study](wispr-receiver-study.md) found formatted rows
  arriving after the helper. One observed gap was 2,935 ms. The old
  400 ms cap could discard the only transcript covering speech before
  Control. Missing data cannot establish that a paste was abandoned.
* If formatting arrives first, allow up to 250 ms for the intercepted key.
  Expiry leaves a copy. Never infer that the editor already has the words.
* Accessibility readback backs off from 16 ms to 512 ms. It can miss a
  slow or transformed edit. Only the positive check reports success.
* The companion can restore the prior clipboard after insertion. The
  two-second watch repairs attributable temporary values and yields on a
  new gesture, a manual copy or unrelated content. A copy identical to the
  previous text and a third-party restoration remain indistinguishable.

## Limits of this integration

The companion's key carries its process ID, not a transcript UUID. Two
overlapping dictations can race. A local configuration file, database
and URL scheme are not a supported transactional API. Keep real-editor
checks in [the live probe](../../Tests/Wispr/README.md) and record
provider versions before shipping. The evidence below includes trials
from earlier implementations and must not be treated as a release result.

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


## Clipboard handoff test

The isolated pasteboard test `newerCopyWinsAtCommitAndDuringEditorVerification`
replaced the clipboard after commit and during rejected editor verification.
Before the fix it reported four failed assertions. It now preserves the newer
copy in both cases, does not post a paste for a lost commit and does not report
a recoverable copy after losing verification. The checks use a stable clipboard
revision. There is no atomic macOS operation spanning the clipboard and editor.

## Joining a dictation after Fn + Space

The shortcut monitor recognizes a standalone Control only after observing
Fn + Space on the default shortcut. A tap joins on release. A hold joins after
0.3 seconds, because the owner held Control while talking on 2026-12-24 and the
video missed those words. Letting go of a held Control changes nothing. Another
key, mouse button or scroll before the join rules it out. A second Fn press
belongs to Wispr. This avoids delaying a normal stop. Pausing on Control for
longer than 0.3 seconds before a shortcut such as Control-C joins by mistake.
There is no measurement of how often that happens.

The installed Flow 1.6.1959 preferences expose a session ID and start time,
but no live lock bit. The gesture is evidence of intent only. Check the same
session at Control and again before binding. Do not send another start or
Space to a joined session. A physical Space can still promote a push-to-talk
session known to predate an unsuccessful start link.

The full message can begin before the video. Keep the full text for delivery.
Only local speech from the captured interval can supply video timestamps for
joined takes. If that speech is unavailable, leave the clip without captions.

Tested with scripts/test.sh using constructed events and session snapshots.
These tests cannot establish live key delivery or verify Flow's final paste.
A live check should dictate a prefix, use Control-click and Control-arrow,
then tap Control, speak a suffix and stop with Fn. Verify one session, one
paste containing both phrases, and only the suffix in exported captions.
