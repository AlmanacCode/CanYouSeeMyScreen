# ScreenCaptureKit and Swift 6: "sending 'stream' risks causing data races"

In Swift 6 language mode (Swift 6.0.2, SDK 15.1), calling
`try await stream.startCapture()` or `stopCapture()` on an `SCStream` held by a
`@MainActor` class fails to compile:

```
error: sending 'stream' risks causing data races
```

`SCStream` is not marked `Sendable` in this SDK, and the async method runs off
the main actor. This was tested on 2026-12-20 in
`spikes/foundations/app-spm/Sources/CaptureCore`.

Avoid: `@preconcurrency import ScreenCaptureKit`, kept to the one file that owns
the stream. Check again with the macOS 26 and 27 SDKs. Remove the attribute
once the SDK annotates the type.
