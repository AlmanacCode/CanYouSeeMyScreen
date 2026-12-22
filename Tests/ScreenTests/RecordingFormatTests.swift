import AVFoundation
import ImageIO
import Testing
@testable import Recording

private func flashMovie(_ url: URL) async throws {
    let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 320, AVVideoHeightKey: 180
    ])
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: 320, kCVPixelBufferHeightKey as String: 180
    ])
    writer.add(input)
    try #require(writer.startWriting())
    writer.startSession(atSourceTime: .zero)
    let pool = try #require(adaptor.pixelBufferPool)
    for i in 0..<20 {
        let deadline = ContinuousClock.now + .seconds(3)
        while !input.isReadyForMoreMediaData && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
        try #require(input.isReadyForMoreMediaData)
        var buffer: CVPixelBuffer?
        try #require(CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess)
        let frame = try #require(buffer)
        CVPixelBufferLockBaseAddress(frame, [])
        let base = try #require(CVPixelBufferGetBaseAddress(frame))
        memset(base, i == 10 ? 255 : 0, CVPixelBufferGetBytesPerRow(frame) * 180)
        CVPixelBufferUnlockBaseAddress(frame, [])
        try #require(adaptor.append(frame, withPresentationTime: CMTime(value: Int64(i), timescale: 10)))
    }
    input.markAsFinished()
    writer.endSession(atSourceTime: CMTime(value: 2, timescale: 1))
    await writer.finishWriting()
    try #require(writer.status == .completed)
}

private func readImage(_ url: URL) throws -> CGImage {
    let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
    return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
}

@Test func recordingFormatPublishAndReindex() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let writer = try Writer(root: root)
    try await flashMovie(writer.movie)
    let p = Point(time: 0, display: 1, x: 20, y: 30, width: 160, height: 90)
    var later = p
    later.time = 0.4
    var manifest = Manifest(date: Date(), duration: 2, width: 320, height: 180)
    manifest.interruption = "Display disconnected"
    let take = Recording(manifest: manifest,
                         transcript: Transcript(text: "Here. Stop.", words: [
                            Word(text: "Here", start: 0.1, end: 0.3), Word(text: "Stop", start: 0.5, end: 0.7)
                         ]),
                         events: Events(pointer: [p, later], clicks: [Click(point: later, button: 0, down: true)],
                                        strokes: [Stroke(points: [later])]))
    let folder = try writer.publish(take)
    let media = try Inspection(folder)
    #expect(media.take.events.pointer == [p])
    let context = try media.context(at: #require(media.matches("stop").first))
    #expect(context.times == [0, 0.4, 0.5, 2])
    #expect(context.summary.contains("Here. Stop."))
    #expect(context.summary.contains("Pointer samples: 1"))
    #expect(try media.context(at: 0.401).times == [0, 0.401, 2])
    let text = try Inspection.show(folder)
    #expect(text.contains("Frames are being prepared"))
    #expect(text.contains("0.100s · Here."))
    #expect(text.contains("Display disconnected"))
    let original = try Data(contentsOf: media.movie)
    try await Index.build(folder)
    let ready = try Inspection.show(folder)
    #expect(ready.contains("frames/000.450.png"))
    #expect(ready.contains("drew"))
    #expect(ready.contains("Mouse down · left 0.400s"))
    let frame = try readImage(folder.appending(path: "frames/000.450.png"))
    #expect(frame.height > 180)
    try await Index.build(folder)
    #expect(try Inspection.show(folder) == ready)
    #expect(try Data(contentsOf: media.movie) == original)
    let rect = CGRect(x: 10, y: 20, width: 80, height: 70)
    let paths = try await media.frames([0.45, 1.05], box: rect, plain: true)
    let crop = try readImage(paths[0])
    #expect(crop.width == 80 && crop.height == 70)
    #expect(try Data(contentsOf: paths[0]) != Data(contentsOf: paths[1]))
    let clip = try await media.clip(0.5...1.5)
    let length = try await AVURLAsset(url: clip).load(.duration)
    #expect(abs(length.seconds - 1) < 0.1)
    let names = Set(try FileManager.default.contentsOfDirectory(atPath: folder.path))
    #expect(names == ["recording.mp4", "README.md", "data", "frames"])
    #expect(Library.required.isSubset(of: names))
    #expect(names.isSubset(of: Library.known))
}

@Test func recordingFormatPointerFitsLetterboxedDisplay() {
    let point = Point(time: 0, display: 1, x: 100, y: 50, width: 800, height: 600)
    #expect(point.location(in: CGSize(width: 1920, height: 1080)) == CGPoint(x: 420, y: 90))
}

private func runInspector(_ args: [String], in folder: URL) throws -> String {
    let process = Process()
    process.executableURL = URL(filePath: ".build/debug/cysms").standardizedFileURL
    process.currentDirectoryURL = folder.deletingLastPathComponent()
    process.arguments = [folder.lastPathComponent] + args
    let output = Pipe()
    process.standardOutput = output
    try process.run()
    let bytes = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    try #require(process.terminationStatus == 0)
    return String(decoding: bytes, as: UTF8.self)
}

@Test func recordingFormatMigratesAndRebuildsAfterLateTimings() async throws {
    let manager = FileManager.default
    let root = manager.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? manager.removeItem(at: root) }
    let writer = try Writer(root: root)
    try await flashMovie(writer.movie)
    var speech = Transcript(text: "Try this", words: [
        Word(text: "Try", start: 0, end: 1, interpolated: true),
        Word(text: "this", start: 1, end: 2, interpolated: true)
    ])
    let p = Point(time: 0, display: 1, x: 40, y: 30, width: 320, height: 180)
    let folder = try writer.publish(Recording(
        manifest: Manifest(date: Date(), duration: 2, width: 320, height: 180),
        transcript: speech, events: Events(pointer: [p], clicks: [], strokes: [])))
    let data = folder.appending(path: "data")
    for child in try manager.contentsOfDirectory(at: data, includingPropertiesForKeys: nil) {
        try manager.moveItem(at: child, to: folder.appending(path: child.lastPathComponent))
    }
    try manager.removeItem(at: data)
    try Data("Try this\n".utf8).write(to: folder.appending(path: "transcript.txt"))
    try manager.createDirectory(at: folder.appending(path: ".cache"), withIntermediateDirectories: false)
    #expect(try Reader().read(folder).transcript == speech)
    #expect(try Set(manager.contentsOfDirectory(atPath: folder.path)) == ["README.md", "recording.mp4", "data"])
    #expect(manager.fileExists(atPath: data.appending(path: ".cache").path))
    #expect(try await Library.recover(root: root).isEmpty)
    let deadline = ContinuousClock.now + .seconds(8)
    while !Index.isComplete(folder), .now < deadline { try await Task.sleep(for: .milliseconds(10)) }
    try #require(Index.isComplete(folder))
    await Index.stop(folder)
    let old = try Inspection.show(folder)
    #expect(old.contains("brief flash"))
    #expect(try runInspector([], in: folder).contains("brief flash"))
    let previous = try IndexState.read(folder).rows.filter(\.hasFrame)
    let extra = folder.appending(path: "frames/999.999.png")
    try Data([42]).write(to: extra)
    // Hold a completed writer in the registry across the rewrite. The next build
    // must join it, notice the stale result and start a fresh writer.
    let finished = await Index.work.start(folder) {
        try #require(Index.isComplete(folder))
    }
    try await finished.value
    speech.words = [Word(text: "Try", start: 0, end: 0.1), Word(text: "this", start: 0.1, end: 0.3)]
    try JSONEncoder().encode(speech).write(to: data.appending(path: "transcript.json"), options: .atomic)
    #expect(!Index.isComplete(folder))
    try await Index.build(folder)
    let current = try Inspection.show(folder)
    #expect(current != old && current.contains("frames/000.200.png"))
    for row in previous { #expect(!manager.fileExists(atPath: folder.appending(path: row.path).path)) }
    #expect(try Data(contentsOf: extra) == Data([42]))
    let moved = root.appending(path: "Relative folder with spaces")
    try manager.moveItem(at: folder, to: moved)
    try await Index.build(folder)
    #expect(!manager.fileExists(atPath: folder.path))
    try manager.removeItem(at: moved.appending(path: "frames/000.200.png"))
    #expect(!Index.isComplete(moved))
    let overview = try runInspector([], in: moved)
    #expect(overview.contains("Try this"))
    #expect(Index.isComplete(moved))
    #expect(try runInspector(["find", "Try this"], in: moved).contains("0.000s match"))
    #expect(try runInspector(["frame", "#1"], in: moved).contains("000.200.png"))
    let crop = try runInspector(["frame", "0:01", "5,5,70,80", "--plain"], in: moved)
    let path = try #require(crop.split(separator: "\n").last)
    #expect(try readImage(URL(filePath: String(path))).width == 70)
}

@Test func inspectorUsesRecordingTimesAndLatestPointer() async throws {
    let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let writer = try Writer(root: root)
    try await flashMovie(writer.movie)
    let motion = Point(time: 0, display: 1, x: 40, y: 30, width: 320, height: 180)
    let click = Point(time: 0.400133, display: 1, x: 240, y: 90, width: 320, height: 180)
    let folder = try writer.publish(Recording(
        manifest: Manifest(date: Date(), duration: 1.9998, width: 320, height: 180),
        transcript: Transcript(text: "Here. Stop.", words: [
            Word(text: "Here", start: 0.1, end: 0.5), Word(text: "Stop", start: 0.5, end: 0.7)
        ]),
        events: Events(pointer: [motion], clicks: [Click(point: click, button: 0, down: true)], strokes: [])), subtitles: false)
    try await Index.build(folder)
    #expect(try runInspector(["clicks", "0..0.400"], in: folder).contains("0.400s left"))
    // Both times show the same black movie frame. The ring should move to the click.
    let media = try Inspection(folder)
    let detail = try await media.frames([0.2, 0.5], focus: true)
    #expect(try Data(contentsOf: detail[0]) != Data(contentsOf: detail[1]))
    #expect(try runInspector(["find", "Stop"], in: folder).contains("0.500s match Stop."))

    // The CLI displays the end as 2.000s. It must accept that value back.
    let output = try runInspector(["show", "0..2.000", "--json"], in: folder)
    struct View: Decodable { let files: [String]; let moments: [Evidence] }
    let view = try JSONDecoder().decode(View.self, from: Data(output.utf8))
    #expect(view.moments.first?.time == 0 && view.moments.last?.time == 1.9998)
    #expect(view.files.count == 1)
    #expect(try readImage(URL(filePath: view.files[0])).width <= 1920)

    try FileManager.default.removeItem(at: folder.appending(path: "recording.mp4"))
    #expect(try runInspector(["inspect"], in: folder).contains("Movie missing"))
}

@Test func recordingFormatStopWaitsForActiveWriter() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let (started, signal) = AsyncStream.makeStream(of: Bool.self)
    let finished = folder.appending(path: "finished")
    let writer = Task {
        _ = try await Index.work.run(folder) {
            signal.yield(true)
            do { try await Task.sleep(for: .seconds(5)) }
            catch is CancellationError {
                try Data().write(to: finished)
            }
        }
    }
    for await _ in started { break }
    await Index.stop(folder.appending(path: "."))
    #expect(FileManager.default.fileExists(atPath: finished.path))
    try await writer.value
}

@Test func subtitlesOffLeavesOnlyThePictureAndPointer() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let writer = try Writer(root: root)
    try await flashMovie(writer.movie)
    let p = Point(time: 0, display: 1, x: 80, y: 45, width: 160, height: 90)
    let folder = try writer.publish(Recording(
        manifest: Manifest(date: Date(), duration: 2, width: 320, height: 180),
        transcript: Transcript(text: "Here.", words: [Word(text: "Here", start: 0.1, end: 0.3)]),
        events: Events(pointer: [p], clicks: [], strokes: [])), subtitles: false)
    try await Index.build(folder)
    let media = try Inspection(folder)
    let row = try #require(try IndexState.read(folder).rows.first(where: \.hasFrame))
    let marked = folder.appending(path: row.path)
    let image = try readImage(marked)
    #expect(image.width == 320 && image.height == 180)
    // The ring around the pointer is still there.
    let plain = try await media.frames([row.time], plain: true)[0]
    #expect(try Data(contentsOf: marked) != Data(contentsOf: plain))
}

@Test func spokenWordsFallBackToSentencesWhenTimesAreEstimated() {
    func spoken(_ estimated: Bool?) -> [Word] {
        Recording(
            manifest: Manifest(date: Date(), duration: 4, width: 1, height: 1),
            transcript: Transcript(text: "One two. Three.", words: [
                Word(text: "One", start: 0, end: 1, interpolated: estimated),
                Word(text: "two", start: 1, end: 2, interpolated: estimated), Word(text: "Three", start: 3, end: 4),
            ]), events: Events(pointer: [], clicks: [], strokes: [])).spoken
    }
    #expect(spoken(nil).map(\.text) == ["One", "two.", "Three."])
    #expect(spoken(true).map(\.text) == ["One two.", "Three."])
    #expect(spoken(true).map(\.start) == [0, 3])
}

@Test func launchLeavesOrphanedTranscriptAndUnrecognizedStagingTreeIntact() async throws {
    let manager = FileManager.default
    let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? manager.removeItem(at: root) }
    let orphan = root.appending(path: ".pending-" + UUID().uuidString)
    let unknown = root.appending(path: ".pending-" + UUID().uuidString)
    try manager.createDirectory(at: orphan.appending(path: "data"), withIntermediateDirectories: true)
    try manager.createDirectory(at: unknown, withIntermediateDirectories: true)
    let transcript = orphan.appending(path: "data/transcript.json")
    let events = unknown.appending(path: "events.json")
    let bytes = Data("recover me".utf8)
    try bytes.write(to: transcript)
    try bytes.write(to: events)
    try bytes.write(to: unknown.appending(path: "recording.mp4"))
    try bytes.write(to: unknown.appending(path: "notes"))
    #expect(try await Library.recover(root: root).isEmpty)
    #expect(try Data(contentsOf: transcript) == bytes)
    #expect(try Data(contentsOf: events) == bytes)
}
