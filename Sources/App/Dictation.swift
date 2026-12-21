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

    // Apple needs the live audio even when it only supplies the fallback.
    static func record(_ stream: AsyncStream<AudioChunk>, flow: WisprFlow?) async -> Transcript {
        await record(stream, primary: flow, local: AppleSpeech())
    }

    static func record(_ stream: AsyncStream<AudioChunk>, primary: (any TranscriptionEngine)?,
                       local: any TranscriptionEngine) async -> Transcript {
        async let remote = start(primary)
        let apple = await start(local)
        let flow = await remote
        var duration = 0.0
        for await chunk in stream {
            duration = chunk.startTime + Double(chunk.samples.count) / 16_000
            await apple.session?.append(chunk)
        }
        if Task.isCancelled {
            await flow.session?.cancel()
            await apple.session?.cancel()
            return .init(text: "", words: [], issue: "Cancelled")
        }
        async let backup = apple.finish()
        guard primary != nil else { return await backup }
        var result = await flow.finish()
        var fallback = await backup
        guard let failure = result.issue else {
            result.words = align(result.text, to: fallback.words, duration: duration)
            return result
        }
        fallback.issue = [failure, fallback.issue].compactMap { $0 }.joined(separator: "; ")
        return fallback
    }

    private static func start(_ engine: (any TranscriptionEngine)?) async -> Attempt {
        guard let engine else { return Attempt(id: "") }
        do {
            try await engine.prepare(locale: .current, vocabulary: [])
            return Attempt(id: engine.id, session: try await engine.start())
        } catch {
            return Attempt(id: engine.id, failure: String(describing: error))
        }
    }

    private struct Attempt: Sendable {
        let id: String
        var session: (any TranscriptionSession)?
        var failure: String?

        func finish() async -> Transcript {
            do {
                guard let session else {
                    return .init(text: "", words: [], issue: "\(id): \(failure ?? "unavailable")")
                }
                let result = try await session.finish()
                guard !result.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw TranscriptionError.engineFailed(code: "noSpeech")
                }
                let words = result.words.map { Word(text: $0.text, start: $0.start, end: $0.end) }
                var transcript = Transcript(text: result.text, words: words, engine: result.engine)
                transcript.partial = result.partial
                return transcript
            } catch {
                return .init(text: "", words: [], issue: "\(id): \(error)")
            }
        }
    }
}

extension Dictation {
    static func align(_ text: String, to source: [Word], duration: Double) -> [Word] {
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
