import struct Recording.Word
import enum Recording.RecordingFile
import Foundation
import Testing
@testable import Transcription
@testable import Wispr
@testable import App

private struct Fixture: TranscriptionEngine {
    enum Failure: Error { case prepare, start, finish }
    let id: String
    var failure: Failure?
    var unavailable: FlowFailure?
    var gate: AsyncStream<Void>?
    var appleFailure: TranscriptionError?
    var empty = false
    var partialEnd: Double?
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
            if let end = engine.partialEnd {
                var transcript = Transcript(text: "first words", words: [], engine: engine.id, locale: "en")
                transcript.partial = true
                transcript.partialEnd = end
                return transcript
            }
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
    let result = await Dictation.record(AsyncStream { $0.finish() },
        primary: Fixture(id: "wispr-flow", unavailable: .timeout),
        local: Fixture(id: "apple-local", appleFailure: .permissionDenied))
    let missing = result.resolved(audioEndedAt: 0)
    #expect(missing.issue == "No audio was recorded — check your microphone.")
    #expect(result.resolved(audioEndedAt: nil).issue == "Allow Speech Recognition in System Settings.")
}

@Test @MainActor func oneActionableReasonWithRecordedAudio() async {
    for (failure, reason) in [
        (FlowFailure.stopped, "Wispr isn’t running — open Wispr."),
        (.signedOut, "Wispr is signed out — sign in to Wispr."),
        (.timeout, "Wispr took too long — check Wispr’s history.")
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
    #expect(empty.resolved(audioEndedAt: 1).issue == nil)
}

@Test @MainActor func alignmentPreservesWisprSpellingAndEstimatesMissingWords() {
    let words = Dictation.align("Now move the blue icon here!", to: [
        .init(text: "Move", start: 1, end: 2),
        .init(text: "a", start: 2, end: 3),
        .init(text: "icon", start: 4, end: 5)
    ], duration: 6)
    #expect(words.map(\.text) == ["Now", "move", "the", "blue", "icon", "here!"])
    #expect(words.map(\.start) == [0, 1, 2, 20.0 / 7, 4, 5])
    #expect(words.map(\.end) == [1, 2, 20.0 / 7, 4, 5, 6])
    #expect(words.map(\.interpolated) == [true, false, true, true, false, true])
    let estimated = Dictation.align("Hi. Longer.", to: [
        .init(text: "Hi.", start: 0.1, end: 0.1)
    ], duration: 10)
    #expect(estimated.map(\.start) == [0, 3])
    #expect(estimated.allSatisfy { $0.interpolated == true })
}

@Test @MainActor func fallbackReasonsAreVisibleAndSaved() async {
    for failure in [FlowFailure.stopped, .signedOut, .empty, .timeout, .historyUnavailable] {
        let result = await Dictation.record(AsyncStream { $0.finish() },
            primary: Fixture(id: "wispr-flow", unavailable: failure), local: Fixture(id: "apple-local"))
        let transcript = result.resolved(audioEndedAt: nil)
        #expect(transcript.issue == failure.guidance(usedApple: true))
        #expect(transcript.engine == "apple-local")
    }
}

@Test @MainActor func formattedTextReturnsBeforeLocalTimingAndFinalizesOnDisk() async throws {
    let gate = AsyncStream.makeStream(of: Void.self)
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder.appending(path: RecordingFile.data.rawValue), withIntermediateDirectories: true)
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
    let file = folder.appending(path: RecordingFile.transcript.rawValue)
    var initial = result.transcript
    initial.words = Dictation.align(initial.text, to: [], duration: 66)
    try JSONEncoder().encode(initial).write(to: file, options: .atomic)
    let builds = AsyncStream.makeStream(of: URL.self)
    gate.continuation.finish()
    try await result.finalize(in: folder, identity: Take.directoryID(folder)) { path in
        let data = try Data(contentsOf: path.appending(path: RecordingFile.transcript.rawValue))
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let words = try #require(json["words"] as? [[String: Any]])
        #expect(words.map { $0["interpolated"] as? Bool } == [true, false])
        #expect(words.map { $0["start"] as? Double } == [0, 1])
        #expect(words.map { $0["end"] as? Double } == [1, 2])
        builds.continuation.yield(path)
    }
    builds.continuation.finish()
    var iterator = builds.stream.makeAsyncIterator()
    #expect(await iterator.next() == folder)
}

@Test func untimedAppleRevisionKeepsEarlierWordTimes() {
    var timeline = SpeechTimeline()
    _ = timeline.receive([.init(text: "Move", start: 1, end: 2),
                          .init(text: "here", start: 3, end: 4)], offset: 60, final: false)
    _ = timeline.receive([.init(text: "move", start: 0, end: 0),
                          .init(text: "it", start: 0, end: 0),
                          .init(text: "here!", start: 0, end: 0)], offset: 60, final: true)
    #expect(timeline.resolved.map(\.start) == [61, 60, 63])
    #expect(timeline.resolved.map(\.end) == [62, 60, 64])
}

@Test func longWisprTranscriptOnlyEstimatesUnmatchedWords() {
    let tokens = (0..<190).map { "word\($0)" }
    let source = tokens.enumerated().compactMap { index, word -> Word? in
        if index < 175 && index.isMultiple(of: 5) { return nil }
        let time = Double(index) / 3
        return .init(text: word, start: time, end: time + 0.2)
    }
    let words = Dictation.align(tokens.joined(separator: " "), to: source, duration: 66)
    #expect(words.filter { $0.interpolated == true }.count == 35)
    #expect(words.filter { $0.interpolated == false }.map(\.start) == source.map(\.start))
}

@Test @MainActor func emptyWisprUsesTheEntireRecordingAndReportsRecoveredSpeech() async {
    let stream = AsyncStream<AudioChunk> { feed in
        for index in 0..<3 { feed.yield(.init(samples: [0.4], startTime: Double(index))) }
        feed.finish()
    }
    let result = await Dictation.record(stream, primary: Fixture(id: "wispr-flow", empty: true),
                                        local: Fixture(id: "apple-local")).resolved(audioEndedAt: nil)
    #expect(result.text == "3 chunks")
    #expect(result.issue == FlowFailure.empty.guidance(usedApple: true))
    let silent = await Dictation.record(AsyncStream { $0.finish() },
        primary: Fixture(id: "wispr-flow", empty: true), local: Fixture(id: "apple-local", empty: true))
    #expect(silent.resolved(audioEndedAt: nil).issue == nil)
}

@Test @MainActor func earlyWisprKeepsOnlyThePrefixWhenAppleCannotRecover() async {
    let wispr = Fixture(id: "wispr-flow", partialEnd: 10)
    func record(_ local: Fixture, joined: Bool = false) async -> Dictation.Result {
        let stream = AsyncStream<AudioChunk> { feed in
            feed.yield(.init(samples: [0.4], startTime: 61))
            feed.finish()
        }
        return await Dictation.record(stream, primary: wispr, local: local, joined: { joined })
    }
    let prefix = await record(Fixture(id: "apple-local", appleFailure: .permissionDenied)).resolved(audioEndedAt: nil)
    #expect(prefix.text == "first words")
    #expect(prefix.partial == true)
    #expect(prefix.words.last?.end == 10)
    #expect(prefix.words.allSatisfy { $0.interpolated == true })
    #expect(prefix.issue == "Wispr stopped early. Allow Speech Recognition in System Settings.")

    let complete = await record(Fixture(id: "apple-local")).resolved(audioEndedAt: nil)
    #expect(complete.text == "1 chunks")
    #expect(complete.partial != true)
    #expect(complete.issue == FlowFailure.interrupted.guidance(usedApple: true))

    // Talking began before the video. Apple never heard that part.
    let both = await record(Fixture(id: "apple-local"), joined: true)
    #expect(both.resolved(audioEndedAt: nil).text == "first words")
    #expect(await both.timings?.value.map(\.text) == ["1", "chunks"])
    #expect(both.incomplete)
    #expect(!(await record(Fixture(id: "apple-local"))).incomplete)
}
