# A changed screen and a running clock are different things

A 5 s warm-mic trial produced 35 ScreenCaptureKit idle notifications and only 105 complete video samples. Idle notifications do not carry a fresh image. Reproduce with `capture-spike record --seconds 5 --mic --warm 2`, then observe `idleFrames` in the JSON.

Feed complete frames at their source presentation times. At stop, extend a static tail using the last image and an explicit session end. A controlled file with two samples still probed at exactly 60 seconds and decoded near its tail. Treat uniform frame sampling for the agent as a reader concern.
