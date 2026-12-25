import AppKit
import AVFoundation
import CoreImage
import Recording
import Synchronization

/// The preview and export use the same phrases and time boundaries. Only the derivative
/// goes in the recording's cache, so deleting the recording deletes it too.
enum SharedVideo {
    struct Cue: Sendable, Equatable {
        let start, end: Double
        let text: String
        struct Highlight: Equatable, Sendable {
            let start: Double
            let offset: Int
        }
        var highlights: [Highlight] = []

        func spokenLength(at time: Double) -> Int {
            highlights.first { $0.start > time }?.offset ?? text.utf16.count
        }

        // Only change ink as speech advances. The line never reflows.
        func styled(spoken: Int, size: CGFloat) -> NSAttributedString {
            let line = NSMutableAttributedString(string: text, attributes: [
                .font: NSFont.systemFont(ofSize: size, weight: .semibold),
                .foregroundColor: NSColor.white, .kern: -size * 0.016
            ])
            if spoken < line.length {
                line.addAttribute(.foregroundColor, value: NSColor(white: 0.68, alpha: 1),
                                  range: NSRange(location: spoken, length: line.length - spoken))
            }
            return line
        }
    }

    static func cues(folder: URL) throws -> [Cue] {
        let (words, duration) = try Reader().captionWords(folder)
        var result = [Cue]()
        var first = 0
        for (i, word) in words.enumerated() {
            let next = i + 1 < words.count ? words[i + 1] : nil
            let phrase = words[first...i].map(\.text).joined(separator: " ")
            if let next, next.start - word.end < 0.65, next.start - words[first].start < 3.5,
               phrase.count + next.text.count < 40, word.text.last.map({ ".?!。？！".contains($0) }) != true {
                continue
            }
            // Let the eye find the line before the first word lights up.
            // Adjacent phrases still hand off at the spoken boundary.
            let group = words[first...i]
            let timed = !group.contains(where: { $0.interpolated == true })
            let lead = timed ? 0.32 : 0
            let start = max(result.last?.end ?? 0, words[first].start - lead)
            let end = min(duration, next?.start ?? duration, max(words[first].start + 0.7, word.end + 0.4))
            if start < end {
                var cue = Cue(start: start, end: end, text: phrase)
                if timed {
                    var offset = 0
                    for part in group {
                        cue.highlights.append(.init(start: part.start, offset: offset))
                        offset += part.text.utf16.count + 1
                    }
                }
                result.append(cue)
            }
            first = i + 1
        }
        return result
    }

    static func prepare(folder: URL, subtitles: Bool) async throws -> URL {
        try Task.checkCancellation()
        let movie = folder.appending(path: RecordingFile.movie.rawValue)
        let info = try movie.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey, .fileSizeKey])
        guard info.isRegularFile == true, info.isSymbolicLink == false else { throw CocoaError(.fileReadNoPermission) }
        guard subtitles else { return movie }
        let phrases = try cues(folder: folder)
        guard !phrases.isEmpty else { return movie }
        let key = "subtitles-v3 \(info.contentModificationDate?.timeIntervalSince1970 ?? 0) \(info.fileSize ?? 0) " +
            phrases.map { "\($0.start) \($0.end) \($0.text) \($0.highlights)" }.joined(separator: "\n")
        let output = try Library.cache(folder, key: key, ext: "mp4")
        if available(output) { return output }

        // A concurrent share can finish first. Never let another reader open a partial export.
        let staging = try Library.cache(folder, key: UUID().uuidString, ext: "mp4")
        defer { try? FileManager.default.removeItem(at: staging) }
        let asset = AVURLAsset(url: movie)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality)
        else { throw CocoaError(.fileWriteUnknown) }
        let renderer = Renderer(phrases)
        session.videoComposition = try await AVVideoComposition.videoComposition(
            with: asset, applyingCIFiltersWithHandler: { request in
                do {
                    let frame = try renderer.frame(request.sourceImage, at: request.compositionTime.seconds)
                    request.finish(with: frame, context: nil)
                } catch { request.finish(with: error) }
            })
        try Task.checkCancellation()
        try await session.export(to: staging, as: .mp4)
        try Task.checkCancellation()
        do { try FileManager.default.moveItem(at: staging, to: output) }
        catch CocoaError.fileWriteFileExists where available(output) {}
        return output
    }

    private static func available(_ url: URL) -> Bool {
        guard let info = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]) else { return false }
        return info.isRegularFile == true && info.isSymbolicLink == false && (info.fileSize ?? 0) > 0
    }

    private final class Renderer: Sendable {
        let phrases: [Cue]
        // AVFoundation may request frames out of order. Keep just the most recent raster.
        let last = Mutex<(Int, Int, CGImage)?>(nil)

        init(_ phrases: [Cue]) { self.phrases = phrases }

        func frame(_ source: CIImage, at time: Double) throws -> CIImage {
            var lower = 0, upper = phrases.count
            while lower < upper {
                let mid = (lower + upper) / 2
                if phrases[mid].end <= time { lower = mid + 1 } else { upper = mid }
            }
            guard lower < phrases.count, phrases[lower].start <= time else { return source }
            let spoken = phrases[lower].spokenLength(at: time)
            let image = try last.withLock { cached in
                if let cached, cached.0 == lower, cached.1 == spoken { return cached.2 }
                let image = try raster(phrases[lower], spoken: spoken, in: source.extent)
                cached = (lower, spoken, image)
                return image
            }
            let frame = source.extent
            let overlay = CIImage(cgImage: image).transformed(by: CGAffineTransform(
                translationX: round(frame.midX - CGFloat(image.width) / 2), y: round(frame.minY + frame.height * 0.09)))
            return overlay.composited(over: source).cropped(to: source.extent)
        }

        private func raster(_ cue: Cue, spoken: Int, in frame: CGRect) throws -> CGImage {
            let size = min(frame.width / 32, frame.height / 23)
            let font = NSFont.systemFont(ofSize: size, weight: .semibold)
            let line = CTLineCreateWithAttributedString(cue.styled(spoken: spoken, size: size))
            let width = CTLineGetTypographicBounds(line, nil, nil, nil)
            let scale = min(1, frame.width * 0.88 / (width + size * 1.4))
            let box = CGRect(x: 0, y: 0, width: ceil((width + size * 1.4) * scale), height: ceil(size * 1.62 * scale))
            guard let context = CGContext(data: nil, width: Int(box.width), height: Int(box.height),
                                          bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { throw CocoaError(.fileWriteUnknown) }
            let radius = box.height / 4
            context.addPath(CGPath(roundedRect: box, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.setFillColor(CGColor(gray: 0.085, alpha: 1))
            context.fillPath()
            context.scaleBy(x: scale, y: scale)
            context.textPosition = CGPoint(x: size * 0.7, y: (size * 1.62 - font.ascender - font.descender) / 2)
            CTLineDraw(line, context)
            guard let image = context.makeImage() else { throw CocoaError(.fileWriteUnknown) }
            return image
        }
    }
}
