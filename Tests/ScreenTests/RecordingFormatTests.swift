import Foundation
import Testing
@testable import Recording

@Test func recordingFormatPointerFitsLetterboxedDisplay() {
    let point = Point(time: 0, display: 1, x: 100, y: 50, width: 800, height: 600)
    #expect(point.location(in: CGSize(width: 1920, height: 1080)) == CGPoint(x: 420, y: 90))
}

@Test func recordingFormatStopWaitsForActiveWriter() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let (started, signal) = AsyncStream.makeStream(of: Bool.self)
    let finished = folder.appending(path: "finished")
    let writer = Task {
        _ = try await Overview.work.run(folder) {
            signal.yield(true)
            do { try await Task.sleep(for: .seconds(5)) }
            catch is CancellationError {
                try Data().write(to: finished)
            }
        }
    }
    for await _ in started { break }
    await Overview.stop(folder.appending(path: "."))
    #expect(FileManager.default.fileExists(atPath: finished.path))
    try await writer.value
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
