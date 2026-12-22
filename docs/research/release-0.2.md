# Can You See My Screen 0.2.0

21 December 2026 · Apple silicon, macOS 27 · private source release

## What changed

The old gesture handler treated a long pause between Function and Control as evidence of an unrelated dictation. It could leave the transcript and screen reference in different places. The recorder now tracks the held keys and the Wispr session separately. It sends one combined message when the editor is still safe to use. A changed selection or an uncertain insertion never triggers a second paste. Copy and automatic insertion both use the words followed by a single @ recording reference.

The recording stays local even when Wispr fails. Apple Speech supplies word timing and can supply replacement text. A fallback is distinct from a recording with no recognized words. The first live tests reproduced avoidable fallback. A helper event arrived after the old 400 ms history wait. Waiting for the matching result within a bounded deadline and forwarding the hands-free gesture promptly fixed the delayed case in repeated trials. Wispr remains an optional external dependency.

See [delivery](delivery-audit.md), [live tests](reliability-audit.md), [input](input-audit.md), [media](media-audit.md) and [windows](ui-audit.md). The earlier development test counts in those reports describe earlier builds.

## Verification

* scripts/test.sh passed 128 tests. The signed release executable passed --check-windows twice with isolated preferences. The checks include Copy feedback, 15 thumbnails, keyboard navigation and shared playback.
* Tests/Wispr/run.sh drove the installed signed development app with posted events and synthesized speech. The delayed replay used a 788 ms gap and Space 8.536 seconds after Control. The 20-second take delivered through Wispr in 0.89 seconds after stop. The scratch editor and clipboard were checked separately. A follow-up Function dictation produced no additional recording.
* Earlier exploratory takes preserved local text when Wispr failed. This is evidence of recovery, not a measurement of fallback frequency in normal use. The tests did not revoke existing permission grants.
* The T3 composer parser recognized the @ folder reference with a trailing space. A trailing slash produced an empty basename and was removed. Native editor tests cover the final payload. Rendering and accessibility readback of a live T3 chip still need separate verification.
* codesign verified the app and disk image. hdiutil verify passed. The local installer has no notarization ticket. Clean-account installation and Gatekeeper acceptance remain unverified. Only source belongs in this GitHub release.

## Limits

A live recording can omit the tray and indicator. The saved pixels cannot prove a Copy confirmation appeared. A display change is not proof of a macOS Space switch. The Wispr integration depends on local app behavior. The recorder cannot guarantee insertion into every editor. Keep the saved recording and use Copy when insertion is uncertain.

The final live pass also checked typing with Shift, editing after release, changed selection, cancellation, quick retry, a dictated list, both key orders, switching apps, right-click and dragging. The three-display test saved 182 drawn points across three displays. Control-first and app switching initially lost scratch focus. Both passed on a clean rerun, including a separate Function dictation. Results are per scenario, with retries reported, and do not represent an unattended success rate.
