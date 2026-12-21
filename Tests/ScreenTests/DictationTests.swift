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
    var appleFailure: TranscriptionError?
    var empty = false
    func availability(locale: Locale) -> TranscriptionAvailability { .ready }
    func prepare(locale: Locale, vocabulary: [String]) throws {
        if let unavailable { throw unavailable }
        if let appleFailure { throw appleFailure }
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
            if engine.empty { return Transcript(text: " ", words: [], engine: engine.id, locale: "en") }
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
        let result = await Dictation.record(input, primary: Fixture(id: "wispr-flow", failure: stage),
                                            local: Fixture(id: "apple-local")).resolved(audioEndedAt: nil)
        #expect(result.engine == "apple-local")
        #expect(result.text == "10 chunks")
        #expect(result.issue == "Apple transcribed because Wispr didn’t respond — reopen Wispr.")
    }
}

@Test @MainActor func missingAudioOverridesBothEnginesAndPermission() async {
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    let result = await Dictation.record(AsyncStream { $0.finish() },
        primary: Fixture(id: "wispr-flow", unavailable: .timeout),
        local: Fixture(id: "apple-local", appleFailure: .permissionDenied))
    let missing = result.resolved(audioEndedAt: 0)
    #expect(missing.issue == "No audio was recorded — check your microphone.")
    #expect(TakeReport.published(folder: folder, copied: false, transcript: missing)
        == .noSpeech(folder: folder, copied: false, reason: "No audio was recorded — check your microphone."))
    #expect(result.resolved(audioEndedAt: nil).issue == "Allow Speech Recognition in System Settings.")
}

@Test @MainActor func oneActionableReasonWithRecordedAudio() async {
    for (failure, reason) in [
        (FlowFailure.stopped, "Wispr isn’t running — open Wispr."),
        (.signedOut, "Wispr is signed out — sign in to Wispr."),
        (.timeout, "Wispr took too long — try again.")
    ] {
        let result = await Dictation.record(AsyncStream { stream in
            stream.yield(.init(samples: [0.4], startTime: 0))
            stream.finish()
        }, primary: Fixture(id: "wispr-flow", unavailable: failure),
           local: Fixture(id: "apple-local", empty: true))
        #expect(result.resolved(audioEndedAt: nil).issue == reason)
        #expect(result.resolved(audioEndedAt: 0).issue == "No audio was recorded — check your microphone.")
    }
    let empty = await Dictation.record(AsyncStream { $0.finish() }, primary: nil,
        local: Fixture(id: "apple-local", empty: true))
    #expect(empty.resolved(audioEndedAt: 1).issue == "Apple returned no text — try speaking closer to the microphone.")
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
    for failure in [FlowFailure.stopped, .signedOut, .busy, .timeout, .historyUnavailable] {
        let result = await Dictation.record(AsyncStream { $0.finish() },
            primary: Fixture(id: "wispr-flow", unavailable: failure), local: Fixture(id: "apple-local"))
        let transcript = result.resolved(audioEndedAt: nil)
        #expect(transcript.issue == failure.guidance(usedApple: true))
        #expect(transcript.engine == "apple-local")
        let folder = URL.temporaryDirectory
        #expect(TakeReport.published(folder: folder, copied: true, transcript: transcript)
            == .saved(folder: folder, copied: true))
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
