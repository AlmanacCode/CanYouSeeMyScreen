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

@Test func savedPracticeRequiresSpaceOnlyForHandsFree() {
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
            if start == .handsHold && !locked {
                #expect(result.next == .handsHold)
                #expect(flow.stage == .handsHold)
                #expect(result.notice != nil)
            } else {
                #expect(result.next == destination)
            }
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

@Test func savingWithoutCopyOffersRetry() {
    var flow = SetupFlow(stage: .juniperHold)
    flow.shortcut(.down)
    flow.shortcut(.up)
    let result = flow.result(.saved(.init(folder: exampleFolder, text: "", copied: false)))
    #expect(result.next == .juniperHold)
    #expect(result.notice != nil)
    #expect(flow.draft.isEmpty)
}

@Test func practiceRequiresTheCompleteRecordingExactlyOnce() {
    var flow = SetupFlow(stage: .juniperHold)
    flow.shortcut(.down)
    flow.shortcut(.up)
    flow.paste(exampleFolder.lastPathComponent)
    flow.stage = flow.result(.saved(.init(folder: exampleFolder, text: "Try this.", copied: true))).next
    #expect(flow.stage == .manual)
    #expect(flow.paste("Try this.") != nil)
    #expect(flow.paste(Library.paste("", folder: exampleFolder)) != nil)
    #expect(flow.stage == .manual)
    #expect(flow.draft.isEmpty)
    let expected = Library.paste("Try this.", folder: exampleFolder)
    flow.paste(expected)
    flow.paste(expected)
    #expect(flow.draft == expected)
    #expect(flow.stage == .pasted)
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
    #expect(view.accessibilitySelectedTextRange() == NSRange(location: 0, length: 0))
    view.receivePaste("A request.")
    #expect(view.accessibilitySelectedTextRange() == NSRange(location: 10, length: 0))
    #expect(view.accessibilityValue() as? String == "A request.")
    let suffix = "\n" + Library.paste("", folder: exampleFolder)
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

