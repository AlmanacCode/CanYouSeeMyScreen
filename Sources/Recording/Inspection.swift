import AVFoundation
import CoreText
import CryptoKit
import ImageIO

public enum MediaError: String, Error {
    case decode = "Choose another time or check that the movie plays."
    case write = "Check free space and folder permissions before saving media."
    case target = "Choose a time inside the recording or an event from the timeline."
    case crop = "Choose a box inside the video in native pixels."
    case pointer = "Choose a time with a pointer or omit pointer."
    case audio = "Choose a recording with an audio track."
    case range = "Choose a start and a later end inside the recording."
}

func clock(_ seconds: Double) -> CMTime {
    CMTime(seconds: seconds, preferredTimescale: 1_000_000)
}

func saveImage(_ image: CGImage, to url: URL) throws {
    let data = NSMutableData()
    let sheet = url.pathExtension == "jpg"
    let type = sheet ? "public.jpeg" : "public.png"
    guard let destination = CGImageDestinationCreateWithData(data, type as CFString, 1, nil) else {
        throw MediaError.write
    }
    let quality = [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary
    CGImageDestinationAddImage(destination, image, sheet ? quality : nil)
    guard CGImageDestinationFinalize(destination) else { throw MediaError.write }
    try (data as Data).write(to: url, options: .atomic)
}

func canvas(_ width: Int, _ height: Int) throws -> CGContext {
    guard let color = CGColorSpace(name: CGColorSpace.sRGB),
          let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: color, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else { throw MediaError.write }
    return context
}

extension Point {
    public func location(in size: CGSize) -> CGPoint? {
        guard width > 0, height > 0, x >= 0, x < width, y >= 0, y < height else { return nil }
        let scale = min(size.width / width, size.height / height)
        let location = CGPoint(x: size.width / 2 + (x - width / 2) * scale,
                               y: size.height / 2 + (y - height / 2) * scale)
        return CGRect(origin: .zero, size: size).contains(location) ? location : nil
    }
}

public struct Inspection: Sendable {
    public let take: Recording
    let folder: URL
    var movie: URL { folder.appending(path: RecordingFile.movie.rawValue) }
    var size: CGSize { CGSize(width: take.manifest.width, height: take.manifest.height) }
    public var duration: Double { take.manifest.duration }

    public init(_ folder: URL) throws {
        self.folder = folder
        take = try Reader().read(folder)
        guard take.manifest.duration > 0, take.manifest.width > 0, take.manifest.height > 0 else {
            throw MediaError.decode
        }
    }

    public static func show(_ folder: URL) throws -> String {
        try String(contentsOf: folder.appending(path: RecordingFile.readme.rawValue), encoding: .utf8)
    }

    func directory(_ name: RecordingFile) throws {
        let path = folder.appending(path: name.rawValue)
        do { try FileManager.default.createDirectory(at: path, withIntermediateDirectories: false) }
        catch CocoaError.fileWriteFileExists {
            let values = try path.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values.isDirectory == true, values.isSymbolicLink != true else { throw MediaError.write }
        }
    }

    func cache(_ key: String, ext: String = "png") throws -> URL {
        try directory(.cache)
        let hash = SHA256.hash(data: Data(key.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
        return folder.appending(path: RecordingFile.cache.rawValue).appending(path: "\(hash).\(ext)")
    }

    func generator() -> AVAssetImageGenerator {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: movie))
        generator.requestedTimeToleranceAfter = .zero
        generator.requestedTimeToleranceBefore = .zero
        generator.appliesPreferredTrackTransform = true
        return generator
    }

    /// Accept the endpoint as printed by the millisecond-precision brief.
    public func resolveTime(_ time: Double) -> Double {
        if time == Double(seconds(duration)) { return duration }
        // A printed millisecond can precede the actual mouse-down by half a
        // millisecond. Resolve the label back to the recorded event.
        if let hit = take.events.clicks.first(where: {
            $0.down && abs($0.point.time - time) <= 0.0005 && time == Double(seconds($0.point.time))
        }) { return hit.point.time }
        return time
    }

    func pointer(_ time: Double) -> Point? {
        let moved = take.events.pointer.last { $0.time <= time }
        guard let click = take.events.clicks.last(where: { $0.point.time <= time }) else { return moved }
        if let moved, moved.time > click.point.time { return moved }
        return click.point
    }

    func focus(at point: Point?) throws -> CGRect {
        guard let center = point?.location(in: size) else { throw MediaError.pointer }
        let width = min(880, size.width)
        let height = min(550, size.height)
        return CGRect(x: min(size.width - width, max(0, floor(center.x - width / 2))),
                      y: min(size.height - height, max(0, floor(center.y - height / 2))),
                      width: width, height: height)
    }

    private static func captionSize(_ width: Int) -> CGFloat { max(22, CGFloat(width) / 48) }

    func render(_ generator: AVAssetImageGenerator, at time: Double, number: Int, caption: String,
                point: Point? = nil, box: CGRect? = nil, plain: Bool = false) async throws -> CGImage {
        let frame = try await generator.image(at: clock(time)).image
        let bounds = CGRect(x: 0, y: 0, width: frame.width, height: frame.height)
        let rect = box ?? bounds
        guard bounds.contains(rect), !rect.isEmpty, let image = frame.cropping(to: rect) else { throw MediaError.crop }
        if plain { return image }

        let subtitles = take.manifest.subtitles != false
        let width = subtitles ? max(image.width, 640) : image.width
        let font = CTFontCreateWithName("HelveticaNeue-Medium" as CFString, Self.captionSize(width), nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1)
        ]
        let label = "#\(number)  ·  \(seconds(time))s   " + caption
        let setter = CTFramesetterCreateWithAttributedString(NSAttributedString(string: label, attributes: attributes))
        let limit = CGSize(width: width - 32, height: 10000)
        let range = CFRange(location: 0, length: 0)
        let fit = CTFramesetterSuggestFrameSizeWithConstraints(setter, range, nil, limit, nil)
        let strip = subtitles ? Int(ceil(fit.height)) + 30 : 0
        let context = try canvas(width, image.height + strip)
        context.setFillColor(gray: 0.08, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: context.height))
        if subtitles {
            let text = CGRect(x: 16, y: 12, width: width - 32, height: strip - 24)
            CTFrameDraw(CTFramesetterCreateFrame(setter, range, CGPath(rect: text, transform: nil), nil), context)
        }
        context.translateBy(x: 0, y: CGFloat(strip))
        let picture = CGRect(origin: .zero, size: rect.size)
        context.clip(to: picture)
        context.draw(image, in: picture)
        if let marker = (point ?? pointer(time))?.location(in: bounds.size), rect.contains(marker) {
            let ring = CGRect(x: marker.x - rect.minX - 16, y: rect.maxY - marker.y - 16, width: 32, height: 32)
            context.setStrokeColor(gray: 0, alpha: 1)
            context.setLineWidth(5)
            context.strokeEllipse(in: ring)
            context.setStrokeColor(gray: 1, alpha: 1)
            context.setLineWidth(3)
            context.strokeEllipse(in: ring)
        }
        guard let result = context.makeImage() else { throw MediaError.write }
        return result
    }

    public func frames(_ times: [Double], box: CGRect? = nil, focus: Bool = false, plain: Bool = false) async throws -> [URL] {
        let state = try IndexState.read(folder)
        let brief = Brief(take)
        let generator = generator()
        var urls = [URL]()
        for time in times {
            guard time >= 0, time <= duration else { throw MediaError.target }
            let t = min(time, max(0, duration - 0.001))
            guard let i = state.rows.indices.min(by: { abs(state.rows[$0].time - t) < abs(state.rows[$1].time - t) })
            else { throw MediaError.target }
            let row = state.rows[i]
            let exact = row.hasFrame && abs(t - row.time) < 0.0005
            if exact && !focus && box == nil && !plain {
                urls.append(folder.appending(path: row.path))
                continue
            }
            let point = focus ? pointer(t) : (exact ? row.point ?? pointer(t) : pointer(t))
            let rect = focus ? try self.focus(at: point) : box
            let url = try cache("caption \(state.source.base64EncodedString()) \(t) \(String(describing: rect)) \(plain)")
            if !FileManager.default.fileExists(atPath: url.path) {
                let image = try await render(generator, at: t, number: i + 1, caption: brief.caption(at: t),
                                             point: point, box: rect, plain: plain)
                try saveImage(image, to: url)
            }
            urls.append(url)
        }
        return urls
    }

    public func moment(_ number: Int) throws -> Double {
        let rows = try IndexState.read(folder).rows
        guard number > 0, number <= rows.count else { throw MediaError.target }
        return min(rows[number - 1].time, duration)
    }

    /// Include motion on both sides of the request even if the brief omitted it.
    public func context(at time: Double) throws -> (summary: String, times: [Double]) {
        guard time.isFinite, time >= 0, time <= duration else { throw MediaError.target }
        let window = max(0, time - 2)...min(duration, time + 2)
        let brief = Brief(take)
        let speech = brief.words.filter { $0.end >= window.lowerBound && $0.start <= window.upperBound }
        let strokes = take.events.strokes.compactMap { stroke -> ClosedRange<Double>? in
            guard let first = stroke.points.first, let last = stroke.points.last,
                  first.time <= last.time else { return nil }
            let span = first.time...last.time
            return span.overlaps(window) ? span.clamped(to: window) : nil
        }
        let nearest = strokes.min {
            max($0.lowerBound - time, time - $0.upperBound, 0) <
            max($1.lowerBound - time, time - $1.upperBound, 0)
        }
        var times = [window.lowerBound, time, window.upperBound]
        if let span = nearest {
            times += [span.lowerBound, (span.lowerBound + span.upperBound) / 2, span.upperBound]
        } else {
            times += [(window.lowerBound + time) / 2, (time + window.upperBound) / 2]
        }
        let clicks = take.events.clicks.filter { $0.down && window.contains($0.point.time) }
        // At most 60 frames per second. Tiny strokes can otherwise request
        // the same frame three times and crowd out the surrounding movement.
        var ordered = [time]
        for candidate in times where ordered.allSatisfy({ abs($0 - candidate) >= 1.0 / 60 }) {
            ordered.append(candidate)
        }
        ordered.sort()
        let samples = take.events.pointer.filter { window.contains($0.time) }
        let invalid = samples.filter { $0.location(in: size) == nil }.count
        var lines = ["Drawings: \(strokes.count) · Clicks: \(clicks.count)"]
        let displays = samples.reduce(into: [UInt32]()) { ids, sample in
            if ids.last != sample.display { ids.append(sample.display) }
        }
        if !samples.isEmpty {
            let route = displays.prefix(8).map(String.init).joined(separator: " → ")
            lines.append("Pointer samples: \(samples.count) · Displays: " + route + (displays.count > 8 ? " …" : ""))
        }
        if invalid > 0 { lines.append("Pointer outside video bounds in \(invalid) samples. Verify against the movie.") }
        if !speech.isEmpty {
            lines.append((brief.estimated ? "Approximate speech timing: " : "Speech: ") +
                         speech.map(\.text).joined(separator: " "))
        }
        lines.append("Frames (seconds): " + ordered.map(seconds).joined(separator: ", "))
        return (lines.joined(separator: "\n"), ordered)
    }

    public func matches(_ phrase: String) -> [Double] {
        func tokens(_ string: String) -> [String] {
            string.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        }
        let needle = tokens(phrase)
        let words = Brief(take).words.flatMap { word in tokens(word.text).map { ($0, word.start) } }
        guard !needle.isEmpty, needle.count <= words.count else { return [] }
        return (0...(words.count - needle.count)).compactMap { start in
            needle.indices.allSatisfy { words[start + $0].0 == needle[$0] } ? words[start].1 : nil
        }
    }

    public func clip(_ range: ClosedRange<Double>) async throws -> URL {
        let ext = "mp4"
        let url = try cache("clip \(range)", ext: ext)
        if FileManager.default.fileExists(atPath: url.path) { return url }
        let asset = AVURLAsset(url: movie)
        let preset = AVAssetExportPresetHighestQuality
        guard let export = AVAssetExportSession(asset: asset, presetName: preset) else { throw MediaError.write }
        export.timeRange = CMTimeRange(start: clock(range.lowerBound), end: clock(range.upperBound))
        let temp = url.deletingLastPathComponent().appending(path: "\(UUID()).\(ext)")
        defer { try? FileManager.default.removeItem(at: temp) }
        try await export.export(to: temp, as: .mp4)
        do { try FileManager.default.moveItem(at: temp, to: url) }
        catch CocoaError.fileWriteFileExists { return url }
        return url
    }
}
