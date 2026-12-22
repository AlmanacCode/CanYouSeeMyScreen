# A key event and a pointer sample can disagree by hours

Observed on Apple silicon with the signed development app. The HID event
timestamp advanced about 24 million units per second. The release poll and
pointer sampler used a billion. A 35-second hold yielded 0.85 seconds of
video. A release from the poll produced a 37-hour timeline for four seconds
of capture. Wispr ownership checks also used the incorrect press date.

Stamp each callback once with Dispatch uptime, the same clock as capture.
Do not use the raw event timestamp as uptime nanoseconds. Session flags can
also be incomplete while a chord is down. Only let hardware polling infer a
release after it has seen the complete shortcut.

Verified with posted HID events, spoken audio, real Wispr and an NSTextView.
Before the polling fix, the take ended 400 ms into a continued hold and
only dictation landed. Afterward, Function first, Control first, and Space
followed by Function to stop each inserted one complete message in the
scratch field. Video and audio lengths differed by at most 63 ms. These
checks do not establish the behavior of a physical keyboard or every editor.
