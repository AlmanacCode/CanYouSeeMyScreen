import Foundation
import Recording
import struct Recording.Transcript
import Transcription

@MainActor enum Dictation {
    enum Choice: String {
        case wispr = "wispr-flow"
        case apple = "apple-local"

        @MainActor static var selected: Self {
            get {
                if let value = UserDefaults.standard.string(forKey: "transcriptionEngine"),
                   let choice = Self(rawValue: value) { return choice }
                return WisprFlow.installed ? .wispr : .apple
            }
            set { UserDefaults.standard.set(newValue.rawValue, forKey: "transcriptionEngine") }
        }
    }

    static let apple = AppleSpeech()

    struct Result: Sendable {
        var transcript: Transcript
        var timings: Task<[Word], Never>?
        var failure: TakeFailure?

        // Only the movie writer knows whether audio reached the recording.
        // An empty speech stream can also mean conversion failed.
        func resolved(audioEndedAt: Double?) -> Transcript {
            var value = transcript
            let problem: TakeFailure? = audioEndedAt == 0 ? .noAudio : failure
            value.issue = problem?.message(usedApple: value.engine == Choice.apple.rawValue && !value.text.isEmpty)
            return value
        }

        func finalize(in folder: URL) async throws {
            if let timings {
                var final = transcript
                final.words = await timings.value
                try JSONEncoder().encode(final).write(to: folder.appending(path: RecordingFile.transcript.rawValue), options: .atomic)
            }
        }
    }

    static func record(_ stream: AsyncStream<AudioChunk>, primary: (any TranscriptionEngine)?,
                       local: any TranscriptionEngine) async -> Result {
        async let remote = start(primary)
        let apple = await start(local)
        var duration = 0.0
        for await chunk in stream {
            duration = chunk.startTime + Double(chunk.samples.count) / 16_000
            await apple.session?.append(chunk)
        }
        let flow = await remote
        if Task.isCancelled {
            await flow.session?.cancel()
            await apple.session?.cancel()
            return Result(transcript: .init(text: "", words: [], issue: "Cancelled."))
        }
        guard primary != nil else { return await apple.finish() }
        let backup = Task { await apple.finish() }
        var result = await flow.finish()
        if let failure = result.failure {
            var fallback = await backup.value
            if fallback.failure != .permission && fallback.failure != .unavailable {
                fallback.failure = failure
            }
            return fallback
        }
        let text = result.transcript.text
        result.timings = Task.detached(priority: .utility) { [duration] in
            let local = await backup.value
            return align(text, to: local.transcript.words, duration: duration)
        }
        return result
    }

    private static func start(_ engine: (any TranscriptionEngine)?) async -> Attempt {
        guard let engine else { return Attempt(id: "") }
        do {
            try await engine.prepare(locale: .current, vocabulary: [])
            return Attempt(id: engine.id, session: try await engine.start())
        } catch {
            return Attempt(id: engine.id, failure: error)
        }
    }

    private struct Attempt: Sendable {
        let id: String
        var session: (any TranscriptionSession)?
        var failure: Error?

        func finish() async -> Result {
            do {
                if let failure { throw failure }
                guard let session else { throw TranscriptionError.modelUnavailable }
                let result = try await session.finish()
                guard !result.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    return Result(transcript: .init(text: "", words: [], engine: result.engine))
                }
                let words = result.words.map { Word(text: $0.text, start: $0.start, end: $0.end) }
                var transcript = Transcript(text: result.text, words: words, engine: result.engine)
                transcript.partial = result.partial
                return Result(transcript: transcript)
            } catch {
                let problem: TakeFailure
                switch error {
                case let flow as FlowFailure: problem = .wispr(flow)
                case TranscriptionError.engineFailed(code: "1110"):
                    return Result(transcript: .init(text: "", words: [], engine: id))
                case TranscriptionError.permissionDenied: problem = .permission
                case TranscriptionError.modelUnavailable: problem = .unavailable
                default: problem = id == Choice.wispr.rawValue ? .wispr(.deliveryFailed) : .recognition
                }
                return Result(transcript: .init(text: "", words: []), failure: problem)
            }
        }
    }
}

extension Dictation {
    nonisolated static func align(_ text: String, to source: [Word], duration: Double) -> [Word] {
        let source = source.filter { $0.end > $0.start }
        let tokens = text.split(whereSeparator: \.isWhitespace).map(String.init)
        func key(_ token: String) -> String { token.lowercased().filter { $0.isLetter || $0.isNumber } }
        let diff = tokens.map(key).difference(from: source.map { key($0.text) })
        var inserted = Set<Int>(), removed = Set<Int>()
        for change in diff {
            switch change {
            case .insert(let i, _, _): inserted.insert(i)
            case .remove(let i, _, _): removed.insert(i)
            }
        }
        var anchors = source.indices.filter { !removed.contains($0) }.makeIterator()
        var result = [Word]()
        func fill(until index: Int, end: Double) {
            let start = result.last?.end ?? 0
            let count = index - result.count
            guard count > 0 else { return }
            let missing = tokens[result.count..<index]
            let units = missing.reduce(0) { $0 + $1.count }
            let step = max(0, end - start) / Double(units)
            var cursor = start
            for token in missing {
                let next = cursor + step * Double(token.count)
                result.append(Word(text: token, start: cursor, end: next, interpolated: true))
                cursor = next
            }
        }
        for i in tokens.indices where !inserted.contains(i) {
            guard let match = anchors.next() else { break }
            let word = source[match]
            fill(until: i, end: word.start)
            result.append(Word(text: tokens[i], start: word.start, end: word.end, interpolated: false))
        }
        fill(until: tokens.count, end: max(duration, source.last?.end ?? 0))
        return result
    }
}
