import Accelerate
import AVFoundation

/// The movie, with every time counted from its start.
struct Footage: Sendable {
    /// The recording with its event and word times on the movie's clock.
    let take: Recording
    let duration: Double
    /// Seconds of sound in the movie, or nil without a sound track.
    let audio: Double?
    /// What is wrong with the movie, in one line.
    let warning: String?
    private let folder: URL
    private let sound: AVURLAsset
    /// The same movie, or its repaired copy.
    private let pictures: AVURLAsset
    private let end: Double

    var movie: URL { folder.appending(path: RecordingFile.movie.rawValue) }
    var size: CGSize { CGSize(width: take.manifest.width, height: take.manifest.height) }

    init(_ folder: URL, take: Recording) async throws {
        self.folder = folder
        let movie = folder.appending(path: RecordingFile.movie.rawValue)
        let asset = AVURLAsset(url: movie)
        sound = asset
        guard let video = try? await asset.loadTracks(withMediaType: .video).first,
              let shown = try await Self.length(video) else {
            throw SeeError("\(movie.path) is missing or does not play. The words are in README.md beside it.")
        }
        var heard: (length: Double, end: Double)?
        if let track = try await asset.loadTracks(withMediaType: .audio).first { heard = try await Self.length(track) }
        let claimed = take.manifest.duration
        let disagree = heard.map { abs(shown.length - $0.length) > max(2, 0.25 * max(shown.length, $0.length)) } ?? false

        // A microphone that stopped early leaves a short sound track and a sound movie clock.
        if disagree, take.manifest.audioEndedAt == nil, let heard,
           let hidden = try await Self.hidden(video), hidden.start > max(heard.length, hidden.length) {
            audio = heard.length
            duration = heard.length
            end = hidden.length
            pictures = AVURLAsset(url: try await Self.repaired(video, of: asset, from: hidden.start, in: folder))
            self.take = take.rebased(to: hidden.start, duration: heard.length)
            warning = String(format: "NOTE: The movie says it is %.1fs long but holds %.1fs of sound. ", shown.length, heard.length)
                + "Recovered \(hidden.count) frames across 0:00–\(stamp(heard.length))."
            return
        }
        audio = heard?.end
        pictures = asset
        end = shown.end
        duration = abs(claimed - shown.end) > 2 ? shown.end : claimed
        var take = take
        take.manifest.duration = duration
        self.take = take
        warning = disagree && take.manifest.audioEndedAt == nil
            ? String(format: "WARNING: The movie has %.1fs of video but %.1fs of sound.", shown.length, heard?.length ?? 0) : nil
    }

    /// Seconds of real media in a track. The gap before a late start does not count.
    private static func length(_ track: AVAssetTrack) async throws -> (length: Double, end: Double)? {
        let ranges = try await track.load(.segments).filter { !$0.isEmpty }.map(\.timeMapping.target)
        guard let last = ranges.last else { return nil }
        return (ranges.reduce(0) { $0 + $1.duration.seconds }, last.end.seconds)
    }

    /// A broken clock stamps one picture at zero and the rest at the Mac's uptime. The movie's edit
    /// list then hides them, but the sample table still has them all.
    private static func hidden(_ track: AVAssetTrack) async throws -> (start: Double, length: Double, count: Int)? {
        guard try await track.load(.canProvideSampleCursors), let cursor = track.makeSampleCursorAtFirstSampleInDecodeOrder(),
              cursor.stepInDecodeOrder(byCount: 1) == 1 else { return nil }
        let start = cursor.decodeTimeStamp.seconds
        let rest = Int(cursor.stepInPresentationOrder(byCount: .max))
        let end = cursor.presentationTimeStamp.seconds + cursor.currentSampleDuration.seconds
        return rest > 1 ? (start, end - start, rest + 1) : nil
    }

    /// The same pictures written to a new movie with a clock that starts at zero. Nothing is decoded or
    /// lost: the first picture stays, because the ones after it are stored as changes to it.
    private static func repaired(_ track: AVAssetTrack, of asset: AVURLAsset, from origin: Double, in folder: URL) async throws -> URL {
        let url = try Library.cache(folder, key: "repaired movie", ext: "mp4")
        if FileManager.default.fileExists(atPath: url.path) { return url }
        let new = url.deletingLastPathComponent().appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: new) }
        let writer = try AVAssetWriter(outputURL: new, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: nil,
                                       sourceFormatHint: try await track.load(.formatDescriptions).first)
        writer.add(input)
        guard writer.startWriting(), let cursor = track.makeSampleCursorAtFirstSampleInDecodeOrder() else {
            throw writer.error ?? CocoaError(.fileWriteUnknown)
        }
        writer.startSession(atSourceTime: .zero)
        let samples = AVSampleBufferGenerator(asset: asset, timebase: nil)
        let shift = CMTime(seconds: origin, preferredTimescale: 90_000) - CMTime(value: 1, timescale: 600)
        repeat {
            let request = AVSampleBufferRequest(start: cursor)
            request.maxSampleCount = 1
            let sample = try samples.makeSampleBuffer(for: request)
            var timing = try sample.sampleTimingInfos()
            // Only the first picture is on the right clock already.
            for i in timing.indices where timing[i].presentationTimeStamp > shift {
                timing[i].presentationTimeStamp = timing[i].presentationTimeStamp - shift
                if timing[i].decodeTimeStamp.isValid { timing[i].decodeTimeStamp = timing[i].decodeTimeStamp - shift }
            }
            while !input.isReadyForMoreMediaData {
                guard writer.status == .writing else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
                try await Task.sleep(for: .milliseconds(1))
            }
            guard input.append(try CMSampleBuffer(copying: sample, withNewTiming: timing)) else {
                throw writer.error ?? CocoaError(.fileWriteUnknown)
            }
        } while cursor.stepInDecodeOrder(byCount: 1) == 1
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        do { try FileManager.default.moveItem(at: new, to: url) }
        catch CocoaError.fileWriteFileExists {}
        return url
    }

    /// Consecutive presentation timestamps, including the picture held at the start.
    /// Read one extra sample so a truncated sheet can point to the next frame.
    func frames(from start: Double, to stop: Double, limit: Int) async throws -> [Double] {
        guard let track = try await pictures.loadTracks(withMediaType: .video).first,
              try await track.load(.canProvideSampleCursors) else {
            throw SeeError("Cannot read frame times. Try --every 0.05.")
        }
        // Cursors use media time. Edit lists can shift even the very first frame.
        let startTime = CMTime(seconds: start, preferredTimescale: 60000)
        var result = [Double]()
        for segment in try await track.load(.segments) where !segment.isEmpty {
            let map = segment.timeMapping
            guard map.target.end > startTime, map.target.start.seconds <= stop else { continue }
            let seek = CMTimeMapTimeFromRangeToRange(CMTimeMaximum(startTime, map.target.start),
                                                     fromRange: map.target, toRange: map.source)
            guard let cursor = track.makeSampleCursor(presentationTimeStamp: seek) else {
                throw SeeError("Cannot read frame times. Try --every 0.05.")
            }
            repeat {
                let sample = cursor.presentationTimeStamp
                guard sample < map.source.end else { break }
                let time = CMTimeMapTimeFromRangeToRange(CMTimeMaximum(sample, map.source.start),
                                                       fromRange: map.source, toRange: map.target).seconds
                guard time.isFinite, time <= stop else { break }
                result.append(time)
                if result.count > limit { return result }
            } while cursor.stepInPresentationOrder(byCount: 1) == 1
        }
        guard !result.isEmpty else { throw SeeError("No frames in that stretch.") }
        return result
    }

    /// The picture on screen at each time, in the order asked for.
    func pictures(at times: [Double]) async throws -> [CGImage] {
        let generator = AVAssetImageGenerator(asset: pictures)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceAfter = .zero
        generator.requestedTimeToleranceBefore = .zero
        let wanted = times.map { CMTime(seconds: max(0, min(end - 0.0001, $0)), preferredTimescale: 60000) }
        var found = [CMTime: CGImage]()
        for await result in generator.images(for: Array(Set(wanted)).sorted()) {
            switch result {
            case .success(let time, let image, _): found[time] = image
            case .failure(let time, _):
                // Some movies have no picture at their very end. The last one before it is still on screen.
                generator.requestedTimeToleranceBefore = CMTime(value: 1, timescale: 1)
                found[time] = try await generator.image(at: time).image
                generator.requestedTimeToleranceBefore = .zero
            }
        }
        return try wanted.map {
            guard let image = found[$0] else { throw SeeError("The movie has no picture at \(stamp($0.seconds)).") }
            return image
        }
    }

    /// Seconds of sound louder than -35 dB, leaving out pauses of 0.4 s or more.
    func activeAudio() async throws -> Double {
        guard let track = try await sound.loadTracks(withMediaType: .audio).first else { return 0 }
        let rate = 16_000, window = rate / 50
        let reader = try AVAssetReader(asset: sound)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMIsFloatKey: true, AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsNonInterleaved: false, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1
        ])
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? CocoaError(.fileReadCorruptFile) }
        var pending = [Float](), loud = 0, quiet = 0
        let floor = pow(10, Float(-35) / 20)
        func close() {
            // A short pause between words is still speech.
            if Double(quiet * window) / Double(rate) < 0.4 { loud += quiet }
            quiet = 0
        }
        while let sample = output.copyNextSampleBuffer() {
            try sample.withAudioBufferList { list, _ in
                for buffer in list { pending += UnsafeBufferPointer<Float>(buffer) }
            }
            var at = 0
            while at + window <= pending.count {
                if vDSP.maximumMagnitude(pending[at..<(at + window)]) < floor { quiet += 1 } else { close(); loud += 1 }
                at += window
            }
            pending.removeFirst(at)
        }
        if let error = reader.error { throw error }
        close()
        return Double(loud * window) / Double(rate)
    }
}

private extension Recording {
    /// Moves times read from a broken clock back to the start of the movie.
    func rebased(to origin: Double, duration: Double) -> Recording {
        func move(_ time: inout Double) { time = time > origin / 2 ? max(0, time - origin) : time }
        var take = self
        take.manifest.duration = duration
        for i in take.events.pointer.indices { move(&take.events.pointer[i].time) }
        for i in take.events.clicks.indices { move(&take.events.clicks[i].point.time) }
        for i in take.events.strokes.indices {
            for j in take.events.strokes[i].points.indices { move(&take.events.strokes[i].points[j].time) }
        }
        for i in take.transcript.words.indices {
            move(&take.transcript.words[i].start)
            move(&take.transcript.words[i].end)
        }
        for i in (take.events.apps ?? []).indices { move(&take.events.apps![i].time) }
        for i in (take.events.actions ?? []).indices { move(&take.events.actions![i].time) }
        return take
    }
}
