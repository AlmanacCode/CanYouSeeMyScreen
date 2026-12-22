import AVFoundation

struct Change {
    let time: Double
    let score: Int
    var reverted: Double?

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
    /// Paths are derived from moment times. Never accept arbitrary filenames
    /// from the disk index as permission to delete a file.
    package static func framePaths(_ folder: URL) throws -> Set<String> {
        let index = folder.appending(path: RecordingFile.index.rawValue)
        let info = try index.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard info.isRegularFile == true, info.isSymbolicLink == false else { throw MediaError.write }
        return Set(try IndexState.read(folder).rows.filter(\.hasFrame).map(\.path))
    }

    public static func build(_ folder: URL) async throws {
        guard let identity = folderID(folder) else { return }
        // A waiter can join a finished task just as new timings reach disk.
        // Check again outside the registry, even when we only joined a writer.
        for _ in 0..<3 {
            try Task.checkCancellation()
            let finished = try await work.run(folder) {
                guard folderID(folder) == identity, !isComplete(folder) else { return }
                do {
                    try Task.checkCancellation()
                    try Library.migrate(folder)
                    // The CLI and app can both be asked to repair the same take.
                    let path = folder.appending(path: RecordingFile.data.rawValue).path
                    let fd = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
                    guard fd >= 0 else { throw MediaError.write }
                    defer { close(fd) }
                    while flock(fd, LOCK_EX | LOCK_NB) != 0 {
                        guard errno == EWOULDBLOCK else { throw MediaError.write }
                        try await Task.sleep(for: .milliseconds(50))
                    }
                    if !isComplete(folder) { try await write(folder, identity: identity) }
                } catch {
                    if Task.isCancelled || folderID(folder) != identity { return }
                    throw error
                }
            }
            guard finished, folderID(folder) == identity else { return }
            try Task.checkCancellation()
            if isComplete(folder) { return }
        }
        throw MediaError.write
    }

    // A second recording in the same minute can reuse the name after a move.
    private static func folderID(_ folder: URL) -> ino_t? {
        var info = stat()
        return stat(folder.path, &info) == 0 ? info.st_ino : nil
    }

    private static func write(_ folder: URL, identity: ino_t) async throws {
        func checkFolder() throws {
            try Task.checkCancellation()
            guard folderID(folder) == identity else { throw CancellationError() }
        }
        try checkFolder()
        let source = try IndexState.fingerprint(folder)
        let media = try Inspection(folder)
        let brief = Brief(media.take)
        // Quiet intervals need pixel evidence. Skip a full decode only when
        // every interval already has a timed action or nearby speech.
        let certain = brief.select([])
        let filled = !brief.scanClicks && certain.count >= Brief.budget(media.duration) &&
            certain.allSatisfy {
                ["drew", "clicked", "pointed"].contains($0.action) ||
                    (!brief.estimated && !brief.caption(at: $0.time).isEmpty)
            }
        let changes = filled ? [] : try await Change.scan(media.movie, range: 0...media.duration)
        let frames = filled ? certain : brief.select(changes)
        let rows = brief.moments(frames)
        try checkFolder()
        try media.directory(.frames)
        let generator = media.generator()
        for (i, frame) in rows.enumerated() where frame.hasFrame {
            try checkFolder()
            let image = try await media.render(generator, at: frame.time, number: i + 1,
                                                caption: brief.caption(at: frame.time), point: frame.point)
            try checkFolder()
            try saveImage(image, to: folder.appending(path: frame.path))
        }
        try checkFolder()
        guard try IndexState.fingerprint(folder) == source else { return }
        try brief.readme(frames).write(to: folder.appending(path: RecordingFile.readme.rawValue),
                                       atomically: true, encoding: .utf8)
        // Numeric names alone do not prove we created a file. Only remove
        // obsolete frames identified by our previous successful publication.
        let retained = Set(frames.map(\.path))
        if let previous = try? framePaths(folder) {
            for path in previous.subtracting(retained) {
                let url = folder.appending(path: path)
                guard FileManager.default.fileExists(atPath: url.path),
                      try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { continue }
                try checkFolder()
                try FileManager.default.removeItem(at: url)
            }
        }
        try checkFolder()
        let state = IndexState(source: source, rows: rows, selectionVersion: 3)
        try JSONEncoder().encode(state).write(to: folder.appending(path: RecordingFile.index.rawValue), options: .atomic)
    }
}
