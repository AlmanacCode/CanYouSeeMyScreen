# AVAssetWriter reports disk exhaustion after recording has started

A 30 s synthetic recording to a disposable 16 MiB HFS+ disk image ran out of space. AVFoundation reported code `-11807`, with POSIX code 28 underneath. The spike discarded the incomplete folder. Neither the final MP4 nor its hidden working file remained.

Reproduce on a disposable volume with about 15 MiB free. Keep the final path unpublished until writer completion. A capacity check at start cannot reserve space for the whole recording.
