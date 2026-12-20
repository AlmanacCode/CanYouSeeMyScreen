import CoreGraphics
import CoreMedia
import Foundation
import VideoToolbox

public struct ColorPatch {
    public let name: String
    public let hex: UInt32
    public var wide = false

    public var color: CGColor {
        let space = CGColorSpace(name: wide ? CGColorSpace.displayP3 : CGColorSpace.sRGB)!
        let rgb = [CGFloat((hex >> 16) & 255), CGFloat((hex >> 8) & 255), CGFloat(hex & 255)]
        return CGColor(colorSpace: space, components: rgb.map { $0 / 255 } + [1])!
    }
}

public let card: [ColorPatch] = [
    .init(name: "twilight", hex: 0x7099d5), .init(name: "teal", hex: 0x59b4ae),
    .init(name: "sage", hex: 0x8bba86), .init(name: "honey", hex: 0xe3b45f),
    .init(name: "terracotta", hex: 0xdb926a), .init(name: "red", hex: 0xdb6966),
    .init(name: "rose", hex: 0xd17fa3), .init(name: "lilac", hex: 0xaa94dc),
    .init(name: "recording red", hex: 0xff4b33), .init(name: "sRGB red", hex: 0xff0000),
    .init(name: "sRGB green", hex: 0x00ff00), .init(name: "sRGB blue", hex: 0x0000ff),
    .init(name: "black", hex: 0), .init(name: "near black 4", hex: 0x040404),
    .init(name: "near black 16", hex: 0x101010), .init(name: "gray 64", hex: 0x404040),
    .init(name: "gray 128", hex: 0x808080), .init(name: "gray 192", hex: 0xc0c0c0),
    .init(name: "near white 235", hex: 0xebebeb), .init(name: "near white 251", hex: 0xfbfbfb),
    .init(name: "white", hex: 0xffffff), .init(name: "P3 red", hex: 0xff0000, wide: true),
    .init(name: "P3 green", hex: 0x00ff00, wide: true), .init(name: "P3 orange", hex: 0xff6800, wide: true)
]

public func drawColorCard(in context: CGContext, bounds: CGRect) {
    let width = bounds.width / 6
    let height = bounds.height / 4
    for (index, patch) in card.enumerated() {
        context.setFillColor(patch.color)
        context.fill(CGRect(x: bounds.minX + CGFloat(index % 6) * width,
                            y: bounds.minY + CGFloat(3 - index / 6) * height,
                            width: width, height: height))
    }
    // Five line widths across a neutral patch to isolate chroma subsampling.
    context.setFillColor(CGColor(gray: 0.5, alpha: 1))
    context.fill(CGRect(x: bounds.minX + width * 2, y: bounds.minY + height * 2 + height / 8, width: width, height: height / 5))
    context.setFillColor(card[8].color)
    for (i, pixels) in [1, 2, 3, 4, 8].enumerated() {
        context.fill(CGRect(x: bounds.minX + width * 2 + CGFloat(i + 1) * width / 7,
                            y: bounds.minY + height * 2 + height / 8, width: CGFloat(pixels), height: height / 5))
    }
}

public func encodeColorCard(in root: URL, settings: Settings) async throws -> (URL, Stats) {
    let folder = root.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    do {
        let movie = try Movie(url: folder.appendingPathComponent("recording.mp4"), settings: settings, realtime: false)
        var image: CVPixelBuffer?
        let status = CVPixelBufferCreate(nil, settings.width, settings.height, kCVPixelFormatType_32BGRA, [
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ] as CFDictionary, &image)
        guard status == kCVReturnSuccess, let image else { throw CaptureError.writerFailed }
        CVPixelBufferLockBaseAddress(image, [])
        let context = CGContext(data: CVPixelBufferGetBaseAddress(image), width: settings.width, height: settings.height,
                                bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(image),
                                space: settings.captureColorSpace,
                                bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        if let context {
            drawColorCard(in: context, bounds: CGRect(x: 0, y: 0, width: settings.width, height: settings.height))
        }
        CVPixelBufferUnlockBaseAddress(image, [])
        guard context != nil else { throw CaptureError.writerFailed }
        CVBufferSetAttachment(image, kCVImageBufferCGColorSpaceKey, settings.captureColorSpace, .shouldPropagate)
        let start = DispatchTime.now().uptimeNanoseconds
        let source = try convertToCaptureFormat(image, settings: settings)
        movie.frame(source, at: .zero, start: start)
        movie.frame(source, at: CMTime(value: 29, timescale: 30), start: start)
        let stop = DispatchTime.now().uptimeNanoseconds
        let url = try await movie.finish(at: CMTime(value: 1, timescale: 1))
        movie.stats.stopMs = ms(since: stop)
        return (url, movie.stats)
    } catch {
        try? FileManager.default.removeItem(at: folder)
        throw error
    }
}


func convertToCaptureFormat(_ source: CVPixelBuffer, settings: Settings) throws -> CVPixelBuffer {
    guard settings.sourcePixelFormat != kCVPixelFormatType_32BGRA else { return source }
    var output: CVPixelBuffer?
    let created = CVPixelBufferCreate(nil, settings.width, settings.height, settings.sourcePixelFormat, [
        kCVPixelBufferIOSurfacePropertiesKey as String: [:]
    ] as CFDictionary, &output)
    var session: VTPixelTransferSession?
    guard created == noErr, let output, VTPixelTransferSessionCreate(allocator: nil, pixelTransferSessionOut: &session) == noErr, let session else {
        throw CaptureError.writerFailed
    }
    CVBufferSetAttachment(output, kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_709_2, .shouldPropagate)
    guard VTPixelTransferSessionTransferImage(session, from: source, to: output) == noErr else {
        throw CaptureError.writerFailed
    }
    return output
}
