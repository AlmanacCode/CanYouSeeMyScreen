# Time the event that happened, then check the pixels

One nominal 60 s CLI trial held about 64 s of wall time. Its stop-to-ready measurement begins when the stop request actually ran. A planned timer deadline cannot stand in for keyboard-event delivery.

A display switch made during a stationary shot also yielded an apparent 873 ms gap between complete frame callbacks, although ScreenCaptureKit acknowledged the filter in 43 ms. With animated windows on both displays the corresponding gap was 68 ms. Reproduce with the colour move and animated window probes. Use controlled display markers or periodic motion to distinguish a slow switch from a long span with no changed pixels.
