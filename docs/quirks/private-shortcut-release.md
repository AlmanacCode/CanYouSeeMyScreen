# Losing the process that holds Function

On macOS 27 a private CGEventSource posted Function and then Control.
Terminating that process without sending flagsChanged for key-up left
the recorder and Wispr listening. A hardware modifier poll cannot tell
whether the private keys are down.

To reproduce in an isolated test, quit the live scratch probe during a
hold before Space. Use `scripts/diagnose.sh 1m` and check the active
session in the provider. A hands-free stop URL alone did not end this
push-to-talk session.

The recorder now detects a vanished sender on the health poll, seals
media, dismisses its own identified session, uses local audio for the
partial transcript and withholds insertion. The repeat produced
`cancel The app holding the shortcut closed.`, `requested dismissal`
and `delivery withheld`. No pending capture or active dictation remained.
