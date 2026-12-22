import Foundation

// The engine boundary proposed in docs/research/transcription-apple.md.
// Compiles in Swift 6 strict mode. Nothing here depends on an engine.

/// One recognised word with its place on the recording's own timeline
/// (seconds from the first audio sample, not wall-clock time).
public struct TranscriptWord: Sendable, Hashable, Codable {
    public var text: String
    public var start: Double
    public var end: Double
    public var confidence: Float?

    public init(text: String, start: Double, end: Double, confidence: Float? = nil) {
        self.text = text; self.start = start; self.end = end; self.confidence = confidence
    }
}

extension TranscriptWord {
    /// Ordered matches preserve repeated words across partial revisions and formatting changes.
    public static func matches(_ text: [String], to source: [String]) -> [(Int, Int)] {
        func key(_ token: String) -> String {
            token.lowercased().filter { $0.isLetter || $0.isNumber }
        }
        let tokens = text.map(key)
        var inserted = Set<Int>()
        var removed = Set<Int>()
        for change in tokens.difference(from: source.map(key)) {
            switch change {
            case .insert(let i, _, _): inserted.insert(i)
            case .remove(let i, _, _): removed.insert(i)
            }
        }
        let kept = text.indices.filter { !inserted.contains($0) }
        let anchors = source.indices.filter { !removed.contains($0) }
        return zip(kept, anchors).filter { !tokens[$0.0].isEmpty }
    }
}

/// What an engine reports while audio is still arriving.
/// `settled` never changes again; `tentative` may be replaced by the next update.
public struct TranscriptUpdate: Sendable, Equatable {
    public var settled: [TranscriptWord]
    public var tentative: [TranscriptWord]
    public init(settled: [TranscriptWord], tentative: [TranscriptWord]) {
        self.settled = settled; self.tentative = tentative
    }
}

public struct Transcript: Sendable, Equatable, Codable {
    public var text: String
    public var words: [TranscriptWord]
    public var engine: String
    public var partial: Bool?
    /// Upper bound for estimated word times when dictation ended before capture.
    public var partialEnd: TimeInterval?
    public var locale: String
    public init(text: String, words: [TranscriptWord], engine: String, locale: String) {
        self.text = text; self.words = words; self.engine = engine; self.locale = locale
    }
}

/// Audio in a fixed, engine-agnostic shape: 16 kHz mono Float32 PCM, timed
/// from the start of the recording. The capture layer converts once.
public struct AudioChunk: Sendable {
    public var samples: [Float]
    public var startTime: Double
    public init(samples: [Float], startTime: Double) { self.samples = samples; self.startTime = startTime }
}

public enum TranscriptionAvailability: Sendable, Equatable {
    case ready
    case needsPermission
    case needsDownload(bytes: Int64?)
    case unsupported(reason: String)
}

public enum TranscriptionError: Error, Sendable, Equatable {
    case permissionDenied
    case modelUnavailable
    case engineFailed(code: String)
    case cancelled
}

/// One engine (Apple Speech, Wispr Flow, a local model). Engines are
/// long-lived: `prepare` warms them before the shortcut is pressed.
public protocol TranscriptionEngine: Sendable {
    var id: String { get }
    func availability(locale: Locale) async -> TranscriptionAvailability
    /// Load models now so that `start` costs nothing on key-down.
    func prepare(locale: Locale, vocabulary: [String]) async throws
    /// Begin one recording. Feed audio to the session; read updates as they come.
    func start() async throws -> any TranscriptionSession
}

/// One hold of the shortcut. `finish` is called on key release and returns
/// the final transcript; the delay it adds is the number this product is judged on.
public protocol TranscriptionSession: Sendable {
    var updates: AsyncStream<TranscriptUpdate> { get }
    func append(_ chunk: AudioChunk) async
    func finish() async throws -> Transcript
    func cancel() async
}
