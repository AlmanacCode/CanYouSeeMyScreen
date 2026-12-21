import CoreGraphics
import Testing
import Recording
@testable import App
@testable import Shortcut

@Test func eitherOrderOrSingleSnapshotStartsOnceAndFirstReleaseEnds() {
    let both = Shortcut.standard.flags
    for first in [CGEventFlags.maskControl, .maskSecondaryFn, both] {
        for remaining in [CGEventFlags.maskControl, .maskSecondaryFn, []] {
            var state = ShortcutState()
            var events = [ShortcutEvent]()
            for flags in [first, both, both.union(.maskShift), both, remaining, []] {
                if let event = state.handle(.flagsChanged, flags: flags, key: 59).event {
                    events.append(event)
                }
            }
            #expect(events == [.down, .up])
        }
    }
}

@Test func letterCanCompleteOrPrecedeModifiers() throws {
    let flags: CGEventFlags = [.maskControl, .maskShift, .maskAlternate]
    let shortcut = try #require(Shortcut(flags: flags, key: 7))
    for letterFirst in [true, false] {
        var state = ShortcutState(shortcut: shortcut)
        if letterFirst {
            #expect(!state.handle(.keyDown, flags: [], key: 7).swallow)
            #expect(state.handle(.flagsChanged, flags: flags, key: 58).event == .down)
        } else {
            #expect(state.handle(.flagsChanged, flags: flags, key: 58).event == nil)
            #expect(state.handle(.keyDown, flags: flags, key: 7).event == .down)
        }
        #expect(state.handle(.keyDown, flags: flags, key: 7, repeated: true).event == nil)
        #expect(state.reconcile(flags: flags, keyDown: false) == .up)
        #expect(state.handle(.keyUp, flags: flags, key: 7).event == nil)
    }
}

@Test func hoverAndDragShareInkWithRestDisplayAndLockBoundaries() {
    var trace = Trace(start: 0)
    var rendered = [Point]()
    var lifts = 0
    func input(_ ms: Int, _ x: Double, _ y: Double, _ display: UInt32 = 2,
               _ type: CGEventType = .mouseMoved, drawing: Bool = true) {
        let event = ShortcutMonitor.Input(type: type, timestamp: UInt64(ms) * 1_000_000,
                                          location: CGPoint(x: x, y: y), button: 0)
        trace.add(event, display: display, drawing: drawing) { point, begins in
            if begins { lifts += 1 }
            rendered.append(point)
        }
    }
    // Rounded start of the 468-sample external display trace.
    input(14, 827.66, 415.11)
    input(465, 820.83, 416.46)
    input(481, 810.43, 419.52)
    input(498, 793.05, 420.76)
    input(531, 772.50, 420.76)
    input(681, 772, 420)
    input(698, 773, 421)
    input(714, 772, 420)
    input(931, 700, 420)
    input(940, 700, 420, 2, .leftMouseDown)
    input(950, 680, 420, 2, .leftMouseDragged)
    input(960, 680, 420, 2, .leftMouseUp)
    input(970, 2, 420, 1)
    input(990, 23, 420, 1)
    input(1000, 90, 420, 1, drawing: false)
    input(1010, 190, 420, 1, drawing: false)
    #expect(trace.events.strokes.map { $0.points.count } == [4, 2, 2])
    #expect(trace.events.clicks.map(\.down) == [true, false])
    #expect(rendered == trace.events.strokes.flatMap(\.points))
    #expect(lifts == 3)
}

@Test func incompleteFirstPollIsNotARelease() {
    var state = ShortcutState()
    let flags = Shortcut.standard.flags
    #expect(state.cancel() == nil)
    #expect(state.handle(.flagsChanged, flags: .maskControl, key: 59).event == nil)
    #expect(state.handle(.flagsChanged, flags: flags, key: 63).event == .down)
    #expect(state.reconcile(flags: .maskControl, keyDown: false) == nil)
    #expect(state.reconcile(flags: .maskControl, keyDown: false) == nil)
    #expect(state.handle(.flagsChanged, flags: .maskControl, key: 63).event == .up)
    #expect(state.handle(.flagsChanged, flags: flags, key: 63).event == .down)
    #expect(state.reconcile(flags: flags, keyDown: false) == nil)
    #expect(state.reconcile(flags: .maskSecondaryFn, keyDown: false) == .up)
}
