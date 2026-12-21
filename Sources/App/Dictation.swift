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
        guard primary != nil else { return Result(transcript: await apple.finish()) }
        let backup = Task { await apple.finish() }
        let result = await flow.finish()
        if let failure = result.issue {
            var fallback = await backup.value
            let reason = fallback.engine == nil ? failure : "Used Apple. " + failure
            fallback.issue = [reason, fallback.issue].compactMap { $0 }.joined(separator: " ")
            return Result(transcript: fallback)
        }
        let timings = Task.detached(priority: .utility) { [duration] in
            let local = await backup.value
            return align(result.text, to: local.words, duration: duration)
        }
        return Result(transcript: result, timings: timings)
    }

    private nonisolated static func reason(_ error: Error, id: String) -> String {
        if let failure = error as? FlowFailure { return failure.localizedDescription }
        if id == "wispr-flow" { return FlowFailure.deliveryFailed.localizedDescription }
        if id == "apple-local" {
            switch error {
            case TranscriptionError.permissionDenied: return "Allow Speech Recognition in System Settings."
            case TranscriptionError.modelUnavailable: return "Apple dictation is unavailable for this language."
            default: return "Apple couldn’t transcribe the audio."
            }
        }
        return "\(id): \(error)"
    }

    private static func start(_ engine: (any TranscriptionEngine)?) async -> Attempt {
        guard let engine else { return Attempt(id: "") }
        do {
            try await engine.prepare(locale: .current, vocabulary: [])
            return Attempt(id: engine.id, session: try await engine.start())
        } catch {
            return Attempt(id: engine.id, failure: reason(error, id: engine.id))
        }
    }

    private struct Attempt: Sendable {
        let id: String
        var session: (any TranscriptionSession)?
        var failure: String?

        func finish() async -> Transcript {
            do {
                guard let session else {
                    return .init(text: "", words: [], issue: failure ?? "Dictation was unavailable.")
                }
                let result = try await session.finish()
                guard !result.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    if id == "wispr-flow" { throw FlowFailure.noSpeech }
                    return .init(text: "", words: [], issue: "No speech was recognized.")
                }
                let words = result.words.map { Word(text: $0.text, start: $0.start, end: $0.end) }
                var transcript = Transcript(text: result.text, words: words, engine: result.engine)
                transcript.partial = result.partial
                return transcript
            } catch {
                return .init(text: "", words: [], issue: reason(error, id: id))
            }
        }
    }
}

extension Dictation {
    nonisolated static func align(_ text: String, to source: [Word], duration: Double) -> [Word] {
        guard !source.isEmpty else { return [] }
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
            let step = max(0, end - start) / Double(count)
            for offset in 0..<count {
                result.append(Word(text: tokens[result.count], start: start + Double(offset) * step,
                                   end: start + Double(offset + 1) * step, interpolated: true))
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
