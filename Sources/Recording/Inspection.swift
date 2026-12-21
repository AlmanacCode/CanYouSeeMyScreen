import AVFoundation
import CoreText
import CryptoKit
import ImageIO

public enum MediaError: String, Error {
    case decode = "Choose another time or check that the movie plays."
    case write = "Check free space and folder permissions before saving media."
    case target = "Choose a time inside the recording or an event from the timeline."
    case crop = "Choose a box inside the video in native pixels."
    case pointer = "Choose a time with a pointer or omit --focus."
    case audio = "Choose a recording with an audio track."
    case range = "Choose a start and a later end inside the recording."
    case peaks = "Choose between one and five motion changes."
    case layout = "Choose between one and sixteen panels."
}

func clock(_ seconds: Double) -> CMTime {
    CMTime(seconds: seconds, preferredTimescale: 1_000_000)
}

func savePNG(_ image: CGImage, to url: URL) throws {
    let data = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil) else {
        throw MediaError.write
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { throw MediaError.write }
    try (data as Data).write(to: url, options: .atomic)
}

private func canvas(_ width: Int, _ height: Int) throws -> CGContext {
    guard let color = CGColorSpace(name: CGColorSpace.sRGB),
          let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: color, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else { throw MediaError.write }
    return context
}

extension Point {
    func location(in size: CGSize) -> CGPoint? {
        guard width > 0, height > 0 else { return nil }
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

    /// Probe the movie independently of the sidecars, including a real decode.
    public static func movieReady(in folder: URL) async -> Bool {
        let movie = folder.appending(path: RecordingFile.movie.rawValue)
        let asset = AVURLAsset(url: movie)
        do {
            guard try await asset.load(.isPlayable),
                  try await asset.load(.duration).seconds > 0 else { return false }
            let generator = AVAssetImageGenerator(asset: asset)
            generator.maximumSize = CGSize(width: 64, height: 64)
            _ = try await generator.image(at: .zero)
            return true
        } catch { return false }
    }

    public func show() throws -> String {
        do { return try String(contentsOf: folder.appending(path: RecordingFile.readme.rawValue), encoding: .utf8) }
        catch CocoaError.fileReadNoSuchFile { return take.readme().replacingOccurrences(of: "· indexing", with: "· no index") }
    }

    func directory(_ name: RecordingFile) throws {
        let path = folder.appending(path: name.rawValue)
        do { try FileManager.default.createDirectory(at: path, withIntermediateDirectories: false) }
        catch CocoaError.fileWriteFileExists {
            let values = try path.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values.isDirectory == true, values.isSymbolicLink != true else { throw MediaError.write }
        }
    }

    private func cache(_ key: String, ext: String = "png") throws -> URL {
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

    private func pointer(_ time: Double) -> Point? {
        take.events.pointer.last { $0.time <= time }
    }

    func focus(at point: Point?) throws -> CGRect {
        guard let center = point?.location(in: size) else { throw MediaError.pointer }
        let width = min(880, size.width)
        let height = min(550, size.height)
        return CGRect(x: min(size.width - width, max(0, floor(center.x - width / 2))),
                      y: min(size.height - height, max(0, floor(center.y - height / 2))),
                      width: width, height: height)
    }

    func render(_ generator: AVAssetImageGenerator, at time: Double, point: Point? = nil,
                box: CGRect? = nil, clean: Bool = false, native: Bool = false) async throws -> CGImage {
        let frame = try await generator.image(at: clock(time)).image
        let bounds = CGRect(x: 0, y: 0, width: frame.width, height: frame.height)
        let rect = box ?? bounds
        guard bounds.contains(rect), !rect.isEmpty, let image = frame.cropping(to: rect) else { throw MediaError.crop }
        let marker = clean ? nil : (point ?? pointer(time))?.location(in: bounds.size)
        let ratio = native || box != nil ? 1 : min(1, 1920 / max(rect.width, rect.height))
        if ratio == 1 && marker == nil { return image }
        let context = try canvas(max(1, Int((rect.width * ratio).rounded())), max(1, Int((rect.height * ratio).rounded())))
        context.scaleBy(x: CGFloat(context.width) / rect.width, y: CGFloat(context.height) / rect.height)
        context.draw(image, in: CGRect(origin: .zero, size: rect.size))
        if let marker, rect.contains(marker) {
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

    private func resolve(_ target: String, rows: [Moment]) throws -> Double {
        if let row = rows.first(where: { !$0.id.isEmpty && $0.id == target }) {
            return min(max(0, duration - 0.001), row.time + row.offset)
        }
        guard let t = Double(target), t >= 0, t <= duration else { throw MediaError.target }
        return min(t, max(0, duration - 0.001))
    }

    public func frames(_ targets: [String], box: CGRect?, focus: Bool, clean: Bool, compare: Bool) async throws -> [URL] {
        guard !targets.isEmpty, !compare || targets.count >= 2 else { throw MediaError.target }
        if let box, box.isEmpty || !CGRect(origin: .zero, size: size).contains(box) { throw MediaError.crop }
        let rows = take.timeline
        let times = try targets.map { try resolve($0, rows: rows) }
        let points = zip(targets, times).map { target, time in
            rows.first(where: { $0.id == target })?.point ?? pointer(time)
        }
        let common = focus && compare ? try self.focus(at: points.last ?? nil) : box
        if compare {
            return [try await sheet(times, columns: 1, box: common, clean: clean, points: points)]
        }
        let generator = generator()
        var urls = [URL]()
        for (i, t) in times.enumerated() {
            let rect = focus ? try self.focus(at: points[i]) : box
            let url = try cache("frame \(targets[i]) \(t) \(String(describing: rect)) \(clean)")
            if !FileManager.default.fileExists(atPath: url.path) {
                let image = try await render(generator, at: t, point: points[i], box: rect, clean: clean)
                try savePNG(image, to: url)
            }
            urls.append(url)
        }
        return urls
    }

    private func sheet(_ times: [Double], columns: Int, box: CGRect? = nil, clean: Bool = false,
                       points: [Point?] = [], destination: URL? = nil) async throws -> URL {
        guard (1...16).contains(times.count), (1...times.count).contains(columns) else { throw MediaError.layout }
        let url = try destination ?? cache("sheet \(times) \(columns) \(String(describing: box)) \(clean) \(points)")
        if FileManager.default.fileExists(atPath: url.path) { return url }
        let rows = (times.count + columns - 1) / columns
        let source = box?.size ?? size
        let ratio = min(1, CGFloat(1920 / columns) / source.width, CGFloat(1920 / rows - 22) / source.height)
        let w = max(1, Int(source.width * ratio))
        let h = max(1, Int(source.height * ratio))
        let context = try canvas(w * columns, (h + 22) * rows)
        let generator = generator()
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Menlo" as CFString, 13, nil),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1)
        ]
        for (i, time) in times.enumerated() {
            let image = try await render(generator, at: time, point: points.isEmpty ? nil : points[i],
                                         box: box, clean: clean, native: true)
            let x = i % columns * w
            let y = (rows - 1 - i / columns) * (h + 22)
            context.draw(image, in: CGRect(x: x, y: y + 22, width: w, height: h))
            context.textPosition = CGPoint(x: x + 4, y: y + 5)
            let label = NSAttributedString(string: seconds(time) + "s", attributes: attributes)
            CTLineDraw(CTLineCreateWithAttributedString(label), context)
        }
        guard let result = context.makeImage() else { throw MediaError.write }
        try savePNG(result, to: url)
        return url
    }

    public func grid(_ range: ClosedRange<Double>, columns: Int, rows: Int) async throws -> URL {
        guard (1...16).contains(rows), (1...16).contains(columns), rows * columns <= 16 else { throw MediaError.layout }
        let step = (range.upperBound - range.lowerBound) / Double(max(1, rows * columns - 1))
        let times = (0..<(rows * columns)).map { min(max(0, duration - 0.001), range.lowerBound + step * Double($0)) }
        return try await sheet(times, columns: columns)
    }

    public func motion(_ range: ClosedRange<Double>, top: Int, strip: Bool) async throws -> String {
        guard (1...5).contains(top) else { throw MediaError.peaks }
        let cached = try cache("motion \(range) \(top)")
        if strip && FileManager.default.fileExists(atPath: cached.path) { return cached.path }
        let peaks = try await Change.scan(movie, range: range, limit: top)
        if !strip {
            return peaks.isEmpty ? "No large changes detected." : peaks.map {
                seconds($0.time) + "s · " + $0.moment.label
            }.joined(separator: "\n")
        }
        var times = [Double]()
        for peak in peaks {
            let t = peak.time
            times += [t - 0.08, t + peak.moment.offset, (peak.reverted ?? t) + 0.2]
        }
        if times.isEmpty { times = [range.lowerBound, (range.lowerBound + range.upperBound) / 2, range.upperBound] }
        times = times.map { max(range.lowerBound, min($0, range.upperBound, max(0, duration - 0.001))) }
        return try await sheet(times, columns: 3, destination: cached).path
    }

    public func clip(_ range: ClosedRange<Double>, audio: Bool) async throws -> URL {
        let ext = audio ? "m4a" : "mp4"
        let url = try cache("clip \(range)", ext: ext)
        if FileManager.default.fileExists(atPath: url.path) { return url }
        let asset = AVURLAsset(url: movie)
        if audio, try await asset.loadTracks(withMediaType: .audio).isEmpty { throw MediaError.audio }
        let preset = audio ? AVAssetExportPresetAppleM4A : AVAssetExportPresetHighestQuality
        guard let export = AVAssetExportSession(asset: asset, presetName: preset) else { throw MediaError.write }
        export.timeRange = CMTimeRange(start: clock(range.lowerBound), end: clock(range.upperBound))
        let temp = url.deletingLastPathComponent().appending(path: "\(UUID()).\(ext)")
        defer { try? FileManager.default.removeItem(at: temp) }
        try await export.export(to: temp, as: audio ? .m4a : .mp4)
        do { try FileManager.default.moveItem(at: temp, to: url) }
        catch CocoaError.fileWriteFileExists { return url }
        return url
    }
}
