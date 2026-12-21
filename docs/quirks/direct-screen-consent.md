# The screen switch and direct capture are separate

On macOS 27 the owner saw a second consent alert after enabling Screen &
System Audio Recording. It asked about bypassing the private window picker
to access the display directly. The first practice recording ended after
0.13 seconds. The OS may repeat this request periodically, even after
successful setup. A saved success cannot promise a prompt-free future take.

A request can also leave the app absent from the Settings list if macOS
already used its first prompt. Waiting for that prompt again leaves no
way forward. Offer the app bundle itself for dragging, even without
Accessibility. Before Accessibility is available we cannot reliably tell
whether the row is already there. Only ring a unique, visible row in the
expected pane. The microphone pane may require the app to request access
before a switch appears.

The setup window can be fully covered by Settings. Its display link pauses
then. Permission checks and the nonactivating guide must run independently.
When a fresh process sees the switch and the current process does not,
offer a restart. A return to the app by itself proves nothing.

Direct access is tested only after Continue. The test uses a display filter
and a 16 × 16 source rectangle. It stops after a complete frame, with a
five-second frame deadline after stream startup. No image is retained or
written. If the check fails, keep the instructions visible. System consent
may block stream startup while the alert is awaiting a response.
