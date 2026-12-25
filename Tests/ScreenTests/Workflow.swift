import Foundation
import Testing
import Recording
@testable import Shortcut
@testable import App

@Test func releaseDuringStartupCannotResumeCapture() {
    var phase = Phase.idle
    #expect(phase.accept(.shortcut(.down)) == true)
    #expect(phase.accept(.ended) == true)
    #expect(!phase.accept(.started) == true)
    #expect(!phase.acceptsRecording)
    #expect(!phase.accept(.shortcut(.down)) == true)
    #expect(phase.accept(.published) == true)
    #expect(phase.acceptsRecording)
    #expect(phase.accept(.reset) == true)
    #expect(phase == .idle)
}

@Test func lockConsumesSpaceAndWaitsForFreshChord() {
    var state = ShortcutState()
    var phase = Phase.idle
    let flags = Shortcut.standard.flags
    #expect(state.handle(.flagsChanged, flags: .maskSecondaryFn, key: 63, at: 0).event == nil)
    #expect(state.handle(.flagsChanged, flags: flags, key: 59, at: 0).event == .down)
    #expect(phase.accept(.shortcut(.down)) == true)
    let lock = state.handle(.keyDown, flags: flags, key: 49, at: 0)
    #expect(lock.swallow && lock.event == .lock)
    #expect(phase.accept(.shortcut(.lock)) == true)
    #expect(!phase.accept(.started) == true)
    #expect(state.handle(.keyUp, flags: flags, key: 49, at: 0).swallow)
    #expect(state.handle(.flagsChanged, flags: .maskControl, key: 63, at: 0).event == nil)
    #expect(state.handle(.flagsChanged, flags: [], key: 59, at: 0).event == nil)
    #expect(state.handle(.flagsChanged, flags: flags, key: 63, at: 0).event == .up)
    #expect(phase.accept(.ended) == true)
    #expect(phase == .finishing)
}

@Test func unrelatedKeyPassesThroughAndCancels() {
    var state = ShortcutState()
    let flags = Shortcut.standard.flags
    #expect(state.handle(.flagsChanged, flags: flags, key: 63, at: 0).event == .down)
    let arrow = state.handle(.keyDown, flags: flags, key: 123, at: 0)
    #expect(arrow.event == .cancel && !arrow.swallow)
    #expect(state.handle(.flagsChanged, flags: [], key: 59, at: 0).event == nil)
}

@Test func publicationIsAtomicAndCollisionsKeepBoth() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let point = Point(time: 0.3, display: 1, x: 25, y: 57, width: 800, height: 600)
    let data = Recording(
        manifest: Manifest(date: Date(timeIntervalSince1970: 123456), duration: 1, width: 1920, height: 1080),
        transcript: Transcript(text: "Here", words: [Word(text: "Here", start: 0.2, end: 0.5)]),
        events: Events(pointer: [point], clicks: [Click(point: point, button: 0, down: true)],
                       strokes: [Stroke(points: [point])]))
    let reader = Reader()
    let first = try Writer(root: root)
    try Data([1]).write(to: first.movie)
    #expect(try reader.list(root: root).isEmpty)
    let folder = try first.publish(data)
    #expect(try reader.read(folder) == data)
    let second = try Writer(root: root)
    try Data([2]).write(to: second.movie)
    let other = try second.publish(data)
    #expect(other.lastPathComponent == folder.lastPathComponent + "-2")
    #expect(try reader.list(root: root).count == 2)
    #expect(Library.paste("", folder: folder) == "@~/Movies/CanYouSeeMyScreen/\(folder.lastPathComponent) ")
    let cancelled = try Writer(root: root)
    try cancelled.discard()
    #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).count == 2)
}

@Test func legacyKeyboardEventsAreIgnoredAndNeverReencoded() throws {
    let legacy = Data(#"{"pointer":[],"clicks":[],"keys":[{"code":42}],"strokes":[]}"#.utf8)
    let events = try JSONDecoder().decode(Events.self, from: legacy)
    let encoded = try JSONEncoder().encode(events)
    #expect(!String(decoding: encoded, as: UTF8.self).contains("\"keys\""))
}

@Test func rearmingRestoresOnlyThePortsNeededNow() {
    for recording in [true, false] {
        let dormant = TapPolicy(paused: true, recording: recording)
        #expect(!dormant.keyboard && !dormant.mouse)
        let resumed = TapPolicy(paused: false, recording: recording)
        #expect(resumed.keyboard)
        #expect(resumed.mouse == recording)
    }
}

@Test func missedReleaseEndsNormallyAndOnlyOnce() {
    var state = ShortcutState()
    let flags = Shortcut.standard.flags
    #expect(state.handle(.flagsChanged, flags: flags, key: 59, at: 0).event == .down)
    #expect(state.reconcile(flags: flags, keyDown: false, at: 0) == nil)
    #expect(state.reconcile(flags: [], keyDown: false, at: 0) == .up)
    #expect(state.handle(.flagsChanged, flags: [], key: 59, at: 0).event == nil)
    #expect(state.handle(.flagsChanged, flags: flags, key: 59, at: 0).event == .down)
    #expect(state.handle(.keyDown, flags: flags, key: 49, at: 0).event == .lock)
    #expect(state.reconcile(flags: flags, keyDown: false, at: 0) == nil)
    #expect(state.reconcile(flags: [], keyDown: false, at: 0) == nil)
    #expect(state.handle(.flagsChanged, flags: flags, key: 59, at: 0).event == .up)
}

@Test func holdThresholdUsesGestureTimeAndExemptsLockedTakes() {
    let trace = Trace(start: 100)
    #expect(TakeEnding(duration: trace.seconds(130_000_100), locked: false, cause: .person) == .tooShort)
    #expect(TakeEnding(duration: trace.seconds(300_000_099), locked: false, cause: .person) == .tooShort)
    #expect(TakeEnding(duration: trace.seconds(300_000_100), locked: false, cause: .person) == .save)
    #expect(TakeEnding(duration: trace.seconds(300_000_101), locked: false, cause: .person) == .save)
    #expect(TakeEnding(duration: 0.1, locked: true, cause: .person) == .save)
    #expect(TakeEnding(duration: 1, locked: false, cause: .escape) == .cancel)
    #expect(TakeEnding(duration: 10, locked: true, cause: .escape) == .cancel)
    #expect(TakeEnding(duration: 10.1, locked: true, cause: .escape) == .cancel)
    #expect(TakeEnding(duration: 10.1, locked: true, cause: .failure) == .save)
}
