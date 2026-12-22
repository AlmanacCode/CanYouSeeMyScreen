import AVFoundation

/// A time in the original movie. The sheet and text share the same order.
public struct Evidence: Codable, Sendable {
    public let time: Double
    public let event: String
    public let speech: String

    public init(time: Double, event: String, speech: String) {
        self.time = time
        self.event = event
        self.speech = speech
    }
}

public extension Inspection {
    var warnings: [String] {
        var result = [String]()
        if !FileManager.default.isReadableFile(atPath: movie.path) {
            result.append("Movie missing or unreadable. Cached images may still be available.")
        }
        let manifest = take.manifest
        if let issue = manifest.interruption { result.append("Interrupted: " + issue) }
        if manifest.partial == true || take.transcript.partial == true { result.append("Partial recording or transcript.") }
        if let end = manifest.audioEndedAt { result.append("Audio ended at \(seconds(end))s.") }
        if let issue = take.transcript.issue { result.append("Transcription: " + issue) }
        if take.transcript.text.isEmpty { result.append("No recognized words.") }
        if take.transcript.words.contains(where: { $0.interpolated == true }) || Brief(take).estimated {
            result.append("Some word times are estimated.")
        }
        let invalid = take.events.pointer.filter { $0.location(in: size) == nil }.count
        if invalid > 0 { result.append("\(invalid) pointer samples outside video. Check the captured display.") }
        result.append("The live indicator and tray can be excluded. A click does not prove clipboard delivery.")
        return result
    }

    var displayChanges: [Double] {
        let points = take.events.pointer
        return zip(points, points.dropFirst()).compactMap { a, b in a.display == b.display ? nil : b.time }
    }

    func trackReport() async -> [String] {
        let asset = AVURLAsset(url: movie)
        var result = [String]()
        for type in [AVMediaType.video, .audio] {
            let name = type == .video ? "Video" : "Audio"
            do {
                guard let track = try await asset.loadTracks(withMediaType: type).first else {
                    result.append(name + " track missing.")
                    continue
                }
                // Track timeRange includes leading empty edits on interrupted captures.
                let segments = try await track.load(.segments).filter { !$0.isEmpty }
                guard let start = segments.first?.timeMapping.target.start.seconds,
                      let end = segments.last?.timeMapping.target.end.seconds else {
                    result.append(name + " has no media segments.")
                    continue
                }
                result.append(name + " " + seconds(start) + ".." + seconds(end) + "s")
                if start > 1 || abs(end - duration) > 1 {
                    result.append(name + " timing differs from recording by over a second.")
                }
            } catch { result.append(name + " track unreadable.") }
        }
        return result
    }

    func before(_ region: GestureRegion) -> Double {
        let stroke = take.events.strokes.first {
            guard let start = $0.points.first, let end = $0.points.last else { return false }
            return start.time <= region.start && end.time >= region.end
        }
        return max(0, (stroke?.points.first?.time ?? region.start) - 0.2)
    }

    func overview() async throws -> [Evidence] {
        let brief = Brief(take)
        let state = try IndexState.read(folder)
        let indexed = state.rows.filter(\.hasFrame)
        // Older indexes could spend every slot in the opening seconds.
        // Preserve pixel evidence even when reselecting an older recording.
        let frames: [Moment]
        if state.selectionVersion == 3 {
            frames = indexed
        } else if brief.scanClicks {
            frames = brief.select(try await Change.scan(movie, range: 0...duration))
        } else {
            frames = brief.select(indexed.compactMap {
                guard $0.action == "brief flash" else { return nil }
                return Change(time: $0.time, score: 0, reverted: $0.time)
            })
        }
        return frames.map {
            Evidence(time: $0.time, event: $0.action.isEmpty ? "view" : $0.action, speech: brief.caption(at: $0.time))
        }
    }

    func excerpts(_ times: [Double], event: String) -> [Evidence] {
        let brief = Brief(take)
        return times.map { Evidence(time: $0, event: event, speech: brief.caption(at: $0)) }
    }

    func changes(in range: ClosedRange<Double>) async throws -> [Evidence] {
        let brief = Brief(take)
        let peaks = try await Change.scan(movie, range: range, limit: 12)
        return peaks.sorted { $0.time < $1.time }.map {
            let time = ($0.time + ($0.reverted ?? $0.time)) / 2
            return Evidence(time: time, event: $0.reverted == nil ? "change" : "brief change", speech: brief.caption(at: time))
        }
    }
}
