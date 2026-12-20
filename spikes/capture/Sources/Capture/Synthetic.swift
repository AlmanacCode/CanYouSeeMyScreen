import AVFoundation
import CoreGraphics
import CoreText
import Darwin
import ImageIO
import UniformTypeIdentifiers
import VideoToolbox

/// A deterministic scrolling code chart. Generates media time as fast as the encoder accepts it.
public func synthetic(in folder: URL, settings: Settings, seconds: Double, staticScreen: Bool = false, reference: Bool = false) async throws -> (URL, Stats) {
    let url = folder.appendingPathComponent("recording.mp4")
    let movie = try Movie(url: url, settings: settings, realtime: false)
    do {
        let start = DispatchTime.now().uptimeNanoseconds
        let count = max(1, Int((seconds * Double(settings.fps)).rounded()))
        let images = try (0..<30).map { try chart(settings, offset: $0) }
        if reference {
            try writeReference(images[0], to: folder.appendingPathComponent("reference.png"))
        }
        let encoded = try images.map { try convertToCaptureFormat($0, settings: settings) }
        let indices = staticScreen && count > 1 ? [0, count - 1] : Array(0..<count)
        for index in indices {
            let deadline = DispatchTime.now().uptimeNanoseconds + 5_000_000_000
            while !movie.video.isReadyForMoreMediaData, movie.origin != nil {
                if let error = movie.writer.error { throw error }
                guard DispatchTime.now().uptimeNanoseconds < deadline else { throw CaptureError.writerFailed }
                usleep(500)
            }
            movie.frame(encoded[index % encoded.count], at: CMTime(value: Int64(index), timescale: settings.fps), start: start)
            if let error = movie.error { throw error }
        }
        let stop = DispatchTime.now().uptimeNanoseconds
        _ = try await movie.finish(at: CMTime(value: Int64(count), timescale: settings.fps))
        movie.stats.stopMs = ms(since: stop)
        movie.stats.finalizeMs = movie.stats.stopMs
        return (url, movie.stats)
    } catch {
        movie.discard()
        throw error
    }
}

private func chart(_ settings: Settings, offset: Int) throws -> CVPixelBuffer {
    var image: CVPixelBuffer?
    let status = CVPixelBufferCreate(nil, settings.width, settings.height, kCVPixelFormatType_32BGRA, [
        kCVPixelBufferIOSurfacePropertiesKey as String: [:]
    ] as CFDictionary, &image)
    guard status == kCVReturnSuccess, let image else { throw CaptureError.writerFailed }
    CVPixelBufferLockBaseAddress(image, [])
    defer { CVPixelBufferUnlockBaseAddress(image, []) }
    guard let context = CGContext(data: CVPixelBufferGetBaseAddress(image), width: settings.width,
                                  height: settings.height, bitsPerComponent: 8,
                                  bytesPerRow: CVPixelBufferGetBytesPerRow(image),
                                  space: settings.captureColorSpace,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
    else { throw CaptureError.writerFailed }
    context.setFillColor(red: 0.08, green: 0.10, blue: 0.14, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: settings.width, height: settings.height))
    for row in 0..<(settings.height / 18) {
        let number = (row + offset) % 60
        let size = 8 + number % 11
        let text = "let row_\(number) = items.filter { $0.status == .ready }.map(\\.displayName)  // 0O 1l I | {[]}"
        let attributes = [
            kCTFontAttributeName: CTFontCreateWithName("Menlo" as CFString, CGFloat(size), nil),
            kCTForegroundColorAttributeName: CGColor(red: 0.78, green: number % 2 == 0 ? 0.94 : 0.78, blue: 1, alpha: 1)
        ] as CFDictionary
        let line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, text as CFString, attributes))
        let y = settings.height - (row + 1) * 18
        for x in stride(from: 24, to: settings.width - 300, by: 560) {
            context.textPosition = CGPoint(x: x, y: y)
            CTLineDraw(line, context)
        }
    }
    return image
}


private func writeReference(_ image: CVPixelBuffer, to url: URL) throws {
    var cgImage: CGImage?
    guard VTCreateCGImageFromCVPixelBuffer(image, options: nil, imageOut: &cgImage) == noErr,
          let cgImage,
          let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { throw CaptureError.writerFailed }
    CGImageDestinationAddImage(destination, cgImage, nil)
    guard CGImageDestinationFinalize(destination) else { throw CaptureError.writerFailed }
}
