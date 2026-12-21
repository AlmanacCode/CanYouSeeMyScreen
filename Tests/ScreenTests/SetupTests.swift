import AppKit
import CoreGraphics
import Recording
import Coast
import Foundation
import Testing

@testable import App

@Test func everyStageHasOneStep() {
    #expect(Stage.steps.flatMap { $0 } == Stage.allCases)
}
@Test func explicitAgentWinsUntilUnchecked() {
    var flow = SetupFlow()
    flow.available = [0, 1, 2]
    flow.selected = [0, 1, 2]
    flow.choose(2)
    flow.choose(2)
    flow.choose(1)
    flow.choose(1)
    #expect(flow.agent == 2)
    flow.choose(2)
    #expect(flow.agent == 1)
    flow.choose(1)
    #expect(flow.agent == 0)
}

@Test func staticSkyIgnoresClockTicks() {
    #expect(SkyFrame("handsHold", clock: 1) == SkyFrame("handsHold", clock: 2))
    #expect(SkyFrame("welcome", clock: 1) != SkyFrame("welcome", clock: 2))
    #expect(SkyFrame("ready", clock: 1) != SkyFrame("ready", clock: 2))
}

private let exampleFolder = URL(filePath: "/tmp/2026-12-20-0941")

@Test func allPracticeTakesAdvanceEvenWithoutSpeechOrMovement() {
    for (start, destination) in [
        (Stage.tryHold, Stage.tryReplay), (.drawAsk, .drawReplay),
        (.juniperHold, .manual), (.handsHold, .handsStopped),
    ] {
        for locked in [true, false] {
            var flow = SetupFlow(stage: start)
            flow.shortcut(.down)
            if locked { flow.shortcut(.lock) }
            if !locked {
                flow.point(.init(x: -100, y: 800))
                if start == .drawAsk || start == .juniperHold {
                    #expect(flow.ink == [.init(x: -100, y: 800)])
                }
            }
            flow.shortcut(.up)
            #expect(flow.awaiting != nil)
            let result = flow.result(.saved(.init(folder: exampleFolder, text: "", copied: true)))
            #expect(result.next == destination)
            #expect(flow.awaiting == nil)
            #expect(flow.transcript.isEmpty)
        }
    }
}

@Test func failedPracticeShowsTheRecorderMessage() {
    var flow = SetupFlow(stage: .juniperHold)
    flow.shortcut(.down)
    flow.shortcut(.up)
    let sentence = "Check microphone access."
    let result = flow.result(.failed(sentence))
    #expect(result.next == .juniperHold)
    #expect(result.notice == sentence)
    #expect(flow.awaiting == nil)
}

@Test func bothOrdersLightTheChord() {
    for first in [CGEventFlags.maskControl, .maskSecondaryFn] {
        var flow = SetupFlow(stage: .tryHold)
        if first == .maskControl {
            let changed = flow.updateKeys(first)
            #expect(changed)
        } else {
            flow.shortcut(.warm)
        }
        #expect(flow.keys == first)
        flow.shortcut(.down)
        #expect(flow.keys == [.maskControl, .maskSecondaryFn])
        flow.shortcut(.up)
        #expect(flow.keys.isEmpty)
    }
}

@Test func chatAcceptsSplitSingleOrManualPaste() {
    let line = Library.paste("Try this.", folder: exampleFolder)
    for pieces in [["Try this.", String(line.dropFirst(9))], [line], []] {
        var flow = SetupFlow(stage: .juniperHold)
        flow.shortcut(.down)
        flow.shortcut(.up)
        for piece in pieces { flow.paste(piece) }
        let result = flow.result(.saved(.init(
            folder: exampleFolder, text: "Try this.", pasted: !pieces.isEmpty, copied: true)))
        flow.stage = result.next
        if pieces.isEmpty {
            #expect(flow.stage == .manual)
            #expect(flow.preview == line)
            flow.paste(line)
        }
        #expect(flow.stage == .pasted)
        #expect(flow.draft == line)
        flow.next()
        #expect(flow.stage == .done)
    }
}

@Test func savingWithoutCopyStillCompletesPractice() {
    var flow = SetupFlow(stage: .juniperHold)
    flow.shortcut(.down)
    flow.shortcut(.up)
    let result = flow.result(.saved(.init(folder: exampleFolder, text: "", copied: false)))
    #expect(result.next == .pasted)
    #expect(flow.draft == Library.paste("", folder: exampleFolder).trimmingCharacters(in: .newlines))
}

@MainActor @Test func recordingDefaults() {
    let suite = UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let prefs = Preferences(defaults)
    #expect(prefs.height == 720)
    #expect(prefs.autoPaste)
    prefs.autoPaste = false
    #expect(!Preferences(defaults).autoPaste)
}

@Test func postedPasteCanArriveAfterReportOrTimeOut() {
    var flow = SetupFlow(stage: .juniperHold)
    flow.shortcut(.down)
    flow.shortcut(.up)
    #expect(!flow.needsManualPaste)
    let result = flow.result(.saved(.init(folder: exampleFolder, text: "", pasted: true, copied: true)))
    flow.stage = result.next
    #expect(flow.needsManualPaste)
    flow.paste(flow.preview)
    #expect(!flow.needsManualPaste)
    #expect(flow.stage == .pasted)
}

@Test func notchStopAlsoFinishesPractice() {
    var flow = SetupFlow(stage: .handsHold)
    flow.shortcut(.down)
    flow.shortcut(.lock)
    let result = flow.result(.saved(.init(folder: exampleFolder, text: "", copied: true)))
    #expect(result.next == .handsStopped)
}

@MainActor @Test func chatExposesReceivedTextAndReturnSends() throws {
    _ = NSApplication.shared
    let view = SetupView(frame: Canvas.bounds)
    view.flow.stage = .juniperHold
    view.flow.shortcut(.down)
    view.flow.shortcut(.up)
    #expect(view.accessibilityRole() == .textArea)
    view.receivePaste("A request.")
    #expect(view.accessibilityValue() as? String == "A request.")
    let suffix = Library.paste("", folder: exampleFolder)
    view.receivePaste(suffix)
    #expect(view.accessibilityValue() as? String == "A request." + suffix)
    let result = view.flow.result(.saved(.init(
        folder: exampleFolder, text: "A request.", pasted: true, copied: true)))
    view.flow.stage = result.next
    var sent = false
    view.action = { item, _ in sent = item == .advance }
    let event = try #require(NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
        windowNumber: 0, context: nil, characters: "\r", charactersIgnoringModifiers: "\r",
        isARepeat: false, keyCode: 36))
    view.keyDown(with: event)
    #expect(sent)
}

@Test func unsuccessfulReportsAfterKeyDownReturnToTheLesson() {
    for start in [Stage.tryHold, .drawAsk, .juniperHold, .handsHold] {
        for report in [TakeReport.cancelled, .tooShort, .failed("Check microphone access.")] {
            var flow = SetupFlow(stage: start)
            flow.shortcut(.down)
            let result = flow.result(report)
            #expect(flow.stage == start)
            #expect(result.next == start)
            #expect(result.notice != nil)
        }
    }
}

@Test func onlyReplacedPracticeMovesToTrash() async throws {
    let manager = FileManager.default
    let root = manager.temporaryDirectory.appending(path: UUID().uuidString)
    defer { do { try manager.removeItem(at: root) } catch { Issue.record(error) } }
    let archive = Archive(root: root)
    func take(_ text: String) throws -> URL {
        let writer = try Writer(root: root)
        try Data().write(to: writer.movie)
        return try writer.publish(.init(
            manifest: .init(date: .now, duration: 1, width: 1, height: 1),
            transcript: .init(text: text, words: []),
            events: .init(pointer: [], clicks: [], strokes: [])))
    }
    let marker = UUID().uuidString
    let first = try take(marker)
    let agent = try take("agent")
    let second = try take("second")
    _ = try take("unrelated")
    try await archive.keepPractice(first, lesson: Stage.drawAsk.index)
    try await archive.keepPractice(agent, lesson: Stage.juniperHold.index)
    let replaced = try await archive.keepPractice(second, lesson: Stage.drawAsk.index)
    let destination = try #require(replaced)
    let moved = try Reader().read(destination)
    #expect(moved.transcript.text == marker)
    if moved.transcript.text == marker { try manager.removeItem(at: destination) }
    let remaining = try await archive.list().clips.map(\.text).sorted()
    #expect(remaining == ["agent", "second", "unrelated"])
}
