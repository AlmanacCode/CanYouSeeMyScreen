import enum Recording.RecordingFile
import Foundation
import Testing
import Transcription
@testable import App

private struct Fixture: TranscriptionEngine {
    enum Failure: Error { case prepare, start, finish }
    let id: String
    var failure: Failure?
    var unavailable: FlowFailure?
    var gate: AsyncStream<Void>?
    func availability(locale: Locale) -> TranscriptionAvailability { .ready }
    func prepare(locale: Locale, vocabulary: [String]) throws {
        if let unavailable { throw unavailable }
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
        func finish() async throws -> Transcript {
            if let gate = engine.gate { for await _ in gate {} }
            if engine.failure == .finish { throw Failure.finish }
            let words = [TranscriptWord(text: "chunks", start: 1, end: 2, confidence: 1)]
            return Transcript(text: "\(count) chunks", words: words, engine: engine.id, locale: "en")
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
                                            local: Fixture(id: "local")).transcript
        #expect(result.engine == "local")
        #expect(result.text == "10 chunks")
        #expect(result.issue == "Used Apple. remote: \(stage)")
    }
}

@Test @MainActor func bothFailuresSurvivePublication() async {
    let result = await Dictation.record(AsyncStream { $0.finish() },
                                        primary: Fixture(id: "remote", failure: .start),
                                        local: Fixture(id: "local", failure: .prepare)).transcript
    #expect(result.engine == nil)
    #expect(result.issue == "remote: start local: prepare")
    #expect(result.text.isEmpty)
}

@Test @MainActor func alignmentPreservesWisprSpellingAndEstimatesMissingWords() {
    let words = Dictation.align("Now move the blue icon here!", to: [
        .init(text: "Move", start: 1, end: 2),
        .init(text: "a", start: 2, end: 3),
        .init(text: "icon", start: 4, end: 5)
    ], duration: 6)
    #expect(words.map(\.text) == ["Now", "move", "the", "blue", "icon", "here!"])
    #expect(words.map(\.start) == [0, 1, 2, 3, 4, 5])
    #expect(words.map(\.end) == [1, 2, 3, 4, 5, 6])
    #expect(words.map(\.interpolated) == [true, false, true, true, false, true])
    #expect(Dictation.align("no timing", to: [], duration: 3).isEmpty)
}

@Test @MainActor func fallbackReasonsAreVisibleAndSaved() async {
    for (failure, reason) in [
        (FlowFailure.stopped, "Wispr isn’t running."),
        (.signedOut, "Wispr is signed out."),
        (.busy, "Wispr was already dictating."),
        (.timeout, "Wispr took too long."),
        (.historyUnavailable, "Wispr’s history couldn’t be read.")
    ] {
        let result = await Dictation.record(AsyncStream { $0.finish() },
            primary: Fixture(id: "wispr-flow", unavailable: failure), local: Fixture(id: "apple-local"))
        #expect(result.transcript.issue == "Used Apple. " + reason)
        #expect(result.transcript.engine == "apple-local")
    }
}

@Test @MainActor func formattedTextReturnsBeforeLocalTimingAndFinalizesOnDisk() async throws {
    let gate = AsyncStream.makeStream(of: Void.self)
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let watchdog = Task {
        do { try await Task.sleep(for: .seconds(2)) } catch { return }
        Issue.record("Publication waited for Apple.")
        gate.continuation.finish()
    }
    let result = await Dictation.record(AsyncStream { $0.finish() },
        primary: Fixture(id: "wispr-flow"), local: Fixture(id: "apple-local", gate: gate.stream))
    watchdog.cancel()
    #expect(result.transcript.text == "0 chunks")
    gate.continuation.finish()
    try await result.finalize(in: folder)
    let data = try Data(contentsOf: folder.appending(path: RecordingFile.transcript.rawValue))
    let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    #expect((json["words"] as? [Any])?.count == 2)
}
