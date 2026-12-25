import AVFoundation
import ImageIO
import Testing
@testable import App
@testable import Recording

// MARK: Made-up recordings

private func at(_ time: Double, _ x: Double = 100, _ y: Double = 80, display: UInt32 = 1) -> Point {
    Point(time: time, display: display, x: x, y: y, width: 640, height: 360)
}
/// A circle that ends at a time. Anything rounder than a straight line counts as a mark.
private func circle(until end: Double, x: Double = 300) -> Stroke {
    Stroke(points: (0...12).map { i in
        let turn = Double(i) / 12 * 2 * .pi
        return at(end - 0.6 + Double(i) * 0.05, x + 50 * cos(turn), 180 + 50 * sin(turn))
    })
}
private func click(_ time: Double, button: Int = 0, released: Bool = true) -> [Click] {
    [Click(point: at(time), button: button, down: true)]
        + (released ? [Click(point: at(time + 0.1), button: button, down: false)] : [])
}
private func take(_ duration: Double, _ text: String = "", words: [Word] = [], pointer: [Point] = [at(0)],
                  clicks: [Click] = [], strokes: [Stroke] = []) -> Recording {
    Recording(manifest: Manifest(date: Date(timeIntervalSince1970: 1_800_000_000), duration: duration, width: 640, height: 360),
              transcript: Transcript(text: text, words: words),
              events: Events(pointer: pointer, clicks: clicks, strokes: strokes))
}
private func spoken(_ words: [(String, Double)]) -> [Word] {
    words.map { Word(text: $0.0, start: $0.1, end: $0.1 + 0.3) }
}

/// A movie with a picture every tenth of a second, each lighter than the last, and sound: a tone, then silence.
private func movie(_ url: URL, seconds: Double, tone: Double = 0, sound length: Double? = nil, clockAt origin: Double = 0) async throws {
    let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
    let video = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 640, AVVideoHeightKey: 360
    ])
    let pixels = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: 640, kCVPixelBufferHeightKey as String: 360
    ])
    writer.add(video)
    let audio = AVAssetWriterInput(mediaType: .audio, outputSettings: [
        AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 1
    ])
    if tone > 0 { writer.add(audio) }
    // As in a real capture. Otherwise the writer holds one track back until the other catches up.
    video.expectsMediaDataInRealTime = true
    audio.expectsMediaDataInRealTime = true
    try #require(writer.startWriting())
    writer.startSession(atSourceTime: .zero)
    func ready(_ input: AVAssetWriterInput) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !input.isReadyForMoreMediaData && .now < deadline { try await Task.sleep(for: .milliseconds(1)) }
        try #require(input.isReadyForMoreMediaData)
    }
    let count = Int(seconds * 10)
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
    for i in 0..<count {
        try await ready(video)
        var buffer: CVPixelBuffer?
        try #require(CVPixelBufferPoolCreatePixelBuffer(nil, try #require(pixels.pixelBufferPool), &buffer) == kCVReturnSuccess)
        let frame = try #require(buffer)
        CVPixelBufferLockBaseAddress(frame, [])
        memset(try #require(CVPixelBufferGetBaseAddress(frame)), Int32(20 + 200 * i / count), CVPixelBufferGetDataSize(frame))
        CVPixelBufferUnlockBaseAddress(frame, [])
        let time = CMTime(value: Int64(i), timescale: 10)
        try #require(pixels.append(frame, withPresentationTime: i == 0 ? time : time + CMTime(seconds: origin, preferredTimescale: 600)))
        guard tone > 0, Double(i) / 10 < length ?? seconds else { continue }
        let sound = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4800))
        sound.frameLength = 4800
        for n in 0..<4800 { sound.floatChannelData![0][n] = Double(i) / 10 < tone ? 0.4 * sin(Float(n) * .pi / 60) : 0 }
        try await ready(audio)
        try #require(audio.append(try #require(sample(sound, at: time))))
    }
    video.markAsFinished()
    if tone > 0 { audio.markAsFinished() }
    if origin == 0 { writer.endSession(atSourceTime: CMTime(seconds: seconds, preferredTimescale: 600)) }
    await writer.finishWriting()
    try #require(writer.status == .completed)
}
private func sample(_ pcm: AVAudioPCMBuffer, at time: CMTime) -> CMSampleBuffer? {
    var result: CMSampleBuffer?
    var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 48_000), presentationTimeStamp: time, decodeTimeStamp: .invalid)
    guard CMSampleBufferCreate(
        allocator: nil, dataBuffer: nil, dataReady: false, makeDataReadyCallback: nil, refcon: nil,
        formatDescription: pcm.format.formatDescription, sampleCount: CMItemCount(pcm.frameLength), sampleTimingEntryCount: 1,
        sampleTimingArray: &timing, sampleSizeEntryCount: 0, sampleSizeArray: nil, sampleBufferOut: &result) == noErr,
        let block = result, CMSampleBufferSetDataBufferFromAudioBufferList(
            block, blockBufferAllocator: nil, blockBufferMemoryAllocator: nil, flags: 0, bufferList: pcm.audioBufferList) == noErr
    else { return nil }
    return block
}

struct VideoTestShelf {
    let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
    func add(_ take: Recording, tone: Double = 0, sound: Double? = nil, clockAt origin: Double = 0, seconds: Double? = nil) async throws -> URL {
        let writer = try Writer(root: root)
        try await movie(writer.movie, seconds: seconds ?? take.manifest.duration, tone: tone, sound: sound, clockAt: origin)
        return try writer.publish(take)
    }
    func remove() { try? FileManager.default.removeItem(at: root) }
}
/// Runs the real command and returns what it printed.
private func see(_ args: String..., failing: Bool = false) throws -> String {
    let process = Process(), output = Pipe()
    process.executableURL = URL(filePath: ".build/debug/see").standardizedFileURL
    process.arguments = args
    if failing { process.standardError = output } else { process.standardOutput = output }
    try process.run()
    let bytes = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    try #require((process.terminationStatus != 0) == failing)
    return String(decoding: bytes, as: UTF8.self)
}
private func image(in text: String) throws -> (image: CGImage, path: String) {
    let line = try #require(text.split(separator: "\n").first { $0.hasPrefix("Sheet: ") })
    let path = String(try #require(line.dropFirst(7).split(separator: "  ").first))
    let source = try #require(CGImageSourceCreateWithURL(URL(filePath: path) as CFURL, nil))
    return (try #require(CGImageSourceCreateImageAtIndex(source, 0, nil)), path)
}

// MARK: What the overview shows

@Test func overviewSpreadsOverALongRecordingAndEndsAtItsEnd() {
    let busy = (1...20).map { circle(until: Double($0)) } + [circle(until: 75)]
    let moments = Activity(take(120, strokes: busy)).overview()
    #expect(moments.count == 12)
    #expect(moments.filter { $0.time < 30 }.count <= 4)
    #expect(moments.contains { $0.kind == .mark && $0.event == 75 })
    #expect(moments.last?.kind == .end && moments.last?.time == 119.9)
    #expect(zip(moments, moments.dropFirst()).allSatisfy { $1.time - $0.time < 21 })
    // A recording with nothing in it still shows itself.
    #expect(Activity(take(10)).overview().count == 5)
}

@Test func overviewKeepsTheClickResultAfterAMarkAndTheDisplayItEndedOn() {
    // The mark ends just as the mouse goes down, and the pointer leaves for another display at the end.
    let events = take(14.4, pointer: [at(0), at(14.3, display: 2)], clicks: click(13.78), strokes: [circle(until: 13.85)])
    let moments = Activity(events).overview()
    #expect(moments.contains { $0.kind == .mark && $0.event == 13.85 })
    #expect(moments.contains { $0.kind == .click && abs($0.time - 14.23) < 0.001 })
    #expect(moments.last?.kind == .end)
    // When the last picture already shows the ending, there is no second one.
    #expect(Activity(take(14.4, clicks: click(13.78))).overview().last?.kind == .click)
}

@Test func aClickRingNeverComesBeforeTheClick() {
    let activity = Activity(take(5, pointer: [at(0), at(3, display: 2)], clicks: click(2) + click(3.1)))
    for (time, count) in [(1.99, 0), (2, 1), (2.5, 1), (2.6, 0), (3.2, 0)] {
        #expect(activity.clicks(showingAt: time).count == count, "at \(time)")
    }
}

@Test func displaysCountOnlyWhenThePointerStays() {
    let pointer = [at(0), at(4, display: 2), at(4.3), at(8, display: 2), at(11.9, display: 3)]
    #expect(Activity(take(12, pointer: pointer)).switches.map(\.name) == ["display 1 → 2", "display 2 → 3"])
}

// MARK: Closer looks

private func plan(_ look: Look, _ take: Recording) throws -> (title: String, groups: [Look.Group], lines: [String]) {
    try look.plan(Activity(take), Speech(take))
}

@Test func oneTimeStartsFromTheScreenBeforeTheInk() throws {
    let marked = take(20, strokes: [circle(until: 10.2)])
    let inside = try plan(Look(.times([10])), marked).groups[0].panels
    #expect(inside.map(\.tag) == ["before", "during", "after", "after"])
    #expect(abs(inside[0].time - 9.35) < 0.001)
    let outside = try plan(Look(.times([15])), marked).groups[0].panels
    #expect(outside.map(\.time) == [14.2, 15, 15.5, 16.2])
    #expect(try plan(Look(.times([10]), full: true), marked).groups[0].panels.count == 1)
    #expect(throws: SeeError.self) { try plan(Look(.times([25])), marked) }
}

@Test func aStretchIsSixPicturesOrTheStepAskedFor() throws {
    let long = take(60)
    #expect(try plan(Look(.range(9, 14)), long).groups[0].panels.map(\.time) == [9, 10, 11, 12, 13, 14])
    #expect(try plan(Look(.range(9, 11), every: 0.5), long).groups[0].panels.map(\.time) == [9, 9.5, 10, 10.5, 11])
    let capped = try plan(Look(.range(0, 50), every: 1), long)
    #expect(capped.groups[0].panels.count == 16)
    #expect(capped.lines[0].contains("16 of 51"))
}

@Test func aPhraseFindsEveryMatchAndPicturesThree() throws {
    let words = spoken([("Copy", 1), ("this.", 1.4), ("Don’t", 5), ("copy", 5.4), ("this,", 5.8), ("copy", 9), ("this", 9.4),
                        ("<ul><li>Copy", 14), ("this</li></ul>", 14.4)])
    let said = take(20, words.map(\.text).joined(separator: " "), words: words)
    let found = try plan(Look(.phrase("copy this")), said)
    #expect(found.lines.count == 5)
    #expect(found.lines[2] == "  #2  0:05.4  \"Don’t copy this,\"")
    #expect(found.lines[4] == "  #4  0:14.0  \"Copy this\"")
    #expect(found.groups.map { $0.panels.map(\.tag) } == Array(repeating: ["before", "during", "after"], count: 3))
    #expect(try plan(Look(.phrase("dont copy")), said).groups.count == 1)
    #expect(throws: SeeError.self) { try plan(Look(.phrase("paste")), said) }
}

@Test func zoomHoldsStillAroundTheMarkAndFitsEveryMomentAlike() {
    let activity = Activity(take(20, pointer: [at(15, 630, 350)], strokes: [circle(until: 5)]))
    let size = CGSize(width: 640, height: 360)
    let mark = activity.zoom(at: [5], size: size)[0]
    // The circle, with room around it.
    #expect(mark.contains(CGRect(x: 250 / 640.0, y: 130 / 360.0, width: 100 / 640.0, height: 100 / 360.0)))
    #expect(mark.width < 0.5)
    let both = activity.zoom(at: [5, 15], size: size)
    #expect(both[0].size == both[1].size)
    #expect(both.allSatisfy { CGRect(x: -0.001, y: -0.001, width: 1.002, height: 1.002).contains($0) })
}

// MARK: The command and the folder

@Test func timelineKeepsTheWordsInOrderEvenWithIncompleteTiming() {
    let words = spoken([("first", 9.99), ("second", 10), ("third", 21)])
    let lines = Activity(take(30, "First, second. Third!", words: words, clicks: click(10))).timeline()
    #expect(lines.suffix(3) == ["0:00 First,", "0:10 [1 click] second.", "0:20 Third!"])
    for timing in [[], Array(words.prefix(2)), Array(words.reversed())] {
        let rows = Activity(take(30, "First, second. Third!", words: timing)).timeline()
        #expect(rows.last == "First, second. Third!")
    }
}

@Test func joinedDictationPreservesContextWithoutAssigningItToVideo() {
    var clip = take(10, "Earlier context. Here.")
    clip.transcript.joinedDictation = true
    #expect(clip.spoken.isEmpty)
    #expect(Speech(clip).matches("Earlier").isEmpty)
    #expect(Activity(clip).timeline().contains("Earlier context. Here."))

    clip.transcript.words = spoken([("Here", 6)])
    #expect(clip.spoken.map(\.text) == ["Here"])
    #expect(Speech(clip).matches("Earlier").isEmpty)
    #expect(Activity(clip).timeline().last == "0:04 Here")
}

@Test func theFolderAndTheCommandSayTheSame() async throws {
    let shelf = VideoTestShelf()
    defer { shelf.remove() }
    var data = take(4, "Look here. Look again.", words: spoken([("Look", 0.5), ("here.", 1), ("Look", 2.5), ("again.", 3)]),
                    clicks: click(1, button: 1) + click(2, released: false), strokes: [circle(until: 3)])
    data.events.apps = [AppSwitch(time: 0, app: "Almanac", window: "Inbox"), AppSwitch(time: 2.8, app: "Notes")]
    data.events.actions = [AppAction(time: 1.05, action: .copy, verified: true)]
    let folder = try await shelf.add(data, tone: 4)
    let readme = folder.appending(path: "README.md")
    #expect(try String(contentsOf: readme, encoding: .utf8).contains("not ready yet"))
    #expect(!Overview.isCurrent(folder))

    let text = try see(folder.path)
    #expect(Overview.isCurrent(folder))
    #expect(try String(contentsOf: readme, encoding: .utf8).hasPrefix(text))
    #expect(try Set(FileManager.default.contentsOfDirectory(atPath: folder.path)) == ["recording.mp4", "README.md", "overview.jpg", "data"])
    #expect(try image(in: text).path.hasSuffix("/overview.jpg"))
    #expect(text.contains("0:01.000 right (100,80), 0:02.000 left (100,80) (no release)"))
    #expect(text.contains("Almanac — Inbox"))
    #expect(text.contains("Copy clicked → clipboard write verified"))
    #expect(text.contains("Look here. Look again."))
    #expect(text.contains("Notes"))
    let events = try see(folder.path, "0..4", "--events")
    #expect(events.contains("0:02.000 left (100,80) (no release)"))
    #expect(events.contains("Mark:") && events.contains("Notes") && !events.contains("Sheet:"))
    #expect(!text.contains("NOTE") && !text.contains("WARNING"))
    // Asking again reads the saved files. New word times make new ones.
    let sheet = folder.appending(path: "overview.jpg")
    try Data([1]).write(to: sheet)
    #expect(try see("@" + folder.path) == text)
    #expect(try Data(contentsOf: sheet) == Data([1]))
    data.transcript.text = "Look there."
    try JSONEncoder().encode(data.transcript).write(to: folder.appending(path: "data/transcript.json"))
    #expect(try see(folder.path).contains("Look there."))
    #expect(try Data(contentsOf: sheet).count > 1)
}

@Test func theCommandAnswersEveryQuestionWithOnePicture() async throws {
    let shelf = VideoTestShelf()
    defer { shelf.remove() }
    let words = spoken([("Look", 0.5), ("here.", 1), ("Look", 2.5), ("again.", 3)])
    let path = try await shelf.add(take(4, "Look here. Look again.", words: words, clicks: click(2))).path
    let full = try image(in: see(path, "2.2", "--full"))
    #expect(full.image.width == 640 && full.image.height == 360 && full.path.hasSuffix(".png"))
    let crop = try image(in: see(path, "0:02.2", "--full", "--zoom", "50,0,50,40"))
    #expect(crop.image.width == 320 && crop.image.height == 144)
    // Two columns of two, three of three.
    #expect(try image(in: see(path, "2")).image.width == 1138)
    #expect(try see(path, "1", "2", "3", "3.5").contains("(4 panels"))
    #expect(try see(path, "0:01-0:03", "--every", "0.5").contains("(5 panels"))
    #expect(try see(path, "look").contains("2 matches"))
    #expect(try see(path, "look", "again").contains("1 match"))
    let frames = try see(path, "0..3", "--frames")
    #expect(frames.contains("(16 panels") && frames.contains("0:01.600..0:03.000"))
    #expect(try see(path, "1.6..2", "--frames").contains("(5 panels"))
    for wrong in [["0..1", "--frames", "--every", "1"], ["1", "--events"], ["9"], ["paste"], ["2", "--every", "1"], ["--full"], ["2", "--plain"], ["1..2", "3"]] {
        let message = switch wrong.count {
        case 1: try see(path, wrong[0], failing: true)
        case 2: try see(path, wrong[0], wrong[1], failing: true)
        case 3: try see(path, wrong[0], wrong[1], wrong[2], failing: true)
        default: try see(path, wrong[0], wrong[1], wrong[2], wrong[3], failing: true)
        }
        #expect(message.split(separator: "\n").count == 1 && message.count > 10)
    }
}

// MARK: What can be wrong

@Test func soundWithoutWordsIsReported() async throws {
    let shelf = VideoTestShelf()
    defer { shelf.remove() }
    let folder = try await shelf.add(take(6, "Yeah", words: spoken([("Yeah", 1)])), tone: 5)
    let text = try await Overview.read(folder)
    #expect(text.contains(/WARNING: (4\.9|5\.\d)s of active audio detected, but only 1 word transcribed/))
    var missing = take(6, "", words: [])
    missing.transcript.issue = "Allow Speech Recognition in System Settings."
    let failed = try await shelf.add(missing, tone: 5)
    let report = try await Overview.read(failed)
    #expect(report.contains("Allow Speech Recognition in System Settings."))
    #expect(!report.contains("(silent)") && !report.contains("non-English"))
    // A quiet recording with one word is a normal one.
    let quiet = try await shelf.add(take(6, "Yeah", words: spoken([("Yeah", 1)])), tone: 1)
    #expect(try await !Overview.read(quiet).contains("WARNING"))
}

@Test func aBrokenClockIsRepaired() async throws {
    let shelf = VideoTestShelf()
    defer { shelf.remove() }
    let origin = 133_462.0
    var broken = take(0.5, "Press this", words: spoken([("Press", origin + 2), ("this", origin + 2.4)]),
                      pointer: [at(origin + 1)], clicks: [Click(point: at(origin + 3), button: 0, down: true)])
    let folder = try await shelf.add(broken, tone: 6, clockAt: origin, seconds: 6)
    let movie = folder.appending(path: "recording.mp4")
    let before = try Data(contentsOf: movie)
    let footage = try await Footage(folder, take: Reader().read(folder))
    #expect(abs(footage.duration - 6) < 0.1)
    #expect(abs(footage.take.events.clicks[0].point.time - 3) < 0.2)
    #expect(abs(footage.take.transcript.words[0].start - 2) < 0.2)
    // Each picture is lighter than the one before, so the right ones come back in the right order.
    let light = try await footage.pictures(at: [0.5, 2, 3.5, 5]).map { picture -> UInt8 in
        let data = try #require(picture.dataProvider?.data as Data?)
        return data[data.count / 2]
    }
    #expect(zip(light, light.dropFirst()).allSatisfy { $1 > $0 + 20 })
    #expect(try see(folder.path).components(separatedBy: "NOTE: ").count == 2)
    #expect(try Data(contentsOf: movie) == before)

    // A microphone that stopped early is not a broken clock.
    broken = take(8)
    broken.manifest.audioEndedAt = 2
    let short = try await shelf.add(broken, tone: 2, sound: 2)
    #expect(try await Footage(short, take: broken).duration == 8)
    #expect(try await Overview.read(short).contains("NOTE: The microphone stopped at 0:02."))
}

@Test func recordingsFromBeforeAppsStillReadAndNewOnesSaveOnlyWhatHappened() throws {
    let old = #"{"pointer":[],"clicks":[],"strokes":[]}"#
    let events = try JSONDecoder().decode(Events.self, from: Data(old.utf8))
    #expect(events.apps == nil && events.actions == nil)
    let saved = String(decoding: try JSONEncoder().encode(events), as: UTF8.self)
    #expect(!saved.contains("apps") && !saved.contains("actions"))

    var trace = Trace(start: 0)
    let titles = [("Terminal", "⠋ build"), ("Terminal", "⠙ build"), ("Mail", "Inbox (3)"), ("Mail", "Inbox (4)"), ("Mail", "Sent")]
    for (i, title) in titles.enumerated() { trace.front(title.0, window: title.1, at: UInt64(i) * 1_000_000_000) }
    trace.copied(false, at: 5_000_000_000)
    #expect(trace.events.apps?.map(\.time) == [0, 2, 4])
    #expect(trace.events.actions == [AppAction(time: 5, action: .copy, verified: false)])
}

@Test func oldFoldersMoveToTheNewLayoutAndRepairAtLaunch() async throws {
    let manager = FileManager.default
    let shelf = VideoTestShelf()
    defer { shelf.remove() }
    let folder = try await shelf.add(take(2, "Try this"))
    let data = folder.appending(path: "data")
    for child in try manager.contentsOfDirectory(at: data, includingPropertiesForKeys: nil) {
        try manager.moveItem(at: child, to: folder.appending(path: child.lastPathComponent))
    }
    try manager.removeItem(at: data)
    try Data("Try this\n".utf8).write(to: folder.appending(path: "transcript.txt"))
    #expect(try await Library.recover(root: shelf.root).isEmpty)
    let deadline = ContinuousClock.now + .seconds(8)
    while !Overview.isCurrent(folder), .now < deadline { try await Task.sleep(for: .milliseconds(10)) }
    #expect(Overview.isCurrent(folder))
    #expect(try Set(manager.contentsOfDirectory(atPath: folder.path)) == ["README.md", "recording.mp4", "overview.jpg", "data"])
    // A moved folder prints where its picture is now.
    let moved = shelf.root.appending(path: "Folder with spaces")
    try manager.moveItem(at: folder, to: moved)
    #expect(try image(in: see(moved.path)).path.contains("Folder with spaces"))
}
