# SwiftPM cannot build a universal binary without Xcode

On a Mac with only the Command Line Tools, `swift build -c release --arch arm64
--arch x86_64` fails, because building several architectures at once goes
through `xcbuild`, which comes with Xcode. This was tested with Swift 6.0.2
and CLT SDK 15.1 on 2026-12-20.

Avoid: build each architecture with `--triple`, then join the two binaries:

```sh
swift build -c release --triple arm64-apple-macosx15.0
swift build -c release --triple x86_64-apple-macosx15.0
lipo -create .build/arm64-apple-macosx/release/cysms .build/x86_64-apple-macosx/release/cysms -output cysms
```

The x86_64 cold build took 44 s. Two other things are missing without Xcode:
`actool`, so asset catalogs cannot be compiled (make the icon with
`iconutil`), and the `#Preview` macro plugin.
