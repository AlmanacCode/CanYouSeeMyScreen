import AppKit
import AVFoundation
import Capture
import CoreText
import ImageIO
import UniformTypeIdentifiers

@MainActor private final class ScaleView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.setFillColor(CGColor(red: 0.08, green: 0.10, blue: 0.14, alpha: 1))
        context.fill(bounds)
        for index in 0..<54 {
            let size = CGFloat(7 + index % 11)
            let x = bounds.width * 0.69
            let y = bounds.height - CGFloat(index + 2) * 18
            let font = CTFontCreateWithName("Menlo" as CFString, size, nil)
            let color = CGColor(red: index % 2 == 0 ? 0.47 : 0.9, green: 0.76, blue: 0.93, alpha: 1)
            let attributes = [kCTFontAttributeName: font, kCTForegroundColorAttributeName: color] as CFDictionary
            let text = "let row_\(index) = activeWindows.filter { $0.isOnScreen }    0O 1l I {[]}"
            let line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, text as CFString, attributes))
            context.textPosition = CGPoint(x: x, y: y)
            CTLineDraw(line, context)
        }
    }
}

@MainActor func scaleProbe(root: URL, display: UInt32, height: Int) async throws {
    NSApplication.shared.setActivationPolicy(.accessory)
    guard let screen = NSScreen.screens.first(where: {
        ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32) == display
    }) else { throw CaptureError.displayMissing }
    let window = NSWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.contentView = ScaleView(frame: NSRect(origin: .zero, size: screen.frame.size))
    window.level = .screenSaver
    window.ignoresMouseEvents = true
    window.orderFrontRegardless()
    defer { window.orderOut(nil) }
    try await Task.sleep(for: .milliseconds(160))
    for method in ["stream", "encoder", "post"] {
        var settings = Settings()
        settings.height = height
        settings.scale = method
        do {
            let recorder = Recorder(settings: settings)
            try await recorder.prepare(displayID: display)
            let cpu = clock()
            try await recorder.start(in: root)
            try await Task.sleep(for: .milliseconds(800))
            let url = try await recorder.stop()
            let ms = Double(clock() - cpu) / Double(CLOCKS_PER_SEC) * 1000
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.requestedTimeToleranceAfter = .zero
            let image: CGImage = try await withCheckedThrowingContinuation { continuation in
                generator.generateCGImageAsynchronously(for: CMTime(seconds: 0.4, preferredTimescale: 600)) { image, _, error in
                    if let image { continuation.resume(returning: image) }
                    else { continuation.resume(throwing: error ?? CaptureError.writerFailed) }
                }
            }
            let still = url.deletingLastPathComponent().appendingPathComponent("scale.png")
            guard let output = CGImageDestinationCreateWithURL(still as CFURL, UTType.png.identifier as CFString, 1, nil)
            else { throw CaptureError.writerFailed }
            CGImageDestinationAddImage(output, image, nil)
            guard CGImageDestinationFinalize(output) else { throw CaptureError.writerFailed }
            print("\(method) \(image.width)x\(image.height) firstMs=\(recorder.stats.firstFrameMs ?? -1) stopMs=\(recorder.stats.stopMs ?? -1) cpuMs=\(ms)")
            try countChartTokens(at: still)
        } catch { print("\(method) \(error)") }
    }
}
