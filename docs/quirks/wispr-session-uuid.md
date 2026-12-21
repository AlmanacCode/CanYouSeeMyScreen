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
