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

enum TakeReport: Equatable {
    case saved(folder: URL, copied: Bool)
    case noSpeech(folder: URL, copied: Bool, reason: String)
    case tooShort
    case cancelled
    case failed

    static func published(folder: URL, copied: Bool, transcript: Transcript) -> Self {
        guard transcript.text.isEmpty else { return .saved(folder: folder, copied: copied) }
        return .noSpeech(folder: folder, copied: copied,
                         reason: transcript.issue ?? Dictation.Failure.noSpeech.message(usedApple: false))
    }
}

enum TakeEnding {
    static let minimumHold = 0.3
    case save, cancel, tooShort

    init(duration: Double, locked: Bool, cancelled: Bool) {
        if !locked && duration < Self.minimumHold { self = .tooShort }
        else { self = cancelled ? .cancel : .save }
    }
}

/// The only destructive transition is requested before the writer is sealed.
@MainActor enum Take {
    case recording
    case sealing
    case durable(CaptureResult)
    case published(URL)
    case discarded

    // This is the only writer of post-publication interruption details.
    // The directory lock held by Writer follows the rename. Verify identity
    // before touching a path that could have been deleted and reused.
    nonisolated static func finishManifest(in folder: URL, identity: UInt64, late: String?,
                                           shutdown: Task<String?, Never>?) async throws {
        let reasons = [late, await shutdown?.value].compactMap { $0 }
        guard !reasons.isEmpty else { return }
        guard try directoryID(folder) == identity else { throw CocoaError(.fileReadUnknown) }
        let file = folder.appending(path: RecordingFile.manifest.rawValue)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var manifest = try decoder.decode(Manifest.self, from: Data(contentsOf: file))
        var messages = [manifest.interruption].compactMap { $0 }
        for reason in reasons where !messages.contains(reason) { messages.append(reason) }
        manifest.interruption = messages.joined(separator: " ")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(manifest).write(to: file, options: .atomic)
    }

    nonisolated static func directoryID(_ folder: URL) throws -> UInt64 {
        var info = stat()
        guard lstat(folder.path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR else {
            throw CocoaError(.fileReadUnknown)
        }
        return info.st_ino
    }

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
