import AppKit
import AVFoundation
import Capture
import ImageIO
import ScreenCaptureKit
import UniformTypeIdentifiers

private struct Readback: Codable {
    let values: [[Double]]
    let profile: String
}

private func readback(_ image: CGImage, space: CGColorSpace, contentAspect: CGFloat? = nil, sourceWidth: CGFloat? = nil, rightStripe: Bool = false) throws -> Readback {
    let width = image.width
    let height = image.height
    guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                  bytesPerRow: width * 4, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
          let bytes = context.data?.assumingMemoryBound(to: UInt8.self) else { throw CaptureError.writerFailed }
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    func rgb(_ x: Int, _ y: Int) -> [Double] {
        let center = (y * width + x) * 4
        return (0..<3).map { Double(bytes[center + $0]) }
    }
    let aspect = contentAspect ?? CGFloat(width) / CGFloat(height)
    let fittedWidth = min(CGFloat(width), CGFloat(height) * aspect)
    let boundsWidth = fittedWidth * (rightStripe ? 0.32 : 1.0)
    let boundsHeight = min(CGFloat(height), CGFloat(width) / aspect)
    let left = (CGFloat(width) - fittedWidth) / 2 + (rightStripe ? fittedWidth * 0.68 : 0)
    let top = (CGFloat(height) - boundsHeight) / 2
    var values: [[Double]] = []
    for index in card.indices {
        let x = Int(left + CGFloat(index % 6 * 2 + 1) * boundsWidth / 12)
        let y = Int(top + CGFloat(index / 6 * 2 + 1) * boundsHeight / 8)
        let stepX = max(1, Int(boundsWidth / 96))
        let stepY = max(1, Int(boundsHeight / 64))
        var channels = [[Double](), [Double](), [Double]()]
        for dy in -2...2 {
            for dx in -2...2 {
                let pixel = rgb(x + dx * stepX, y + dy * stepY)
                for channel in channels.indices { channels[channel].append(pixel[channel]) }
            }
        }
        values.append(channels.map { $0.sorted()[$0.count / 2] })
    }
    for (i, pixels) in [1, 2, 3, 4, 8].enumerated() {
        let column = boundsWidth / 6
        let row = boundsHeight / 4
        let lineCenter = CGFloat(pixels) * fittedWidth / (sourceWidth ?? fittedWidth) / 2
        let x = Int(left + column * 2 + CGFloat(i + 1) * column / 7 + lineCenter)
        let y = Int(top + row * 1.77)
        let candidate = (-1...1).map { rgb(x + $0, y) }
        if let strongest = candidate.max(by: { ($0[0] - $0[1]) < ($1[0] - $1[1]) }) {
            values.append(strongest)
        }
    }
    return Readback(values: values, profile: (image.colorSpace?.name).map { $0 as String } ?? "none")
}

private func savePNG(_ image: CGImage, to url: URL, space: CGColorSpace) throws -> CGImage {
    guard let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                                  bytesPerRow: image.width * 4, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        throw CaptureError.writerFailed
    }
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    guard let tagged = context.makeImage(),
          let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { throw CaptureError.writerFailed }
    CGImageDestinationAddImage(destination, tagged, nil)
    guard CGImageDestinationFinalize(destination),
          let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let png = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw CaptureError.writerFailed }
    return png
}

@MainActor private final class ColorView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        if let context = NSGraphicsContext.current?.cgContext {
            context.setFillColor(CGColor(gray: 0.15, alpha: 1))
            context.fill(bounds)
            let cardBounds = CGRect(x: bounds.width * 0.68, y: 0, width: bounds.width * 0.32, height: bounds.height)
            drawColorCard(in: context, bounds: cardBounds)
        }
    }
}

@MainActor func colorProbe(root: URL, settings: Settings, displayID: UInt32?, switchTo: UInt32? = nil) async throws {
    let wall = DispatchTime.now().uptimeNanoseconds
    let url: URL
    let stats: Stats
    var screenshot: CGImage?
    var window: NSWindow?
    var sourceSize: CGSize?
    var switchResult: (updateMs: Double, frameGapMs: Double?)?
    defer { window?.orderOut(nil) }
    if let displayID {
        NSApplication.shared.setActivationPolicy(.accessory)
        guard let screen = NSScreen.screens.first(where: {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32) == displayID
        }) else { throw CaptureError.displayMissing }
        let frame = screen.frame
        sourceSize = frame.size
        let overlay = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        overlay.colorSpace = NSColorSpace.displayP3
        overlay.contentView = ColorView(frame: NSRect(origin: .zero, size: frame.size))
        overlay.level = .screenSaver
        overlay.ignoresMouseEvents = true
        window = overlay
        overlay.orderFrontRegardless()
        try await Task.sleep(for: .milliseconds(350))
        let recorder = Recorder(settings: settings)
        try await recorder.prepare(displayID: displayID)
        try await recorder.start(in: root)
        try await Task.sleep(for: .milliseconds(800))
        if let switchTo {
            guard let next = NSScreen.screens.first(where: {
                ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32) == switchTo
            }) else { throw CaptureError.displayMissing }
            overlay.setFrame(next.frame, display: true)
            sourceSize = next.frame.size
            switchResult = try await recorder.switchDisplay(to: switchTo)
            try await Task.sleep(for: .milliseconds(800))
        }
        url = try await recorder.stop()
        stats = recorder.stats
        // Separate screenshot path uses a window-only filter and P3 reference.
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        if let target = content.windows.first(where: { $0.windowID == UInt32(overlay.windowNumber) }) {
            let config = SCStreamConfiguration()
            let size = sourceSize ?? frame.size
            config.width = Int(size.width * CGFloat(settings.height) / size.height)
            config.preservesAspectRatio = true
            config.height = settings.height
            config.colorSpaceName = CGColorSpace.displayP3
            config.ignoreShadowsSingleWindow = true
            let filter = SCContentFilter(desktopIndependentWindow: target)
            screenshot = try await withCheckedThrowingContinuation { continuation in
                SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) { image, error in
                    if let error { continuation.resume(throwing: error) }
                    else { continuation.resume(returning: image) }
                }
            }
        }
    } else {
        (url, stats) = try await encodeColorCard(in: root, settings: settings)
    }
    let asset = AVURLAsset(url: url)
    let generator = AVAssetImageGenerator(asset: asset)
    generator.requestedTimeToleranceAfter = .zero
    generator.requestedTimeToleranceBefore = .zero
    generator.requestedTimeToleranceBefore = .positiveInfinity
    let stillTime = displayID == nil ? CMTime.zero : CMTime(seconds: switchTo == nil ? 0.45 : 1.25, preferredTimescale: 600)
    let image: CGImage = try await withCheckedThrowingContinuation { continuation in
        generator.generateCGImageAsynchronously(for: stillTime) { image, _, error in
            if let image { continuation.resume(returning: image) }
            else { continuation.resume(throwing: error ?? CaptureError.writerFailed) }
        }
    }
    let aspect = sourceSize.map { $0.width / $0.height }
    let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
    let p3 = CGColorSpace(name: CGColorSpace.displayP3)!
    let png = try savePNG(image, to: url.deletingLastPathComponent().appendingPathComponent("still.png"), space: srgb)
    let encoder = JSONEncoder()
    let decoded = try encoder.encode(readback(image, space: srgb, contentAspect: aspect, sourceWidth: sourceSize?.width, rightStripe: displayID != nil))
    let decodedWide = try encoder.encode(readback(image, space: p3, contentAspect: aspect, sourceWidth: sourceSize?.width, rightStripe: displayID != nil))
    let saved = try encoder.encode(readback(png, space: srgb, contentAspect: aspect, sourceWidth: sourceSize?.width, rightStripe: displayID != nil))
    var result: [String: Any] = [
        "path": url.path, "movie": try JSONSerialization.jsonObject(with: decoded),
        "movieP3": try JSONSerialization.jsonObject(with: decodedWide),
        "png": try JSONSerialization.jsonObject(with: saved),
        "names": card.map(\.name) + ["line 1 px", "line 2 px", "line 3 px", "line 4 px", "line 8 px"],
        "intended": card.map { [$0.hex >> 16 & 255, $0.hex >> 8 & 255, $0.hex & 255] },
        "wide": card.map(\.wide), "firstMs": stats.firstFrameMs ?? -1, "stopMs": stats.stopMs ?? -1,
        "wallMs": Spike.elapsed(wall), "sourceAspect": Double(aspect ?? CGFloat(settings.width) / CGFloat(settings.height)),
        "rightStripe": displayID != nil, "stillSeconds": stillTime.seconds
    ]
    if let switchResult {
        result["switchAckMs"] = switchResult.updateMs
        result["switchGapMs"] = switchResult.frameGapMs
    }
    if let screenshot {
        let reference = try encoder.encode(readback(screenshot, space: srgb, contentAspect: aspect, sourceWidth: sourceSize?.width, rightStripe: displayID != nil))
        result["screenshot"] = try JSONSerialization.jsonObject(with: reference)
    }
    print(String(decoding: try JSONSerialization.data(withJSONObject: result), as: UTF8.self))
}
