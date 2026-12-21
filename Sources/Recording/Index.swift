import AVFoundation

struct Change {
    let time: Double
    let score: Int
    var reverted: Double?

    var moment: Moment {
        Moment(time: time, label: reverted == nil ? "screen change" : "brief change",
               priority: reverted == nil ? 5 : 2, offset: reverted.map { ($0 - time) / 2 } ?? 0)
    }

    // Sample the decoder's luma plane in place. A still screen may have no samples for seconds.
    private static func sample(_ image: CVPixelBuffer) throws -> [UInt8] {
        guard CVPixelBufferLockBaseAddress(image, .readOnly) == kCVReturnSuccess else { throw MediaError.decode }
        defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(image, 0) else { throw MediaError.decode }
        let stride = CVPixelBufferGetBytesPerRowOfPlane(image, 0)
        let width = CVPixelBufferGetWidthOfPlane(image, 0)
        let height = CVPixelBufferGetHeightOfPlane(image, 0)
        var pixels = [UInt8](repeating: 0, count: 120 * 68)
        for y in 0..<68 {
            let row = base.advanced(by: (2 * y + 1) * height / 136 * stride).assumingMemoryBound(to: UInt8.self)
            for x in 0..<120 { pixels[y * 120 + x] = row[(2 * x + 1) * width / 240] }
        }
        return pixels
    }

    private static func difference(_ a: [UInt8], _ b: [UInt8]) -> Int {
        var count = 0
        for i in a.indices where abs(Int(a[i]) - Int(b[i])) > 25 { count += 1 }
        return count
    }

    static func scan(_ movie: URL, range: ClosedRange<Double>, limit: Int = 14) async throws -> [Change] {
        let asset = AVURLAsset(url: movie)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw MediaError.decode }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        ])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        reader.timeRange = CMTimeRange(start: clock(max(0, range.lowerBound - 0.2)), end: clock(range.upperBound))
        guard reader.startReading() else { throw MediaError.decode }
        var previous: [UInt8]?
        var pending: (before: [UInt8], change: Change)?
        var peaks = [Change]()
        func keep(_ change: Change) {
            if let i = peaks.firstIndex(where: { abs($0.time - change.time) < 0.2 }) {
                if peaks[i].reverted != nil || (change.reverted == nil && peaks[i].score >= change.score) { return }
                peaks.remove(at: i)
            }
            peaks.append(change)
            peaks.sort {
                if ($0.reverted == nil) != ($1.reverted == nil) { return $0.reverted != nil }
                return $0.score > $1.score
            }
            if peaks.count > limit { peaks.removeLast() }
        }
        var nextCheck = ContinuousClock.now + .milliseconds(250)
        while let buffer = output.copyNextSampleBuffer() {
            if ContinuousClock.now >= nextCheck {
                guard FileManager.default.fileExists(atPath: movie.path) else { throw CocoaError(.fileNoSuchFile) }
                nextCheck = .now + .milliseconds(250)
            }
            try Task.checkCancellation()
            guard let image = buffer.imageBuffer else { throw MediaError.decode }
            let t = buffer.presentationTimeStamp.seconds
            let current = try sample(image)
            defer { previous = current }
            guard let previous, t >= range.lowerBound else { continue }
            let score = difference(previous, current)
            if var candidate = pending {
                if t - candidate.change.time > 0.6 {
                    pending = nil
                } else if difference(candidate.before, current) < candidate.change.score / 5 {
                    candidate.change.reverted = t
                    keep(candidate.change)
                    pending = nil
                    continue
                }
            }
            if score > current.count / 40 {
                let change = Change(time: t, score: score)
                keep(change)
                if pending == nil { pending = (previous, change) }
            }
        }
        guard reader.status == .completed else { throw MediaError.decode }
        return peaks
    }
}

public enum Index {
    public static func build(_ folder: URL) async throws {
        try await work.run(folder) {
            guard let identity = folderID(folder), !isComplete(folder) else { return }
            do {
                try Task.checkCancellation()
                let indexed = try await write(folder, identity: identity)
                // Word timings can finish while an agent is already inspecting the take.
                if try Reader().read(folder).transcript != indexed {
                    try Task.checkCancellation()
                    _ = try await write(folder, identity: identity)
                }
            } catch {
                if Task.isCancelled || folderID(folder) != identity { return }
                throw error
            }
        }
    }

    // A second recording in the same minute can reuse the name after a move.
    private static func folderID(_ folder: URL) -> ino_t? {
        var info = stat()
        return stat(folder.path, &info) == 0 ? info.st_ino : nil
    }

    private static func write(_ folder: URL, identity: ino_t) async throws -> Transcript {
        func checkFolder() throws {
            try Task.checkCancellation()
            guard folderID(folder) == identity else { throw CancellationError() }
        }
        let media = try Inspection(folder)
        let take = media.take
        let duration = take.manifest.duration
        let peaks = try await Change.scan(media.movie, range: 0...duration)
        let changes = peaks.map(\.moment).sorted { $0.time < $1.time }
        var candidates = take.timeline.filter { $0.priority < 10 } + peaks.map(\.moment)
        for peak in peaks {
            if let end = peak.reverted {
                candidates.append(Moment(time: peak.time - 0.09, label: "before brief change", priority: 4))
                candidates.append(Moment(time: end + 0.14, label: "after brief change", priority: 4))
            }
        }
        let last = max(0, duration - 0.001)
        var frames = [Moment(time: 0, label: "start")]
        if last >= 0.001 { frames.append(Moment(time: last, label: "end")) }
        for event in candidates.sorted(by: { $0.priority < $1.priority }) {
            let t = min(last, max(0, event.time + event.offset))
            let spacing = event.label == "brief change" || event.priority == 1 ? 0.01 : 0.2
            if frames.contains(where: { abs($0.time - t) < spacing }) { continue }
            let label = event.label == "drawing ended" ? "completed drawing" :
                event.label == "click" ? "after click" : event.label
            frames.append(Moment(time: t, label: label, point: event.point))
            if frames.count == (duration < 65 ? 8 : 12) { break }
        }
        frames.sort { $0.time < $1.time }
        try checkFolder()
        try media.directory(.frames)
        let generator = media.generator()
        for frame in frames {
            try checkFolder()
            let image = try await media.render(generator, at: frame.time, point: frame.point, native: true)
            try checkFolder()
            try savePNG(image, to: folder.appending(path: frame.path))
        }
        try checkFolder()
        try take.writeText(in: folder)
        try take.readme(frames: frames, changes: changes).write(to: folder.appending(path: RecordingFile.readme.rawValue),
                                                             atomically: true, encoding: .utf8)
        return take.transcript
    }
}
