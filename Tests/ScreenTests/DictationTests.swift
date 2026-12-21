import Foundation
import Testing
import Transcription
@testable import App

private struct Fixture: TranscriptionEngine {
    enum Failure: Error { case prepare, start, finish }
    let id: String
    var failure: Failure?
    func availability(locale: Locale) -> TranscriptionAvailability { .ready }
    func prepare(locale: Locale, vocabulary: [String]) throws {
        if failure == .prepare { throw Failure.prepare }
    }
    func start() throws -> any TranscriptionSession {
        if failure == .start { throw Failure.start }
        return Session(engine: self)
    }

    actor Session: TranscriptionSession {
        let engine: Fixture
        var count = 0
        init(engine: Fixture) { self.engine = engine }
        nonisolated var updates: AsyncStream<TranscriptUpdate> { AsyncStream { $0.finish() } }
        func append(_ chunk: AudioChunk) { count += 1 }
        func cancel() {}
        func finish() throws -> Transcript {
            if engine.failure == .finish { throw Failure.finish }
            return Transcript(text: "\(count) chunks", words: [], engine: engine.id, locale: "en")
        }
    }
}

@Test @MainActor func fallbackKeepsEveryChunkAndFailure() async {
    for stage in [Fixture.Failure.prepare, .start, .finish] {
        let input = AsyncStream<AudioChunk> { continuation in
            for i in 0..<10 { continuation.yield(.init(samples: [0], startTime: Double(i))) }
            continuation.finish()
        }
        let result = await Dictation.record(input, primary: Fixture(id: "remote", failure: stage),
                                            local: Fixture(id: "local"))
        #expect(result.engine == "local")
        #expect(result.text == "10 chunks")
        #expect(result.issue == "remote: \(stage)")
    }
}

@Test @MainActor func bothFailuresSurvivePublication() async {
    let result = await Dictation.record(AsyncStream { $0.finish() },
                                        primary: Fixture(id: "remote", failure: .start),
                                        local: Fixture(id: "local", failure: .prepare))
    #expect(result.engine == nil)
    #expect(result.issue == "remote: start; local: prepare")
    #expect(result.text.isEmpty)
}
