import Capture
import Foundation
@testable import Recording
import Shortcut
import Testing

@testable import App
@testable import Wispr

@Test @MainActor func preferencesSurviveRelaunch() throws {
    let name = UUID().uuidString
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let settings = Preferences(defaults)
    #expect(settings.capture == Capture.Settings())
    #expect(settings.shareSubtitles)
    settings.shareSubtitles = false
    settings.height = 720
    settings.fps = 60
    settings.microphone = "test"
    #expect(settings.hours == 24)
    settings.hours = 168
    settings.dock = true
    settings.letter = "S"
    settings.shortcut = try #require(Shortcut(flags: [.maskControl, .maskAlternate], key: 1))
    let fresh = Preferences(UserDefaults(suiteName: name)!)
    #expect(!fresh.shareSubtitles)
    #expect(fresh.capture == Capture.Settings(resolution: .hd, rate: .high, microphone: "test"))
    #expect(fresh.hours == 168 && fresh.dock)
    #expect(fresh.labels == ["control", "option", "S"])
}

@Test @MainActor func retentionUpgradesNeverShortenAnExistingPolicy() {
    let suite = UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let settings = Preferences(defaults)
    for (days, expected) in [(0, 0), (1, 24), (7, 168), (30, 720), (2, 0)] {
        defaults.set(days, forKey: "retention")
        #expect(settings.hours == expected)
    }
    defaults.removeObject(forKey: "retention")
    for key in ["setupComplete", "setupCheckpoint", "setupAgents", "hasRecorded"] {
        defaults.set(true, forKey: key)
        #expect(settings.hours == 0)
        defaults.removeObject(forKey: key)
    }
    settings.initializeRetention()
    defaults.set(true, forKey: "setupComplete")
    #expect(Preferences(defaults).hours == 24)
    defaults.set(30, forKey: "retention")
    for hours in [0, 12, 24, 240] {
        settings.hours = hours
        settings.initializeRetention()
        #expect(Preferences(defaults).hours == hours)
    }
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

/// Recordings of the given ages in a temporary library.
private struct Shelf {
    let base = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    var root: URL { base.appending(path: "library") }
    let archive: Archive

    init(hoursOld ages: [Double]) throws {
        archive = Archive(root: base.appending(path: "library"))
        for age in ages {
            let writer = try Writer(root: root)
            try Data().write(to: writer.movie)
            _ = try writer.publish(
                .init(
                    manifest: .init(
                        date: .now.addingTimeInterval(-3600 * age), duration: 1, width: 1, height: 1),
                    transcript: .init(text: String(age), words: []),
                    events: .init(pointer: [], clicks: [], strokes: [])))
        }
    }
    func remove() { do { try FileManager.default.removeItem(at: base) } catch { Issue.record(error) } }
    /// Deleted, but still on disk so Undo can bring them back.
    var held: [URL] {
        get throws {
            try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
                .filter { $0.lastPathComponent.hasPrefix(".deleted-") }
        }
    }
    func texts() async throws -> [String] { try await archive.list().clips.map(\.text) }
}

/// The real windows over a temporary library and their own preferences.
@MainActor private func windows(_ shelf: Shelf, _ defaults: UserDefaults) async throws -> AppWindows {
    let result = AppWindows(Coordinator(), prefs: Preferences(defaults), archive: shelf.archive)
    result.clips = try await shelf.archive.list().clips
    result.view.reload()
    return result
}
private func isolatedDefaults() -> (UserDefaults, () -> Void) {
    let name = UUID().uuidString
    let defaults = UserDefaults(suiteName: name)!
    return (defaults, { defaults.removePersistentDomain(forName: name) })
}

@Test @MainActor func retentionErasesOnlyExpiredUnusedRecordings() async throws {
    let manager = FileManager.default
    let shelf = try Shelf(hoursOld: [0, 5, 7, 8, 9])
    defer { shelf.remove() }
    let archive = shelf.archive
    let retention = Retention()
    let oldest = try #require(try await archive.list().clips.last)
    for name in [RecordingFile.frames.rawValue, RecordingFile.cache.rawValue] {
        try manager.createDirectory(at: oldest.url.appending(path: name), withIntermediateDirectories: false)
    }
    let link = oldest.url.appending(path: RecordingFile.frames.rawValue)
    try manager.removeItem(at: link)
    try manager.createSymbolicLink(at: link, withDestinationURL: shelf.root)
    await #expect(throws: Archive.Failure.unsafe) { try await archive.delete(oldest) }
    try manager.removeItem(at: link)
    try manager.createDirectory(at: link, withIntermediateDirectories: false)
    let extra = oldest.url.appending(path: "keep.txt")
    try Data().write(to: extra)
    await #expect(throws: Archive.Failure.unsafe) { try await archive.delete(oldest) }
    try manager.removeItem(at: extra)
    for name in ["frames/notes.txt", "data/.cache/notes.mp4"] {
        let note = oldest.url.appending(path: name)
        try Data([42]).write(to: note)
        await #expect(throws: Archive.Failure.unsafe) { try await archive.delete(oldest) }
        #expect(try Data(contentsOf: note) == Data([42]))
        try manager.removeItem(at: note)
    }
    let clips = try await archive.list().clips
    // An overview made after the list was drawn changes size but not identity. So do pictures `see` was
    // asked for, and the frames 0.3 listed in its index.
    for name in ["overview.jpg", "data/.cache/0123456789abcdef01234567.jpg", "frames/000.000.png"] {
        try Data([1, 2, 3]).write(to: oldest.url.appending(path: name))
    }
    try Data(#"{"source":"","rows":[{"time":0,"hasFrame":true}]}"#.utf8)
        .write(to: oldest.url.appending(path: RecordingFile.index.rawValue))
    let unknown = link.appending(path: "999.999.png")
    try Data([42]).write(to: unknown)
    await #expect(throws: Archive.Failure.unsafe) { try await archive.delete(oldest) }
    try manager.removeItem(at: unknown)
    let inUse: Set = [clips[2].url, clips[3].url]
    #expect(try await retention.expire(clips, hours: 0, in: archive) { [] }.isEmpty)
    #expect(try await retention.expire(clips, hours: 10, in: archive) { [] }.isEmpty)
    let moved = try await retention.expire(clips, hours: 6, in: archive) { inUse }
    #expect(retention.moving.isEmpty)
    #expect(moved.map(\.clip.text) == ["9.0"])
    #expect(try shelf.held.isEmpty)
    #expect(try await shelf.texts() == ["0.0", "5.0", "7.0", "8.0"])
}

@Test @MainActor func keptRecordingsNeverExpireAndKeepTheirOverview() async throws {
    let shelf = try Shelf(hoursOld: [30, 40])
    defer { shelf.remove() }
    let clips = try await shelf.archive.list().clips
    let source = try Data(contentsOf: clips[0].url.appending(path: RecordingFile.manifest.rawValue))
    try await shelf.archive.keep(clips[0].url, true)
    await #expect(throws: Archive.Failure.changed) { try await shelf.archive.delete(clips[0]) }
    let marked = try await shelf.archive.list().clips
    #expect(marked.map(\.kept) == [true, false])
    // Changing the manifest would rebuild the overview.
    #expect(try Data(contentsOf: clips[0].url.appending(path: RecordingFile.manifest.rawValue)) == source)
    _ = try await Retention().expire(marked, hours: 1, in: shelf.archive) { [] }
    #expect(try await shelf.texts() == ["30.0"])
    try await shelf.archive.keep(clips[0].url, false)
    #expect(try await shelf.archive.list().clips.map(\.kept) == [false])
}

@Test func timeLeftReadsInDaysHoursAndMinutes() {
    let now = Date(timeIntervalSince1970: 1_000_000)
    func left(_ age: Double, _ hours: Int, kept: Bool = false) -> String {
        var clip = Clip(
            url: URL(filePath: "/clip"), date: now.addingTimeInterval(-60 * age), duration: 1, text: "", bytes: 0)
        clip.kept = kept
        return clip.left(after: hours, now: now).text
    }
    #expect(left(0, 168) == "7 days left")
    #expect(left(1, 24) == "23 hours left")
    #expect(left(24 * 60 - 61, 24) == "1 hour left")
    #expect(left(24 * 60 - 14.5, 24) == "15 min left")
    #expect(left(24 * 60 + 5, 24) == "1 min left")
    #expect(left(9000, 24, kept: true) == "Kept")
    #expect(left(9000, 0) == "")
}

@Test @MainActor func undoBringsRecordingsBackAndLettingItEndErasesThem() async throws {
    let shelf = try Shelf(hoursOld: [1, 2])
    let (defaults, clear) = isolatedDefaults()
    defer { shelf.remove(); clear() }
    let app = try await windows(shelf, defaults)
    let before = app.clips
    await app.remove(before).value
    #expect(app.clips.isEmpty)
    #expect(try shelf.held.count == 2)
    let offer = try #require(app.view.offer)
    #expect(offer.text == "2 recordings deleted")

    // A new recording has taken the first one's name in the meantime.
    let taken = before[0].url
    try FileManager.default.createDirectory(at: taken, withIntermediateDirectories: false)
    offer.run()
    let deadline = ContinuousClock.now + .seconds(5)
    while app.clips.count < 2, .now < deadline { try await Task.sleep(for: .milliseconds(10)) }
    #expect(app.clips.map(\.text) == before.map(\.text))
    #expect(app.clips.map(\.identity) == before.map(\.identity))
    #expect(app.clips[0].url.lastPathComponent == taken.lastPathComponent + "-2")
    #expect(app.clips[1].url.lastPathComponent == before[1].url.lastPathComponent)
    #expect(try shelf.held.isEmpty)

    // Deleting something else ends the first Undo, and closing the bar ends the second.
    await app.remove([app.clips[0]]).value
    let first = try shelf.held
    await app.remove([app.clips[0]]).value
    await app.eraseTask?.value
    #expect(try shelf.held.count == 1)
    #expect(try shelf.held != first)
    app.view.closeOffer()
    await app.eraseTask?.value
    #expect(try shelf.held.isEmpty)
}

@Test func launchErasesOnlyWhatWasAlreadyDeleted() async throws {
    let shelf = try Shelf(hoursOld: [1, 2])
    defer { shelf.remove() }
    _ = try await shelf.archive.delete(try #require(try await shelf.archive.list().clips.last))
    let other = shelf.root.appending(path: ".deleted-notes")
    try FileManager.default.createDirectory(at: other, withIntermediateDirectories: false)
    try await shelf.archive.eraseLeftovers()
    #expect(try shelf.held.map(\.lastPathComponent) == [".deleted-notes"])
    #expect(try await shelf.texts() == ["1.0"])
}

@Test @MainActor func aShorterTimeAsksBeforeItDeletes() async throws {
    let shelf = try Shelf(hoursOld: [1, 8, 9])
    let (defaults, clear) = isolatedDefaults()
    defer { shelf.remove(); clear() }
    let app = try await windows(shelf, defaults)
    let late = try #require(app.changeRetention(to: 6))
    #expect(late.map(\.text) == ["8.0", "9.0"])
    #expect(app.prefs.hours == 24)
    #expect(try shelf.held.isEmpty)

    // Delete them, then undo: the recordings and the earlier time both come back.
    await app.deleteOverdue(late, changingTo: 6).value
    #expect(app.prefs.hours == 6)
    #expect(try shelf.held.count == 2)
    let offer = try #require(app.view.offer)
    offer.run()
    #expect(app.prefs.hours == 24)
    let deadline = ContinuousClock.now + .seconds(5)
    while try await shelf.texts().count < 3, .now < deadline { try await Task.sleep(for: .milliseconds(10)) }
    #expect(try await shelf.texts() == ["1.0", "8.0", "9.0"])

    // Keep them: the new time applies and nothing is deleted.
    app.clips = try await shelf.archive.list().clips
    let again = try #require(app.changeRetention(to: 6))
    await app.keep(again, true, thenAfter: 6).value
    #expect(app.prefs.hours == 6)
    #expect(try await shelf.archive.list().clips.map(\.kept) == [false, true, true])
    #expect(try shelf.held.isEmpty)

    // Letting one go warns first. It stays until the bar closes.
    await app.keep([app.clips[2]], false).value
    #expect(try await shelf.texts().count == 3)
    #expect(app.view.offer?.action == "Keep")
    app.view.closeOffer()
    await app.readTask?.value
    #expect(try await shelf.texts() == ["1.0", "8.0"])
}

@Test func onlyAnActiveBindingIsAClash() {
    let keys: Set<UInt16> = [59, 63]
    let push = WisprBinding(keys: [63], action: "ptt")
    let off = [push, WisprBinding(keys: keys, action: "lens", active: false)]
    #expect(Clash.find(keys, bindings: off, clickyIsOpen: false) == nil)
    let on = Clash.find(keys, bindings: [push, WisprBinding(keys: keys, action: "lens")], clickyIsOpen: true)
    #expect(on?.app == .wispr)
    #expect(on?.title(["function", "control"]) == "Wispr Flow uses function + control too")
    #expect(on?.detail == "Holding them opens Lens in Wispr Flow as well as starting a recording.")
    let clicky = Clash.find(keys, bindings: off, clickyIsOpen: true)
    #expect(clicky?.title(["function", "control"]) == "HeyClicky may use function + control too")
    #expect(Clash.find([58, 59], bindings: off, clickyIsOpen: true) == nil)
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
    let shelf = try Shelf(hoursOld: [50, 60, 70])
    defer { shelf.remove() }
    let retention = Retention()
    let clips = try await shelf.archive.list().clips
    try #require(clips.count == 3)
    let batch = retention.reserve(clips)
    #expect(retention.moving == Set(clips.map(\.url)))
    #expect(retention.reserve(clips).isEmpty)
    #expect(try await retention.expire(clips, hours: 24, in: shelf.archive) { [] }.isEmpty)
    try Data().write(to: clips[1].movie, options: .atomic)
    let result = await retention.moveReserved(batch, in: shelf.archive)
    // The one moved before the replaced movie can still be undone.
    #expect(result.deleted.map(\.clip.text) == ["50.0"])
    let failure = try #require(result.failure)
    #expect(failure.localizedDescription.contains(clips[1].url.lastPathComponent))
    #expect(failure.cause is Archive.Failure)
    #expect(retention.moving.isEmpty)
    #expect(try await shelf.texts() == ["60.0", "70.0"])
}
