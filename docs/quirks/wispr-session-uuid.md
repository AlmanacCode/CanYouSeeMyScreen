# Match the live dictation before reading History

**Measured on 1.6.1898.** During a hands-free link take,
`prefs.activeDictationSession.uuid` in Flow's config matched exactly one
`History.transcriptEntityId` while the status and text were still null.
The start timestamp was in Unix milliseconds. The config entry returned to
null after completion. The first probe's forced conversion of SQL NULL
crashed. A missing status is normal while waiting.

**Measured workaround.** Run `zsh Tests/Wispr/run.sh 1`. The engine checks
that Flow was idle, sends the start link, captures the new UUID and polls
only that primary key in a read-only connection. Each read resets the
statement so the next read sees newer commits. Never query the latest text.

**Measured Fn-first update.** With Flow push-to-talk on Fn, the session can
precede the chord. Pass the first Fn event's date to the engine. The session
may not be visible at 170 ms. Adopt only an ID started inside the gesture.
The hands-free link ignores an active hold. The shortcut can instead promote
it. Posting Fn+Space while Control was still down inserted a space in the
scratch field. Posting Control-up before Fn+Space retained the UUID across
release. Tagged events are filtered at the annotated session tap.
Run `zsh Tests/Wispr/run.sh branch locked 10 170`.

**Measured Settings check.** `WisprFlow.bindings()` returned seven bindings
here, including Fn+Space for popo and Escape for dismiss. The lock and
cancel paths use that same parser. `scripts/test.sh` covered one malformed
key alongside four valid bindings. A malformed entry produced one diagnostic
and left the four intact.
