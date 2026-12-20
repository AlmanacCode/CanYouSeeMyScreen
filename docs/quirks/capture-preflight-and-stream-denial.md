# Capture can be refused after a successful preflight

The SwiftPM executable had `screen=true microphone=3`. Short captures worked. Later it returned ScreenCaptureKit error `-3801` (capture authorization declined) and some requests never completed in the harness. Reproduce by running `capture-spike permissions` and then separate `record --seconds 5` processes. A successful preflight does not prove the next live request will succeed, and the CLI host does not establish permissions for a signed app bundle.

Bound the wait for enumeration, start and stop. Report the framework error as the runtime result and clean the pending recording if the stream fails. If a timed-out start later succeeds, stop that stream. The precise permission transition on this Mac was not observed.
