import AppKit
import AVFoundation
import Capture

@MainActor func pointerPixelProbe(root: URL) async throws {
    NSApplication.shared.setActivationPolicy(.accessory)
    let display = Recorder.pointerDisplay()
    let bounds = CGDisplayBounds(display)
    guard let point = CGEvent(source: nil)?.location, bounds.contains(point),
          let screen = NSScreen.screens.first(where: {
              ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32) == display
          }) else { throw CaptureError.displayMissing }
    let local = CGPoint(x: point.x - bounds.minX, y: point.y - bounds.minY)
    let cocoa = CGPoint(x: screen.frame.minX + local.x, y: screen.frame.maxY - local.y)
    let window = NSWindow(contentRect: CGRect(x: cocoa.x - 130, y: cocoa.y - 65, width: 260, height: 130),
                          styleMask: [.borderless], backing: .buffered, defer: false)
    window.backgroundColor = .white
    window.level = .screenSaver
    window.ignoresMouseEvents = true
    window.orderFrontRegardless()
    defer { window.orderOut(nil) }
    try await Task.sleep(for: .milliseconds(200))

    for baked in [true, false] {
        var settings = Settings()
        settings.showsCursor = baked
        let recorder = Recorder(settings: settings)
        try await recorder.prepare(displayID: display)
        try await recorder.start(in: root)
        try await Task.sleep(for: .milliseconds(600))
        let url = try await recorder.stop()
        guard let end = CGEvent(source: nil)?.location, hypot(end.x - point.x, end.y - point.y) <= 2 else {
            print("pointer moved; controlled pixel comparison invalid")
            return
        }
        let images = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        images.requestedTimeToleranceAfter = .zero
        let frame: CGImage = try await withCheckedThrowingContinuation { pending in
            images.generateCGImageAsynchronously(for: CMTime(seconds: 0.3, preferredTimescale: 600)) { image, _, error in
                if let image { pending.resume(returning: image) }
                else { pending.resume(throwing: error ?? CaptureError.writerFailed) }
            }
        }
        let scale = min(CGFloat(frame.width) / bounds.width, CGFloat(frame.height) / bounds.height)
        let x = Int((CGFloat(frame.width) - bounds.width * scale) / 2 + local.x * scale)
        let y = Int((CGFloat(frame.height) - bounds.height * scale) / 2 + local.y * scale)
        guard let context = CGContext(data: nil, width: frame.width, height: frame.height, bitsPerComponent: 8,
                                      bytesPerRow: frame.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { throw CaptureError.writerFailed }
        context.draw(frame, in: CGRect(x: 0, y: 0, width: frame.width, height: frame.height))
        var dark = 0
        var bright = 0
        for row in max(0, y - 32)..<min(frame.height, y + 32) {
            for col in max(0, x - 32)..<min(frame.width, x + 32) {
                let value = pixels[(row * frame.width + col) * 4]
                if value < 96 { dark += 1 }
                if value > 220 { bright += 1 }
            }
        }
        print("baked=\(baked) darkPixels=\(dark) brightPixels=\(bright)")
    }
}
