import AppKit
import AVFoundation
import SQLite3
@testable import Recording
import Testing
@testable import App
@testable import Capture
@testable import Wispr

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
    let failure = Outbox(board, commit: { _ in false }).open()
    #expect(throws: TakeFailure.self) { try failure.copy("lost") }
    #expect(board.string(forType: .string) == "before")
    let publication = Outbox(board).open()
    board.clearContents()
    #expect(board.setString("new", forType: .string))
    #expect(throws: TakeFailure.self) { try publication.copy("late") }
    #expect(board.string(forType: .string) == "new")
    let race = Outbox(board, commit: { _ in
        board.clearContents()
        board.setString("newest", forType: .string)
        return false
    }).open()
    #expect(throws: TakeFailure.self) { try race.copy("lost") }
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
    let deadline = ContinuousClock.now + .seconds(8)
    while !Overview.isCurrent(folder), .now < deadline {
        try await Task.sleep(for: .milliseconds(20))
    }
    #expect(Overview.isCurrent(folder))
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


@Test @MainActor func filterOnlyOwnsOneMatchingHelperKeyPair() {
    let take = FlowPaste(pid: 17)
    take.follow()
    #expect(!FlowPaste.filter(18, down: true))
    #expect(FlowPaste.filter(17, down: true))
    #expect(take.seen)
    #expect(FlowPaste.filter(17, down: false))
    take.follow()
    #expect(!FlowPaste.filter(17, down: true))
    let cancelled = FlowPaste(pid: 17)
    cancelled.follow()
    cancelled.retire()
    WisprFlow.nextGesture()
    #expect(!cancelled.currentGesture)
    cancelled.follow()
    #expect(!FlowPaste.filter(17, down: true))
}

@Test func silenceIsTerminalAndRawSpeechWaitsForFormatting() {
    #expect(FlowRow(status: "raw_transcript", formatted: nil, raw: "").result == "")
    #expect(FlowRow(status: "no_audio", formatted: nil, raw: nil).result == "")
    #expect(FlowRow(status: "raw_transcript", formatted: nil, raw: "words").result == nil)
    #expect(FlowRow(status: "formatted", formatted: " Hello. ", raw: "hello").result == "Hello.")
    #expect(FlowRow(status: "processing", formatted: "", raw: "").result == nil)
}

@Test @MainActor func singleMessageForSpokenAndSilentTakes() {
    let folder = URL(filePath: "/tmp/take")
    let suffix = Library.paste("", folder: folder)
    #expect(Library.paste("Hello", folder: folder) == "Hello" + "\n" + suffix)
    #expect(Library.paste("", folder: folder) == suffix)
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
    #expect(Delivery.matchesDictation(history, history: history))
    #expect(Delivery.matchesDictation("make the button purple ", history: history))
    #expect(Delivery.matchesDictation(" make the button purple ", history: history))
    #expect(!Delivery.matchesDictation("  make the button purple ", history: history))
    #expect(!Delivery.matchesDictation("Make the Button purple", history: history))
    #expect(!Delivery.matchesDictation("Make the button purple.", history: history))
    #expect(!Delivery.matchesDictation("make the button red", history: history))
    #expect(!Delivery.matchesDictation("", history: ""))
    #expect(!Delivery.matchesDictation(nil, history: ""))
}

@Test @MainActor func restoreTemporaryClipboardValuesButKeepNewCopies() {
    let message = Library.paste("Hello", folder: URL(filePath: "/tmp/test"))
    func repair(_ value: String?) -> Bool {
        Delivery.shouldRestore(value, empty: false, previous: "old", text: "Hello", message: message)
    }
    #expect(repair("old"))
    #expect(repair("hello "))
    #expect(!repair(message))
    #expect(!repair("unrelated"))
    #expect(!repair(nil))
}

@Test func aHoldBelongsToTheFunctionPressAndNeverToAnOlderSession() {
    let press = Date(timeIntervalSince1970: 100)
    let active = FlowPreferences.Session(uuid: "held", startTimestamp: 100_035)
    #expect(FlowSession(active, firstFn: press)?.origin == .pushToTalk)
    #expect(FlowSession(active, firstFn: nil) == nil)
    #expect(FlowSession(active, firstFn: press.addingTimeInterval(1)) == nil)
    #expect(FlowSession(active, firstFn: nil, link: press)?.origin == .handsFree)
}

@Test func aRecordingStopsADictationAtMostOnceAndOnlyWithinItsRights() throws {
    let press = Date(timeIntervalSince1970: 100)
    let active = FlowPreferences.Session(uuid: "ours", startTimestamp: 100_035)
    let held = try #require(FlowSession(active, firstFn: press))
    let linked = try #require(FlowSession(active, firstFn: nil, link: press))
    let joined = FlowSession(joining: try #require(WisprFlow.HandsFreeSession(active, since: press)))
    func stops(_ session: FlowSession, joined: Bool = false, relayed: Bool = false, after ending: Claim.Ending) -> Bool {
        var claim = Claim(joined: joined)
        if relayed { claim.relayedLock() }
        let endings = [claim.end(ending), claim.end(.stopped)]
        #expect(endings == [true, false])
        // Wispr can name the session only after the recording ended, or replace it.
        let unknown = claim.authorizeStop(active: "ours")
        claim.identify(session)
        let refused = [unknown, claim.authorizeStop(active: "replacement"), claim.authorizeStop(active: nil)]
        #expect(refused == [false, false, false])
        let allowed = claim.authorizeStop(active: "ours")
        let repeated = claim.authorizeStop(active: "ours")
        #expect(!repeated)
        return allowed
    }
    for ending in [Claim.Ending.escaped, .slipped, .failed] {
        #expect(!stops(held, after: ending))
        #expect(!stops(joined, joined: true, after: ending))
        #expect(stops(linked, after: ending))
        #expect(stops(held, relayed: true, after: ending))
    }
    #expect(stops(held, after: .stopped))
    #expect(stops(joined, joined: true, after: .stopped))
}

@MainActor private final class ScratchEditor: PasteTarget {
    var changed = false
    var stillFocused = true
    var insertions = [String]()
    var confirm: () -> Bool = { true }
    func paste(_ insertion: String, log: TakeLog) async -> Insertion {
        insertions.append(insertion)
        return confirm() ? .seen : .posted
    }
}

@Test @MainActor func droppedDictationTypesLocalWordsButPendingDictationCanStillPaste() async throws {
    let folder = URL(filePath: "/tmp/take")
    let suffix = Library.paste("", folder: folder)
    let full = "Local words\n" + suffix
    let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    var db: OpaquePointer?
    try #require(sqlite3_open(file.path, &db) == SQLITE_OK)
    defer { sqlite3_close(db) }
    let setup = """
        CREATE TABLE History(transcriptEntityId TEXT PRIMARY KEY, status TEXT, formattedText TEXT, asrText TEXT);
        INSERT INTO History(transcriptEntityId) VALUES ('dropped');
        """
    try #require(sqlite3_exec(db, setup, nil, nil, nil) == SQLITE_OK)
    let history = try WisprHistory(file: file)
    let blank = try #require(try await history.row(for: "dropped"))
    #expect(blank.status == nil)
    let missing = try await history.row(for: "missing")
    #expect(missing == nil)
    let cases: [(FlowRow?, Bool, [String])] = [
        (.init(status: "error", formatted: nil, raw: nil), false, [full]),
        (.init(status: "dismissed", formatted: nil, raw: nil), false, [full]),
        (.init(status: "no_audio", formatted: nil, raw: nil), false, [full]),
        (.init(status: "formatted", formatted: "Words", raw: nil), true, []),
        (blank, false, []),
        (missing, false, []),
        (.init(status: "processing", formatted: nil, raw: nil), false, []),
        (.init(status: "raw_transcript", formatted: "", raw: ""), false, [full]),
        (.init(status: "raw_transcript", formatted: nil, raw: ""), false, [])
    ]
    for (row, changed, expected) in cases {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let editor = ScratchEditor()
        editor.changed = changed
        let flow = WisprFlow()
        flow.insertion = .pending
        flow.insertion.observe(row)
        let delivered = try await Outbox(board).open(target: editor).deliver(
            text: "Local words", folder: folder, flow: flow, autoPaste: true, log: TakeLog())
        #expect(editor.insertions == expected)
        #expect(delivered == (expected.isEmpty ? .copied : .pasted))
        #expect(board.string(forType: .string) == full)
    }
}

@Test @MainActor func nonTextCopyAndChangedEditorAreNeverOverwritten() async throws {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let folder = URL(filePath: "/tmp/take")
    let editor = ScratchEditor()
    let pending = Outbox(board).open(target: editor)
    board.clearContents()
    let data = Data([1, 2, 3])
    #expect(board.setData(data, forType: .png))
    await #expect(throws: TakeFailure.self) {
        try await pending.deliver(text: "words", folder: folder, flow: nil, autoPaste: true, log: TakeLog())
    }
    #expect(board.data(forType: .png) == data)
    for changed in [true, false] {
        editor.changed = changed
        editor.stillFocused = changed
        let delivered = try await Outbox(board).open(target: editor).deliver(
            text: "words", folder: folder, flow: nil, autoPaste: true, log: TakeLog())
        #expect(delivered == .copied)
        #expect(board.string(forType: .string) == Library.paste("words", folder: folder))
    }
    #expect(editor.insertions.isEmpty)
}

@Test @MainActor func richWisprListUsesThePlainTextFromTheSameSession() async throws {
    let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    var db: OpaquePointer?
    try #require(sqlite3_open(file.path, &db) == SQLITE_OK)
    defer { sqlite3_close(db) }
    let setup = """
        CREATE TABLE History(transcriptEntityId TEXT PRIMARY KEY, status TEXT, formattedText TEXT, asrText TEXT, pastedText TEXT);
        INSERT INTO History VALUES ('current','formatted','<ul><li>Move it</li></ul>',NULL,'- Move it ');
        INSERT INTO History VALUES ('later','formatted','Other',NULL,'Other');
        """
    try #require(sqlite3_exec(db, setup, nil, nil, nil) == SQLITE_OK)
    let history = try WisprHistory(file: file)
    let row = try await history.row(for: "current")
    let text = try #require(row?.result)
    #expect(text == "- Move it")
    #expect(Delivery.matchesDictation("- Move it ", history: text))
    #expect(!Delivery.matchesDictation("Other", history: text))
}

@Test @MainActor func onlyTheLatestRequestMayWriteAndEscapeIsNotAFailure() async throws {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    board.clearContents()
    let outbox = Outbox(board)
    let folder = URL(filePath: "/tmp/take")
    let older = outbox.open()
    let newer = outbox.open()
    #expect(throws: TakeFailure.changed) { try older.copy("older") }
    try newer.copy("newer")
    #expect(board.string(forType: .string) == "newer")

    // Escape lands during the last check before the paste.
    let editor = CheckedEditor()
    let stopped = outbox.open(target: editor)
    editor.onCheck = { stopped.withdraw() }
    let receipt = try await stopped.deliver(text: "words", folder: folder, flow: nil, autoPaste: true, log: TakeLog())
    #expect(receipt == .withheld)
    #expect(!editor.pasted)
}

@MainActor private final class CheckedEditor: PasteTarget {
    var onCheck: () -> Void = {}
    var pasted = false
    let stillFocused = true
    var changed: Bool { onCheck(); return false }
    func paste(_ insertion: String, log: TakeLog) async -> Insertion {
        pasted = true
        return .seen
    }
}

@Test @MainActor func newerCopyWinsAtCommitAndDuringEditorVerification() async throws {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let folder = URL(filePath: "/tmp/take")
    let editor = ScratchEditor()
    func replaceClipboard() -> Bool {
        board.clearContents()
        return board.setString("new copy", forType: .string)
    }
    let conflict = Outbox(board, commit: { _ in replaceClipboard() }).open(target: editor)
    await #expect(throws: TakeFailure.changed) {
        try await conflict.deliver(text: "Words", folder: folder, flow: nil, autoPaste: true, log: TakeLog())
    }
    #expect(editor.insertions.isEmpty)
    editor.confirm = {
        #expect(replaceClipboard())
        return false
    }
    let delivery = Outbox(board).open(target: editor)
    await #expect(throws: TakeFailure.changed) {
        try await delivery.deliver(text: "Words", folder: folder, flow: nil, autoPaste: true, log: TakeLog())
    }
    #expect(editor.insertions == [Library.paste("Words", folder: folder)])
    #expect(board.string(forType: .string) == "new copy")
}

@Test @MainActor func wisprRestoresScreenshotAfterDictation() {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    func image(_ bytes: [UInt8]) {
        board.clearContents()
        #expect(board.setData(Data(bytes), forType: .png))
    }
    image([1, 2])
    let delivery = Outbox(board).open()
    board.clearContents()
    #expect(board.setString("Hello?\u{a0}", forType: .string))
    #expect(Delivery.matchesDictation(board.string(forType: .string), history: "Hello?"))
    #expect(!Delivery.matchesDictation("Hello?\u{a0} ", history: "Hello?"))
    image([1, 2])
    #expect(delivery.matchesPrevious(nil))
    image([1, 3])
    #expect(!delivery.matchesPrevious(nil))
    board.clearContents()
    #expect(board.setData(Data([1, 2]), forType: .pdf))
    #expect(!delivery.matchesPrevious(nil))
}

@Test @MainActor func clipboardClearAndFillShareOneRevision() throws {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    board.clearContents()
    board.setString("before", forType: .string)
    let delivery = Outbox(board).open()
    try delivery.copy("message")
    let version = board.changeCount
    func check(_ owned: Int) -> Int? {
        delivery.checkClipboard(owned: owned, text: "dictation", message: "message", log: TakeLog())
    }
    let cleared = board.clearContents()
    #expect(check(version) == version)
    #expect(board.setString("before", forType: .string))
    #expect(board.changeCount == cleared)
    let restored = try #require(check(version))
    #expect(board.string(forType: .string) == "message")
    board.clearContents()
    board.setString("new user copy", forType: .string)
    #expect(check(restored) == nil)
    #expect(board.string(forType: .string) == "new user copy")
}

@Test @MainActor func handsFreeHandoffBelongsToOneScreenStart() throws {
    let intent = HandsFreeIntent { press in
        WisprFlow.HandsFreeSession(.init(uuid: "original", startTimestamp: press.timeIntervalSince1970 * 1_000),
                                   since: press)
    }
    intent.pressedFunction()
    #expect(!intent.accept(at: 1))
    #expect(intent.observe())
    // No suspension between Space and Control. The first lookup may be at release.
    #expect(intent.accept(at: 2))
    #expect(intent.consume(at: 2) != nil)
    #expect(intent.consume(at: 2) == nil)
    #expect(intent.observe())
    #expect(intent.accept(at: 3))
    #expect(intent.consume(at: 4) == nil)
    #expect(intent.observe())
    intent.reset()
    #expect(!intent.accept(at: 5))
}

/// Both chains were read from AVFoundation on a full disk image.
@Test func aFullDiskIsNamedHoweverItArrives() throws {
    let folder = FileManager.default.temporaryDirectory
    let filled = NSError(domain: "AVFoundationErrorDomain", code: -11807)
    let wrapped = NSError(domain: "Other", code: 1, userInfo: [
        NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(ENOSPC))])
    for error in [filled, wrapped] {
        guard case CaptureError.diskFull = CaptureError.naming(error, savingIn: folder) else {
            Issue.record("\(error)"); continue
        }
    }
    let other = CaptureError.naming(CaptureError.streamStopped, savingIn: folder)
    guard case CaptureError.streamStopped = other else { Issue.record("\(other)"); return }
}
