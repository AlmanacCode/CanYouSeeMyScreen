# One slow tap callback can hold up later events

Run `zsh run-sink.zsh wait 'probe stall' lock` from `spikes/shortcut`. Sleeping for 1 s in the active callback delayed later passive observations by about 0.85–1.04 s. The active tap got `tapDisabledByTimeout`. The next chord reached it after re-enabling it.

Keep the callback short. Cancel the recording after any interruption, re-enable after a timeout and wait for a clean release before arming again.
