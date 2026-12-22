import AVFoundation
import AppKit
import Recording

/// All disk access and audio decoding happen off the UI thread.
struct RecordingMedia: Sendable {
    let movie: URL
    let pointer: [Point]
    let duration: Double
    let peaks: [CGFloat]
    var spoken = [Word]()
    static func read(_ folder: URL) async throws -> Self {
        try await Task.detached(priority: .userInitiated) {
            let take = try Reader().read(folder)
            let movie = folder.appending(path: RecordingFile.movie.rawValue)
            let asset = AVURLAsset(url: movie)
            let duration = try await asset.load(.duration).seconds
            guard duration.isFinite, duration > 0 else { throw CocoaError(.fileReadCorruptFile) }
            var bins = [Float](repeating: 0, count: 66)
            if let track = try await asset.loadTracks(withMediaType: .audio).first {
                let reader = try AVAssetReader(asset: asset)
                let output = AVAssetReaderTrackOutput(
                    track: track,
                    outputSettings: [
                        AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMIsFloatKey: true,
                        AVLinearPCMBitDepthKey: 32,
                        AVLinearPCMIsNonInterleaved: false,
                    ])
                output.alwaysCopiesSampleData = false
                guard reader.canAdd(output) else { throw CocoaError(.fileReadCorruptFile) }
                reader.add(output)
                guard reader.startReading() else {
                    throw reader.error ?? CocoaError(.fileReadUnknown)
                }
                while let sample = output.copyNextSampleBuffer() {
                    try Task.checkCancellation()
                    guard let data = sample.dataBuffer else { continue }
                    var count = 0
                    var bytes: UnsafeMutablePointer<Int8>?
                    guard
                        CMBlockBufferGetDataPointer(
                            data, atOffset: 0, lengthAtOffsetOut: &count, totalLengthOut: nil,
                            dataPointerOut: &bytes) == 0, let bytes
                    else { throw CocoaError(.fileReadCorruptFile) }
                    let samples = UnsafeRawBufferPointer(start: bytes, count: count).bindMemory(
                        to: Float.self)
                    let t = sample.presentationTimeStamp.seconds
                    guard t.isFinite else { continue }
                    let span = sample.duration.seconds
                    guard span.isFinite, span > 0 else { continue }
                    let perSample = span / Double(samples.count)
                    for (i, value) in samples.enumerated() {
                        let bin = min(
                            bins.count - 1,
                            max(0, Int((t + Double(i) * perSample) / duration * Double(bins.count)))
                        )
                        bins[bin] = max(bins[bin], abs(value))
                    }
                }
                if let error = reader.error { throw error }
            }
            let peak = max(0.0001, bins.max() ?? 0)
            return Self(
                movie: movie, pointer: take.events.pointer, duration: duration,
                peaks: bins.map { CGFloat(sqrt($0 / peak)) }, spoken: take.spoken)
        }.value
    }
    func point(at t: Double, in rect: CGRect) -> CGPoint? {
        var lo = 0
        var hi = pointer.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if pointer[mid].time <= t { lo = mid + 1 } else { hi = mid }
        }
        guard lo > 0 else { return nil }
        let p = pointer[lo - 1]
        guard p.width > 0, p.height > 0 else { return nil }
        let scale = min(rect.width / p.width, rect.height / p.height)
        return CGPoint(
            x: rect.midX + (p.x - p.width / 2) * scale, y: rect.midY + (p.y - p.height / 2) * scale)
    }
    func frame(at t: Double) async throws -> CGImage {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: movie))
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.05, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = .zero
        return try await generator.image(at: .init(seconds: t, preferredTimescale: 600)).image
    }
}
