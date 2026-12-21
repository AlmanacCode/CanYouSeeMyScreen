import AVFoundation
import Shortcut

enum Phase: Equatable {
    case idle, provisional, recording, locked, finishing, copied

    var acceptsRecording: Bool { self == .idle || self == .copied }
    var live: Bool { self == .provisional || self == .recording || self == .locked }

    enum Signal { case shortcut(ShortcutEvent), started, published, reset }

    mutating func accept(_ signal: Signal) -> Bool {
        switch (self, signal) {
        case (.idle, .shortcut(.down)), (.copied, .shortcut(.down)): self = .provisional
        case (.provisional, .started): self = .recording
        case (.provisional, .shortcut(.lock)), (.recording, .shortcut(.lock)): self = .locked
        case (_, .shortcut(.cancel)), (_, .shortcut(.up)):
            guard live else { return false }
            self = .finishing
        case (.finishing, .published): self = .copied
        case (.copied, .reset), (.finishing, .reset): self = .idle
        default: return false
        }
        return true
    }
}

import Capture
import Recording
import Foundation

/// The only destructive transition is requested before the writer is sealed.
@MainActor enum Take {
    case recording
    case sealing
    case durable(CaptureResult)
    case published(URL)
    case discarded

    // A failed writer can leave complete fragments. A timed-out writer
    // may still mutate the file, so only launch recovery can claim it.
    static func playableRemainder(_ movie: URL, after failure: Error) async throws -> CaptureResult {
        if case CaptureError.captureTimeout = failure { throw failure }
        guard FileManager.default.fileExists(atPath: movie.path) else { throw failure }
        let asset = AVURLAsset(url: movie)
        let duration = try await asset.load(.duration)
        guard duration.isNumeric, duration.seconds > 0 else { throw failure }
        _ = try await AVAssetImageGenerator(asset: asset).image(at: .zero)
        var result = CaptureResult()
        result.interruption = "Only part of the video could be saved."
        result.recoveredDuration = duration.seconds
        result.speechGap = true
        return result
    }

    mutating func finish(cancel: Bool, stop: (Bool) async throws -> CaptureResult,
                         discard: () throws -> Void,
                         publish: (CaptureResult) async throws -> URL) async throws -> URL? {
        guard case .recording = self else { throw CaptureError.notRecording }
        self = .sealing
        if cancel {
            do { _ = try await stop(true) }
            catch { NSLog("Cancelled capture shutdown: %@", error.localizedDescription) }
            try discard()
            self = .discarded
            return nil
        }
        let result = try await stop(false)
        self = .durable(result)
        let folder = try await publish(result)
        self = .published(folder)
        return folder
    }
}
