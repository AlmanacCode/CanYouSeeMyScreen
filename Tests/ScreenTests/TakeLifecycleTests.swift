import AppKit
import AVFoundation
import Recording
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
    #expect(throws: RecordingPaste.Failure.self) { try failure.publish("lost") }
    #expect(board.string(forType: .string) == "before")
    let publication = RecordingPaste(board)
    board.clearContents()
    #expect(board.setString("new", forType: .string))
    #expect(throws: RecordingPaste.Failure.self) { try publication.publish("late") }
    #expect(board.string(forType: .string) == "new")
    let race = RecordingPaste(board) { _ in
        board.clearContents()
        board.setString("newest", forType: .string)
        return false
    }
    #expect(throws: RecordingPaste.Failure.self) { try race.publish("lost") }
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

@Test func savingWithoutCopyStillCompletesPractice() {
    for next in [Stage.tryReplay, .drawReplay, .handsStopped, .copied] {
        for copied in [false, true] {
            var flow = SetupFlow()
            flow.awaiting = next
            #expect(flow.savedLesson(copied: copied) == (next == .copied && !copied ? .pasted : next))
            #expect(flow.awaiting == nil)
            #expect(flow.savedLesson(copied: copied) == nil)
        }
    }
}

// Both tests drive the same process-wide helper key pair.
@Suite(.serialized) struct PasteOwnershipTests {
    @Test @MainActor func pasteRequiresOwnedUUIDOrExactConcealedResult() {
        #expect(FlowPaste.matches(owned: "A", active: "A", formatted: nil, concealed: nil))
        #expect(!FlowPaste.matches(owned: "A", active: "B", formatted: "same", concealed: "same"))
        #expect(!FlowPaste.matches(owned: "A", active: nil, formatted: nil, concealed: "other"))
        #expect(!FlowPaste.matches(owned: "A", active: nil, formatted: "result", concealed: "other"))
        #expect(FlowPaste.matches(owned: "A", active: nil, formatted: "result", concealed: "result"))
        let take = FlowPaste(pid: 42)
        take.follow("A")
        WisprFlow.nextGesture()
        #expect(!take.waiting)
        #expect(!WisprFlow.filterPaste(42, down: true))
    }

    @Test @MainActor func cachedHelperDecisionDefersClipboardWork() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let item = NSPasteboardItem()
        #expect(item.setString("owned", forType: .string))
        #expect(item.setData(Data(), forType: .init("org.nspasteboard.ConcealedType")))
        board.clearContents()
        #expect(board.writeObjects([item]))
        let take = FlowPaste(pid: 17, board: board)
        take.follow("owned-id")
        take.formatted("owned")
        take.refresh(nil)
        var callback: String?
        take.onAttempt = { _, text in callback = text }
        #expect(!FlowPaste.filter(18, down: true))
        #expect(FlowPaste.filter(17, down: true))
        #expect(callback == nil)
        #expect(take.attemptedAt == nil)
        #expect(FlowPaste.filter(17, down: false))
        #expect(!FlowPaste.filter(17, down: true))
        let end = ContinuousClock.now + .seconds(1)
        while callback == nil && .now < end { await Task.yield() }
        #expect(callback == "owned")
        #expect(take.attemptedAt == board.changeCount)
    }
}
