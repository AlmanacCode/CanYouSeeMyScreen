# A passive tap can return a port before keyboard permission

The packaged scratch probe reported `ax=false listen=false post=false` but returned both passive CG tap ports and a global AppKit monitor token. The active tap failed and IOHID open returned `0xe00002e2`. The same build launched from the existing trusted shell created the active tap.

Reproduce with `swift build` and `zsh run-sink.zsh url` from `spikes/shortcut`, adding the `probe` argument to the temporary app launch to print all interfaces. Verify the actual training gesture in the app before advancing onboarding.
