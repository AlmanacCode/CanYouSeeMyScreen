# CGEventPost does not produce a keyboard device report

Run `zsh run-sink.zsh wait probe lock` from `spikes/shortcut`. The CG taps saw the key 63 and key 59 flag changes. IOHID and CoreHID both discovered the built-in device but did not report raw input. The host's post-to-callback timing also varied widely.

Use this probe to test filtering and state transitions. Use hardware for Fn device coverage, globe actions, and physical-to-callback timing.
