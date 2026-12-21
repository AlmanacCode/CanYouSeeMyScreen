import AppKit
import AVFoundation
@testable import Recording
import Testing
@testable import App
@testable import Capture
@testable import Transcription

private func fixture(_ reason: String?) -> Recording {
    var manifest = Manifest(date: Date(), duration: 1, width: 1280, height: 720)
    manifest.interruption = reason
    return Recording(manifest: manifest, transcript: .init(text: "", words: []),
                     events: Events(pointer: [], clicks: [], strokes: []))
}

@Test @MainActor func publicationFailurePreservesMovie() async throws {
    let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let writer = try Writer(root: root)
    let bytes = Data([4, 5, 6])
    try bytes.write(to: writer.movie)
    try FileManager.default.createDirectory(at: writer.movie.deletingLastPathComponent().appending(path: RecordingFile.manifest.rawValue),
                                            withIntermediateDirectories: false)
    var take = Take.recording
    do {
        _ = try await take.finish(cancel: false, stop: { _ in CaptureResult() }, discard: writer.discard) { _ in
            try writer.publish(fixture(nil))
        }
        Issue.record("Publication should fail.")
    } catch {
        guard case .durable = take else { Issue.record("Lost the movie checkpoint."); return }
        #expect(try Data(contentsOf: writer.movie) == bytes)
    }
}

@Test @MainActor func interruptedTakesPublishAndOnlyCancellationDiscards() async throws {
    let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    for reason in ["Sleep", "Display change", "Quit", "Secure input", "Stream failed", "Microphone disconnected"] {
        let writer = try Writer(root: root)
        try Data([1]).write(to: writer.movie)
        var take = Take.recording
        let folder = try await take.finish(cancel: false, stop: { discard in
            #expect(!discard)
            var result = CaptureResult()
            result.interruption = reason
            return result
        }, discard: writer.discard) { info in
            try writer.publish(fixture(info.interruption))
        }
        let saved = try #require(folder)
        #expect(try Reader().read(saved).manifest.interruption == reason)
    }
    let writer = try Writer(root: root)
    try Data([1]).write(to: writer.movie)
    var take = Take.recording
    let folder = try await take.finish(cancel: true, stop: { _ in throw CaptureError.empty },
                                       discard: writer.discard) { _ in throw CaptureError.writerFailed }
    #expect(folder == nil)
    #expect(!FileManager.default.fileExists(atPath: writer.movie.path))
}

@Test @MainActor func lostWriterCallbackDoesNotDiscardOrWaitForever() async throws {
    let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let writer = try Writer(root: root)
    try Data([1]).write(to: writer.movie)
    var take = Take.recording
    var callback: PendingCapture<CaptureResult>?
    do {
        _ = try await take.finish(cancel: false, stop: { _ in
            try await captureDeadline("finish movie", timeout: .milliseconds(5)) { callback = $0 }
        }, discard: writer.discard) { _ in throw CaptureError.empty }
        Issue.record("Writer deadline did not fire.")
    } catch CaptureError.captureTimeout("finish movie") {
        #expect(callback?.resolve(.success(CaptureResult())) == false)
        #expect(FileManager.default.fileExists(atPath: writer.movie.path))
    }
}

@Test @MainActor func clipboardRollbackAndNewerCopies() throws {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    board.clearContents()
    #expect(board.setString("before", forType: .string))
    let failure = RecordingPaste(board) { _ in false }
    #expect(throws: TakeFailure.self) { try failure.publish("lost") }
    #expect(board.string(forType: .string) == "before")
    let publication = RecordingPaste(board)
    board.clearContents()
    #expect(board.setString("new", forType: .string))
    #expect(throws: TakeFailure.self) { try publication.publish("late") }
    #expect(board.string(forType: .string) == "new")
    let race = RecordingPaste(board) { _ in
        board.clearContents()
        board.setString("newest", forType: .string)
        return false
    }
    #expect(throws: TakeFailure.self) { try race.publish("lost") }
    #expect(board.string(forType: .string) == "newest")
}

@Test func smallerSettingsLowerVideoBudget() {
    #expect(Settings(resolution: .fullHD).bitRate == 8_000_000)
    #expect(Settings().bitRate < Settings(resolution: .fullHD).bitRate)
    #expect(Settings(rate: .low).bitRate < Settings().bitRate)
}

@Test func fragmentedMovieSurvivesMissingFinishAndLaunchRecovery() async throws {
    let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let writer = try Writer(root: root)
    let settings = Settings(resolution: .hd, rate: .low)
    let movie = try Movie(url: writer.movie, settings: settings) { _, _ in }
    // Experimental writer configuration. Production keeps ordinary MP4.
    #expect(!movie.writer.movieFragmentInterval.isValid)
    movie.writer.movieFragmentInterval = CMTime(seconds: 1, preferredTimescale: 600)
    try movie.begin(.zero)
    movie.audio?.markAsFinished()
    for index in 0..<75 {
        let deadline = ContinuousClock.now + .seconds(2)
        while !movie.video.isReadyForMoreMediaData && .now < deadline {
            try await Task.sleep(for: .milliseconds(2))
        }
        var image: CVPixelBuffer?
        let pool = try #require(movie.pixels.pixelBufferPool)
        let status = CVPixelBufferPoolCreatePixelBuffer(nil, pool, &image)
        #expect(status == kCVReturnSuccess)
        let buffer = try #require(image)
        CVPixelBufferLockBaseAddress(buffer, [])
        memset(CVPixelBufferGetBaseAddress(buffer), Int32(index), CVPixelBufferGetDataSize(buffer))
        CVPixelBufferUnlockBaseAddress(buffer, [])
        movie.frame(buffer, at: CMTime(value: Int64(index), timescale: settings.fps))
        if let error = movie.error { throw error }
    }
    // Snapshot the bytes before finishWriting, like an abrupt process exit.
    do {
        let abandoned = try Writer(root: root)
        try FileManager.default.copyItem(at: writer.movie, to: abandoned.movie)
    }
    movie.video.markAsFinished()
    await movie.writer.finishWriting()
    #expect(movie.writer.status == .completed)
    let remainder = try await Take.playableRemainder(writer.movie, after: CaptureError.writerFailed)
    #expect(remainder.recoveredDuration != nil)
    #expect(remainder.interruption != nil)
    let recovered = try await Library.recover(root: root)
    #expect(recovered.count == 1)
    let folder = try #require(recovered.first)
    #expect(try Reader().read(folder).manifest.interruption != nil)
    for url in [writer.movie, folder.appending(path: RecordingFile.movie.rawValue)] {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration)
        #expect(duration.seconds >= 1)
        _ = try await AVAssetImageGenerator(asset: asset).image(at: CMTime(seconds: 0.5, preferredTimescale: 600))
        let tracks = try await asset.loadTracks(withMediaType: .video)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: try #require(tracks.first), outputSettings: nil)
        reader.add(output)
        #expect(reader.startReading())
        #expect(output.copyNextSampleBuffer() != nil)
        reader.cancelReading()
    }
    #expect(try await Library.recover(root: root).isEmpty)
    let readme = folder.appending(path: RecordingFile.readme.rawValue)
    let deadline = ContinuousClock.now + .seconds(8)
    while try !String(contentsOf: readme, encoding: .utf8).contains("index ready"), .now < deadline {
        try await Task.sleep(for: .milliseconds(20))
    }
    #expect(try String(contentsOf: readme, encoding: .utf8).contains("index ready"))
}

@Test @MainActor func streamFailuresReleaseAdmissionAndKeepLateManifestReasons() async throws {
    let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let recorder = Recorder()
    for timeout in [false, true] {
        let writer = try Writer(root: root)
        try Data([1]).write(to: writer.movie)
        let id = try Take.directoryID(writer.movie.deletingLastPathComponent())
        let folder = try writer.publish(fixture("The microphone disconnected."))
        recorder.retire {
            if !timeout { throw CaptureError.streamStopped }
            try await captureDeadline("stop stream", timeout: .milliseconds(5)) { (_: PendingCapture<Void>) in }
        }
        #expect(!recorder.available)
        let shutdown = try #require(recorder.shutdown)
        try await Take.finishManifest(in: folder, identity: id, late: "The app quit during recording.", shutdown: shutdown)
        #expect(recorder.available)
        let manifest = try Reader().read(folder).manifest
        let stop = timeout ? "Screen capture took too long to close." : "Screen capture did not close normally."
        #expect(manifest.interruption == "The microphone disconnected. The app quit during recording. " + stop)
    }
    recorder.retire {}
    #expect(await recorder.shutdown?.value == nil)
    #expect(recorder.available)
}


@Test @MainActor func onlyCopyModeSuppressesTheMatchingHelper() {
    for suppress in [true, false] {
        let take = FlowPaste(pid: 17, suppress: suppress)
        take.follow()
        #expect(!FlowPaste.filter(18, down: true))
        #expect(FlowPaste.filter(17, down: true) == suppress)
        #expect(take.seen)
        #expect(FlowPaste.filter(17, down: false) == suppress)
        #expect(!FlowPaste.filter(17, down: true))
        take.follow()
        WisprFlow.nextGesture()
        #expect(!FlowPaste.filter(17, down: true))
    }
}

@Test func silenceIsTerminalAndRawSpeechWaitsForFormatting() {
    #expect(FlowRow(status: "raw_transcript", formatted: nil, raw: "").result == "")
    #expect(FlowRow(status: "no_audio", formatted: nil, raw: nil).result == "")
    #expect(FlowRow(status: "raw_transcript", formatted: nil, raw: "words").result == nil)
    #expect(FlowRow(status: "formatted", formatted: " Hello. ", raw: "hello").result == "Hello.")
    #expect(FlowRow(status: "processing", formatted: "", raw: "").result == nil)
}

@Test @MainActor func completeClipboardAndOnlyMissingTextAtCursor() {
    let folder = URL(filePath: "/tmp/take")
    let suffix = Library.paste("", folder: folder)
    for auto in [false, true] {
        for wispr in [false, true] {
            let plan = RecordingPaste.Plan(text: "Hello", folder: folder, wisprInserted: wispr, autoPaste: auto)
            #expect(plan.clipboard == "Hello" + suffix)
            #expect(plan.insertion == (auto ? (wispr ? suffix : plan.clipboard) : nil))
            let silent = RecordingPaste.Plan(text: "", folder: folder, wisprInserted: wispr, autoPaste: auto)
            #expect(silent.clipboard == String(suffix.dropFirst()))
            #expect(silent.insertion == (auto ? silent.clipboard : nil))
        }
    }
}

@Test @MainActor func unavailableTakeReportsOnce() {
    let coordinator = Coordinator()
    var reports = [TakeReport]()
    coordinator.report = { reports.append($0) }
    coordinator.handle(.down)
    coordinator.handle(.up)
    #expect(reports == [.failed(TakeFailure.access.localizedDescription)])
}

@Test @MainActor func wisprAdaptsOnlyTheInitialAndTrailingSpace() {
    let history = "Make the button purple"
    #expect(RecordingPaste.matchesDictation(history, history: history))
    #expect(RecordingPaste.matchesDictation("make the button purple ", history: history))
    #expect(!RecordingPaste.matchesDictation("Make the Button purple", history: history))
    #expect(!RecordingPaste.matchesDictation("Make the button purple.", history: history))
    #expect(!RecordingPaste.matchesDictation("make the button red", history: history))
    #expect(!RecordingPaste.matchesDictation("", history: ""))
    #expect(!RecordingPaste.matchesDictation(nil, history: ""))
}

@Test @MainActor func restoreTemporaryClipboardValuesButKeepNewCopies() {
    let plan = RecordingPaste.Plan(text: "Hello", folder: URL(filePath: "/tmp/test"),
                                   wisprInserted: true, autoPaste: true)
    func repair(_ value: String?) -> Bool {
        RecordingPaste.shouldRestore(value, empty: false, previous: "old", text: "Hello", plan: plan)
    }
    #expect(repair("old"))
    #expect(repair(plan.insertion))
    #expect(repair("hello "))
    #expect(!repair(plan.clipboard))
    #expect(!repair("unrelated"))
    #expect(!repair(nil))
}

@Test func timelineLabelsEstimatedSentencesAndKeepsTimedWords() {
    var take = fixture(nil)
    take.transcript.text = "Go. Further. Stop."
    take.transcript.words = Dictation.align(take.transcript.text, to: [
        .init(text: "Go.", start: 0.1, end: 0.1),
        .init(text: "Further.", start: 0.1, end: 0.1),
        .init(text: "Stop.", start: 11, end: 12)
    ], duration: 12)
    let readme = take.readme()
    #expect(readme.contains("0.00s · speech (estimated) · Go."))
    #expect(readme.contains("3.00s · speech (estimated) · Further."))
    #expect(readme.contains("11.00s · speech · Stop."))
}

@Test func sessionMatchesOnlyTheFnPressThatStartedIt() {
    let fn = Date(timeIntervalSince1970: 123)
    let session = FlowPreferences.Session(uuid: "A", startTimestamp: 123_170)
    #expect(session.matches(fn))
    #expect(!session.matches(nil))
    #expect(!session.matches(fn.addingTimeInterval(-5)))
    #expect(!session.matches(fn.addingTimeInterval(1)))
}

@Test func naturalFnReleaseOnlyForAnAdoptedSlip() {
    let slip = TakeEnding(duration: 0.04, locked: false, cancelled: false)
    let cancel = TakeEnding(duration: 0.04, locked: false, cancelled: true)
    #expect(slip == .tooShort)
    #expect(cancel == .cancel)
    #expect(WisprFlow.endsOnRelease(adopted: true, slip: slip == .tooShort))
    #expect(!WisprFlow.endsOnRelease(adopted: true, slip: cancel == .tooShort))
    #expect(!WisprFlow.endsOnRelease(adopted: false, slip: true))
}
