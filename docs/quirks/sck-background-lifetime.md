# Keep the ScreenCaptureKit background color alive

On macOS 27.2.1 with the 15.1 SDK, an optimized build of the notch demo crashed in
`CGColorSpaceGetModel` from `-[SCStream serializeStreamProperties]` while starting
capture. Previous runs happened to work. The SDK's `SCStream.h` declares
`@property(nonatomic, assign) CGColorRef backgroundColor;`.

To reproduce the risky lifetime, assign a temporary NSColor's cgColor to a
configuration, build several streams and start them later. The object may be
gone before serialization. The crash is intermittent.

The spike leaves the background unset and composites the captured alpha onto a
solid color in the sheet generator. If a capture needs a color, keep a strong
reference for the lifetime of the stream.
