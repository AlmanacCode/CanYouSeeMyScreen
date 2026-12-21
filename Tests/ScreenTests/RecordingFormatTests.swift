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
    let text = try media.show()
    #expect(text.hasPrefix("2.000 seconds · 320×180 · indexing"))
    #expect(text.contains("0.10s · speech · Here."))
    #expect(text.contains("0.40s · s1 · drawing ended"))
    #expect(text.contains("0.40s · c1 · click"))
    #expect(text.contains("pointer rest"))
    #expect(text.contains("Display disconnected"))
    let plain = folder.appending(path: "transcript.txt")
    #expect(try String(contentsOf: plain, encoding: .utf8) == "Here. Stop.\n")
    try FileManager.default.removeItem(at: plain)
    try FileManager.default.removeItem(at: folder.appending(path: "README.md"))
    try JSONEncoder().encode(take.events).write(to: folder.appending(path: "events.json"))
    #expect(try Reader().read(folder).events == take.events)
    let original = try Data(contentsOf: media.movie)
    try await Index.build(folder)
    let ready = try media.show()
    #expect(ready.contains("index ready"))
    #expect(ready.contains("brief change · frames/001.050.png"))
    #expect(try readImage(folder.appending(path: "frames/001.050.png")).width == 320)
    try await Index.build(folder)
    #expect(try media.show() == ready)
    #expect(try Data(contentsOf: media.movie) == original)
    let rect = CGRect(x: 10, y: 20, width: 80, height: 70)
    let paths = try await media.frames(["s1", "1.05"], box: rect, focus: false, clean: true, compare: false)
    let timestamp = try paths[0].resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    let repeated = try await media.frames(["s1"], box: rect, focus: false, clean: true, compare: false)
    #expect(repeated == [paths[0]])
    #expect(try repeated[0].resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate == timestamp)
    let crop = try readImage(paths[0])
    #expect(crop.width == 80 && crop.height == 70)
    #expect(try Data(contentsOf: paths[0]) != Data(contentsOf: paths[1]))
    let pair = try await media.frames(["0", "1.05"], box: rect, focus: false, clean: true, compare: true)
    #expect(try readImage(pair[0]).height == 184)
    let grid = try await media.grid(0...2, columns: 2, rows: 2)
    #expect(try readImage(grid).width == 640)
    let strip = try await media.motion(0...2, top: 3, strip: true)
    #expect(try readImage(URL(filePath: strip)).width == 960)
    let clip = try await media.clip(0.5...1.5, audio: false)
    let length = try await AVURLAsset(url: clip).load(.duration)
    #expect(abs(length.seconds - 1) < 0.1)
    let names = Set(try FileManager.default.contentsOfDirectory(atPath: folder.path))
    #expect(Library.required.isSubset(of: names))
    #expect(names.isSubset(of: Library.known))
}

@Test func recordingFormatPointerFitsLetterboxedDisplay() {
    let point = Point(time: 0, display: 1, x: 100, y: 50, width: 800, height: 600)
    #expect(point.location(in: CGSize(width: 1920, height: 1080)) == CGPoint(x: 420, y: 90))
}

private func runInspector(_ verb: String, in folder: URL) throws -> String {
    let process = Process()
    process.executableURL = URL(filePath: ".build/debug/cysms").standardizedFileURL
    process.currentDirectoryURL = folder.deletingLastPathComponent()
    process.arguments = [verb, folder.lastPathComponent]
    let output = Pipe()
    process.standardOutput = output
    try process.run()
    let bytes = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    try #require(process.terminationStatus == 0)
    return String(decoding: bytes, as: UTF8.self)
}

@Test func recordingFormatRepairsInterruptedIndexAndReportsIndependentStates() async throws {
    let manager = FileManager.default
    let root = manager.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? manager.removeItem(at: root) }
    let writer = try Writer(root: root)
    try await flashMovie(writer.movie)
    let folder = try writer.publish(Recording(
        manifest: Manifest(date: Date(), duration: 2, width: 320, height: 180),
        transcript: Transcript(text: "Here", words: []),
        events: Events(pointer: [], clicks: [], strokes: [])))
    #expect(!Index.isComplete(folder))
    #expect(try await Library.recover(root: root).isEmpty)
    let deadline = ContinuousClock.now + .seconds(8)
    while !Index.isComplete(folder), .now < deadline { try await Task.sleep(for: .milliseconds(10)) }
    try #require(Index.isComplete(folder))
    await Index.stop(folder)
    let moved = root.appending(path: "Relative folder with spaces")
    try manager.moveItem(at: folder, to: moved)
    try await Index.build(folder)
    #expect(!manager.fileExists(atPath: folder.path))
    try manager.removeItem(at: moved.appending(path: "frames/000.000.png"))
    #expect(!Index.isComplete(moved))
    #expect(try runInspector("show", in: moved).contains("index ready"))
    #expect(Index.isComplete(moved))
    try manager.removeItem(at: moved.appending(path: "README.md"))
    #expect(try runInspector("status", in: moved) == "movie ready\nindex ready\n")
    let movie = moved.appending(path: "recording.mp4")
    let bytes = try Data(contentsOf: movie)
    try Data([1, 2, 3]).write(to: movie)
    #expect(try runInspector("status", in: moved) == "movie unavailable\nindex ready\n")
    try bytes.write(to: movie)
    try manager.removeItem(at: moved.appending(path: "events.json"))
    #expect(try runInspector("status", in: moved) == "movie ready\nindex incomplete\n")
}

@Test func recordingFormatStopWaitsForActiveWriter() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let (started, signal) = AsyncStream.makeStream(of: Bool.self)
    let finished = folder.appending(path: "finished")
    let writer = Task {
        try await Index.work.run(folder) {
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
