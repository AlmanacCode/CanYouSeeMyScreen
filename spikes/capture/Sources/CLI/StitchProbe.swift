import AppKit
import AVFoundation
import Capture
import ScreenCaptureKit
import VideoToolbox

@MainActor func stitchProbe(root: URL) async throws {
    let displayID = CGMainDisplayID()
    guard let screen = NSScreen.screens.first(where: {
        ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32) == displayID
    }) else { throw CaptureError.displayMissing }

    NSApplication.shared.setActivationPolicy(.accessory)
    let frame = screen.frame
    let window = NSWindow(
        contentRect: CGRect(x: frame.minX + frame.width * 0.72, y: frame.minY + frame.height * 0.38,
                            width: frame.width * 0.20, height: frame.height * 0.24),
        styleMask: [.borderless], backing: .buffered, defer: false
    )
    window.ignoresMouseEvents = true
    window.level = .screenSaver
    defer { window.orderOut(nil) }
    let catalog = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
    guard let display = catalog.displays.first(where: { $0.displayID == displayID }) else { throw CaptureError.displayMissing }
    let config = SCStreamConfiguration()
    config.width = 1920
    config.height = 1080
    config.pixelFormat = kCVPixelFormatType_32BGRA
    config.colorSpaceName = CGColorSpace.sRGB
    config.preservesAspectRatio = true
    let filter = SCContentFilter(display: display, excludingWindows: [])

    for mode in ["live", "pre-chord", "on-chord"] {
        window.backgroundColor = .red
        window.orderFrontRegardless()
        window.display()
        let recorder = Recorder(settings: Settings())
        try await recorder.prepare(displayID: displayID)
        try await Task.sleep(for: .milliseconds(170))
        var seed: CVPixelBuffer?
        var screenshotMs: Double?
        if mode == "pre-chord" {
            let start = DispatchTime.now().uptimeNanoseconds
            seed = try await screenshot(filter, config)
            screenshotMs = Spike.elapsed(start)
        }
        let chord = DispatchTime.now().uptimeNanoseconds
        window.backgroundColor = .blue
        window.display()
        if mode == "on-chord" { seed = try await screenshot(filter, config); screenshotMs = Spike.elapsed(chord) }

        try await recorder.start(in: root, since: chord, experimentalFirstFrame: seed)
        try await Task.sleep(for: .milliseconds(660))
        let url = try await recorder.stop()
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw CaptureError.writerFailed }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? CaptureError.writerFailed }
        var colors = [[String: Any]]()
        while let packet = output.copyNextSampleBuffer(), let pixels = packet.imageBuffer {
            var image: CGImage?
            if VTCreateCGImageFromCVPixelBuffer(pixels, options: nil, imageOut: &image) == noErr, let image {
                colors.append(["ms": packet.presentationTimeStamp.seconds * 1000,
                               "rgb": samplePatch(image, aspect: frame.width / frame.height)])
            }
        }
        var result: [String: Any] = ["mode": mode, "colors": colors, "frameCount": recorder.stats.videoFrames]
        result["firstFrameMs"] = recorder.stats.firstFrameMs
        result["snapshotMs"] = screenshotMs
        print(String(decoding: try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]), as: UTF8.self))
    }
}

@MainActor private func screenshot(_ filter: SCContentFilter, _ config: SCStreamConfiguration) async throws -> CVPixelBuffer {
    try await withCheckedThrowingContinuation { continuation in
        SCScreenshotManager.captureSampleBuffer(contentFilter: filter, configuration: config) { sample, error in
            if let image = sample?.imageBuffer { continuation.resume(returning: image) }
            else { continuation.resume(throwing: error ?? CaptureError.writerFailed) }
        }
    }
}

private func samplePatch(_ image: CGImage, aspect: CGFloat) -> String {
    guard let rgb = CGColorSpace(name: CGColorSpace.sRGB),
          let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                                  bytesPerRow: image.width * 4, space: rgb,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return "unreadable" }
    let width = min(CGFloat(image.width), CGFloat(image.height) * aspect)
    let x = Int((CGFloat(image.width) - width) / 2 + width * 0.82)
    let y = image.height / 2
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    guard let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return "unreadable" }
    let offset = (y * image.width + x) * 4
    return "\(pixels[offset]),\(pixels[offset + 1]),\(pixels[offset + 2])"
}
