import Capture
import Foundation
import Recording
import Shortcut
import Testing

@testable import App

@Test @MainActor func preferencesSurviveRelaunch() throws {
    let name = UUID().uuidString
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let settings = Preferences(defaults)
    #expect(settings.capture == Capture.Settings())
    settings.height = 720
    settings.fps = 60
    settings.microphone = "test"
    settings.days = 7
    settings.dock = true
    settings.letter = "S"
    settings.shortcut = try #require(Shortcut(flags: [.maskControl, .maskAlternate], key: 1))
    let fresh = Preferences(UserDefaults(suiteName: name)!)
    #expect(fresh.capture == Capture.Settings(resolution: .hd, rate: .high, microphone: "test"))
    #expect(fresh.days == 7 && fresh.dock)
    #expect(fresh.labels == ["control", "option", "S"])
}

@Test func listingReadsMetadataAndProtectsUnrelatedFolders() async throws {
    let manager = FileManager.default
    let base = manager.temporaryDirectory.appending(path: UUID().uuidString)
    let root = base.appending(path: "library")
    defer { do { try manager.removeItem(at: base) } catch { Issue.record(error) } }
    let archive = Archive(root: root)
    for i in 0..<500 {
        let folder = try Writer(root: root)
        try Data().write(to: folder.movie)
        _ = try folder.publish(
            .init(
                manifest: .init(
                    date: Date(timeIntervalSince1970: Double(i * 61)), duration: 1, width: 1, height: 1),
                transcript: .init(text: String(i), words: []),
                events: .init(pointer: [], clicks: [], keys: [], strokes: [])))
    }
    let start = ContinuousClock.now
    let result = try await archive.list()
    print("500 metadata rows", start.duration(to: .now))
    #expect(result.failed == 0)
    #expect(result.clips.map(\.text) == (0..<500).reversed().map(String.init))
    let clip = try #require(result.clips.first)
    let outside = base.appending(path: "outside")
    try manager.moveItem(at: clip.url, to: outside)
    try manager.createSymbolicLink(at: clip.url, withDestinationURL: outside)
    for url in [outside, clip.url, root] {
        let unsafe = Clip(url: url, date: clip.date, duration: 1, text: clip.text, bytes: clip.bytes)
        await #expect(throws: Archive.Failure.self) { try await archive.delete(unsafe) }
    }
    #expect(manager.fileExists(atPath: outside.path))
}

@Test @MainActor func captureEditsWaitForThePublishedManifest() async throws {
    let recorder = Recorder()
    let new = Capture.Settings(resolution: .hd, rate: .high, microphone: "next")
    @MainActor final class Session { var phase = Phase.recording }
    let session = Session()
    let edit = Task { try await AppWindows.update(new, recorder: recorder) { session.phase } }
    try await Task.sleep(for: .milliseconds(35))
    #expect(recorder.settings == Capture.Settings())
    session.phase = .finishing
    try await Task.sleep(for: .milliseconds(35))
    #expect(recorder.settings == Capture.Settings())
    session.phase = .copied
    try await edit.value
    #expect(recorder.settings == new)
}

@Test @MainActor func retentionMovesOnlyExpiredUnusedRecordingsToTrash() async throws {
    let manager = FileManager.default
    let root = manager.temporaryDirectory.appending(path: UUID().uuidString)
    defer { do { try manager.removeItem(at: root) } catch { Issue.record(error) } }
    let archive = Archive(root: root)
    let retention = Retention()
    for age in [0, 8, 9, 10] {
        let writer = try Writer(root: root)
        try Data().write(to: writer.movie)
        _ = try writer.publish(
            .init(
                manifest: .init(
                    date: .now.addingTimeInterval(-86400 * Double(age)), duration: 1, width: 1, height: 1),
                transcript: .init(text: String(age), words: []),
                events: .init(pointer: [], clicks: [], keys: [], strokes: [])))
    }
    let clips = try await archive.list().clips
    let playing = clips[1].url
    let selected = clips[2].url
    let kept = try await retention.expire(clips, days: 0, in: archive) { [] }
    #expect(kept.isEmpty)
    let moved = try await retention.expire(clips, days: 7, in: archive) { [playing, selected] }
    let item = try #require(moved.first)
    #expect(moved.count == 1)
    #expect(try Reader().read(item).transcript.text == "10")
    #expect(try await archive.list().clips.map(\.url) == Array(clips.prefix(3)).map(\.url))
    // Remove only the fixture returned by Finder, after verifying its contents.
    if try Reader().read(item).transcript.text == "10" { try manager.removeItem(at: item) }
}
