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
                events: .init(pointer: [], clicks: [], strokes: [])))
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
                events: .init(pointer: [], clicks: [], strokes: [])))
    }
    let oldest = try #require(try await archive.list().clips.last)
    for name in [RecordingFile.frames.rawValue, RecordingFile.cache.rawValue] {
        try manager.createDirectory(at: oldest.url.appending(path: name), withIntermediateDirectories: false)
    }
    let link = oldest.url.appending(path: RecordingFile.frames.rawValue)
    try manager.removeItem(at: link)
    try manager.createSymbolicLink(at: link, withDestinationURL: root)
    await #expect(throws: Archive.Failure.unsafe) { try await archive.delete(oldest) }
    try manager.removeItem(at: link)
    try manager.createDirectory(at: link, withIntermediateDirectories: false)
    let extra = oldest.url.appending(path: "keep.txt")
    try Data().write(to: extra)
    await #expect(throws: Archive.Failure.unsafe) { try await archive.delete(oldest) }
    try manager.removeItem(at: extra)
    let clips = try await archive.list().clips
    // A frame published after the list was drawn changes size but not identity.
    let frame = oldest.url.appending(path: RecordingFile.frames.rawValue).appending(path: "000.000.png")
    try Data([1, 2, 3]).write(to: frame)
    let playing = clips[1].url
    let selected = clips[2].url
    let kept = try await retention.expire(clips, days: 0, in: archive) { [] }
    #expect(kept.isEmpty)
    let moved = try await retention.expire(clips, days: 7, in: archive) { [playing, selected] }
    #expect(retention.moving.isEmpty)
    let item = try #require(moved.first)
    #expect(moved.count == 1)
    #expect(try Reader().read(item).transcript.text == "10")
    #expect(try await archive.list().clips.map(\.url) == Array(clips.prefix(3)).map(\.url))
    // Remove only the fixture returned by Finder, after verifying its contents.
    if try Reader().read(item).transcript.text == "10" { try manager.removeItem(at: item) }
}

@Test func recordingNotesPreserveEveryReason() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { do { try FileManager.default.removeItem(at: root) } catch { Issue.record(error) } }
    let writer = try Writer(root: root)
    try Data().write(to: writer.movie)
    var manifest = Manifest(date: .now, duration: 4, width: 1, height: 1)
    manifest.interruption = "Your Mac went to sleep."
    manifest.partial = true
    _ = try writer.publish(.init(
        manifest: manifest, transcript: .init(text: "A", words: [], issue: "Wispr Flow was closed."),
        events: .init(pointer: [], clicks: [], strokes: [])))
    let clip = try #require(try await Archive(root: root).list().clips.first)
    #expect(clip.note == "Your Mac went to sleep. Transcript incomplete. Wispr Flow was closed.")
}

@Test @MainActor func confirmedBatchExcludesRetentionAndReleasesOnFailure() async throws {
    let manager = FileManager.default
    let root = manager.temporaryDirectory.appending(path: UUID().uuidString)
    defer { do { try manager.removeItem(at: root) } catch { Issue.record(error) } }
    let archive = Archive(root: root)
    let retention = Retention()
    for i in 0..<3 {
        let writer = try Writer(root: root)
        try Data().write(to: writer.movie)
        _ = try writer.publish(.init(
            manifest: .init(date: Date(timeIntervalSince1970: Double(60 * i)), duration: 1, width: 1, height: 1),
            transcript: .init(text: String(i), words: []),
            events: .init(pointer: [], clicks: [], strokes: [])))
    }
    let clips = try await archive.list().clips
    try #require(clips.count == 3)
    let batch = retention.reserve(clips)
    #expect(retention.moving == Set(clips.map(\.url)))
    #expect(retention.reserve(clips).isEmpty)
    #expect(try await retention.expire(clips, days: 1, in: archive) { [] }.isEmpty)
    let replaced = clips[0].movie
    try Data().write(to: replaced, options: .atomic)
    do {
        _ = try await retention.moveReserved(batch, in: archive)
        Issue.record("A replaced movie must stay in place.")
    } catch let error as Retention.Failure {
        #expect(error.localizedDescription.contains(clips[0].url.lastPathComponent))
        #expect(error.cause is Archive.Failure)
    }
    #expect(retention.moving.isEmpty)
    #expect(try await archive.list().clips.map(\.url) == clips.map(\.url))
}
