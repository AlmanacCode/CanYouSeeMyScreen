# Synthetic flags are visible during secure input

From `spikes/shortcut`, run `zsh run-sink.zsh secure probe hold`. The scratch app reports `secure enable=0 status=true`; the diagnostic process still receives posted flags changes. Re-run with `monitor` instead of `probe` to see the shortcut stay silent.

Synthetic flags cannot establish what a physical password-field keystroke does. Gate the shortcut explicitly on secure input and cancel any in-flight recording. The scratch app disables secure input after four seconds.
