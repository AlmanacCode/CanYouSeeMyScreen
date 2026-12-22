import os
import Transcription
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

/// How one take ended, for whoever is watching (the setup lessons).
enum TakeReport: Equatable {
    struct Saved: Equatable {
        let folder: URL
        /// What was heard. Empty for a silent take, which is a normal result.
        let text: String
        /// The paste reached the app in front.
        var pasted = false
        /// The paste is on the clipboard.
        let copied: Bool
    }
    case saved(Saved)
    case tooShort
    case cancelled
    /// One plain sentence for the person.
    case failed(String)
}

enum TakeEnding {
    static let minimumHold = Double(ShortcutState.settle) / 1e9
    /// Escape on more than this much recording is recoverable from the Trash.
    static let worthKeeping = 10.0
    case save, cancel, tooShort, trash

    init(duration: Double, locked: Bool, cancelled: Bool) {
        if cancelled { self = duration > Self.worthKeeping ? .trash : .cancel }
        else if !locked && duration < Self.minimumHold { self = .tooShort }
        else { self = .save }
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
            catch { Logger(subsystem: "dev.almanac.cysms", category: "take").error("Cancelled capture shutdown code=\((error as NSError).code, privacy: .public)") }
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

enum TakeFailure: LocalizedError, Equatable {
    case changed, write, closing, access, recovery, busy, saving
    case capture(String)

    case noAudio, permission, unavailable, recognition
    case wispr(FlowFailure)

    var errorDescription: String? { message(usedApple: false) }

    func message(usedApple: Bool) -> String {
        switch self {
        case .changed: return "Clipboard changed — copy this take from Recordings."
        case .write: return "Copy failed — copy this take from Recordings."
        case .closing: return "The app is closing — reopen it to record."
        case .access: return "Check recording permissions in System Settings."
        case .recovery: return "Reopen the app to recover the unfinished recording."
        case .busy: return "Wait for the previous recording to finish."
        case .saving: return "Check free space in your recordings folder."
        case .capture(let reason): return reason
        case .noAudio: return "No audio was recorded — check your microphone."
        case .permission: return "Allow Speech Recognition in System Settings."
        case .unavailable: return "Apple dictation is unavailable — check your language settings."
        case .recognition: return "Apple couldn’t transcribe — check Speech Recognition settings."
        case .wispr(let failure): return failure.guidance(usedApple: usedApple)
        }
    }
}
