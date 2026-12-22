import AVFoundation
import AppKit
import Coast
import CoreImage
import ImageIO
import os
import Recording

/// A picture turned into light. Blurring, or even stretching a small blur, is too slow for every frame,
/// so each is made once at the size it is shown, in points times two.
struct Haze: Sendable {
    let size: CGSize
    let video: CGRect

    nonisolated(unsafe) private static let renderer = CIContext(options: [.workingColorSpace: NSNull()])

    func render(_ picture: CGImage) -> CGImage? {
        return Self.draw(size) { context, bounds in
            context.setFillColor(Paint.player.cgColor)
            context.fill(bounds)
            let wide = bounds.insetBy(dx: -60, dy: -60)
            context.setAlpha(0.75)
            if let light = Self.blur(picture, wide.size, sigma: 60, saturation: 1.35, light: 0.62) {
                context.draw(light, in: wide)
            }
            context.setAlpha(1)
            // Only the shadow lands here. What casts it is off to the left, out of the picture.
            context.setShadow(
                offset: .init(width: 2 * size.width, height: -40), blur: 120, color: CGColor(gray: 0, alpha: 0.45))
            context.setFillColor(Paint.player.cgColor)
            let rest = CGRect(
                x: video.minX - size.width, y: bounds.height - video.maxY, width: video.width, height: video.height)
            context.addPath(CGPath(roundedRect: rest, cornerWidth: 10, cornerHeight: 10, transform: nil))
            context.fillPath()
        }
    }
    private static func draw(_ size: CGSize, _ body: (CGContext, CGRect) -> Void) -> CGImage? {
        guard let context = CGContext(
            data: nil, width: Int(size.width * 2), height: Int(size.height * 2), bitsPerComponent: 8, bytesPerRow: 0,
            space: Paint.space, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        context.scaleBy(x: 2, y: 2)
        body(context, CGRect(origin: .zero, size: size))
        return context.makeImage()
    }
    /// The picture filling `size`, blurred at a quarter of it.
    private static func blur(
        _ picture: CGImage, _ size: CGSize, sigma: Double, saturation: Double, light: Double
    ) -> CGImage? {
        let bounds = CGRect(x: 0, y: 0, width: (size.width / 4).rounded(), height: (size.height / 4).rounded())
        let scale = max(bounds.width / CGFloat(picture.width), bounds.height / CGFloat(picture.height))
        let fitted = CIImage(cgImage: picture).transformed(by: .init(scaleX: scale, y: scale))
        let image = fitted.transformed(
            by: .init(
                translationX: (bounds.width - fitted.extent.width) / 2, y: (bounds.height - fitted.extent.height) / 2)
        ).cropped(to: bounds)
        let result = image.clampedToExtent().applyingGaussianBlur(sigma: sigma / 4)
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: saturation])
            .applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: log2(light)])
        return renderer.createCGImage(result, from: bounds)
    }
}

extension Clip {
    // Indexing already picked representative frames. Grid tiles can load
    // independently of the video decoder while a recording is in progress.
    fileprivate func indexedThumbnail() -> CGImage? {
        let directory = url.appending(path: RecordingFile.frames.rawValue)
        guard let info = try? directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
              info.isDirectory == true, info.isSymbolicLink == false,
              let files = try? FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                       kCGImageSourceThumbnailMaxPixelSize: 560]
        for file in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) where file.pathExtension == "png" {
            guard let values = try? file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
                  values.isRegularFile == true, values.isSymbolicLink == false,
                  let source = CGImageSourceCreateWithURL(file as CFURL, nil),
                  let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            else { continue }
            return image
        }
        return nil
    }


    /// A deleted recording can be replaced at the same minute-based path.
    var pictureKey: String {
        guard let identity else { return url.path }
        return "\(url.path)@\(identity.folder)-\(identity.movie)-\(identity.movieBytes)"
    }
}

extension Desk {
    /// The still for a recording, asked for while drawing. Until it is ready there is none.
    private func still(_ clip: Clip, large: Bool) -> NSImage? {
        let key = clip.pictureKey + (large ? "@large" : "")
        if let image = pictures.object(forKey: key as NSString) { return image }
        guard clip.identity != nil, !failed.contains(key), pending.count < 4, pending.insert(key).inserted
        else { return nil }
        let start = ContinuousClock.now
        Task {
            defer {
                pending.remove(key)
                let elapsed = start.duration(to: .now)
                if elapsed > .seconds(1) {
                    Logger(subsystem: "dev.almanac.cysms", category: "library")
                        .notice("Slow thumbnail: \(String(describing: elapsed), privacy: .public)")
                }
            }
            do {
                let frame = try await Task.detached {
                    if !large, let image = clip.indexedThumbnail() { return image }
                    let source = AVAssetImageGenerator(asset: AVURLAsset(url: clip.movie))
                    source.maximumSize = large ? .init(width: 1480, height: 1480) : .init(width: 560, height: 560)
                    source.appliesPreferredTrackTransform = true
                    // The end of the longest line drawn shows what the recording is about.
                    let strokes = (try? Reader().read(clip.url).events.strokes) ?? []
                    let time = strokes.max { $0.points.count < $1.points.count }?.points.last?.time ?? 0
                    source.requestedTimeToleranceBefore = .init(seconds: 0.1, preferredTimescale: 600)
                    source.requestedTimeToleranceAfter = .init(seconds: 0.1, preferredTimescale: 600)
                    return try await source.image(
                        at: .init(seconds: min(time, max(0, clip.duration - 0.1)), preferredTimescale: 600)).image
                }.value
                store(NSImage(cgImage: frame, size: .zero), key)
            } catch {
                failed.insert(key)
                Logger(subsystem: "dev.almanac.cysms", category: "library").error("Thumbnail error code=\((error as NSError).code)")
            }
            needsDisplay = true
            owner.tray.content.needsDisplay = true
        }
        return nil
    }
    func store(_ image: NSImage, _ key: String) {
        pictures.totalCostLimit = 90_000_000
        pictures.setObject(image, forKey: key as NSString, cost: Int(image.size.width * image.size.height * 4))
    }
    func photo(_ clip: Clip, _ rect: CGRect) { photo(clip, rect, corner: Coast.corner) }
    func photo(_ clip: Clip, _ rect: CGRect, corner: CGFloat) {
        let small = still(clip, large: false)
        if let image = (rect.width > 300 ? still(clip, large: true) : nil) ?? small {
            Canvas.cover(image, rect, corner: corner)
        } else {
            Canvas.box(rect, corner, Paint.control)
            if failed.contains(clip.pictureKey) {
                Canvas.icon(
                    "exclamationmark.triangle", CGRect(x: rect.midX - 8, y: rect.midY - 8, width: 16, height: 16))
            }
        }
        Canvas.box(rect, corner, .clear, Paint.foreground.withAlphaComponent(0.1))
    }
    func haze(_ clip: Clip, _ kind: Haze) -> NSImage? {
        let key = clip.pictureKey + "@\(kind)"
        if let image = pictures.object(forKey: key as NSString) { return image }
        guard let still = still(clip, large: false)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
        else { return nil }
        if owner.fixture {
            guard let light = kind.render(still) else { return nil }
            store(NSImage(cgImage: light, size: .zero), key)
            return pictures.object(forKey: key as NSString)
        }
        guard pending.insert(key).inserted else { return nil }
        Task {
            let light = await Task.detached { kind.render(still) }.value
            if let light { store(NSImage(cgImage: light, size: .zero), key) }
            pending.remove(key)
            needsDisplay = true
        }
        return nil
    }
}
