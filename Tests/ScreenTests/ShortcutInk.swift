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
                if let event = state.handle(.flagsChanged, flags: flags, key: 59, at: 0).event {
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
            #expect(!state.handle(.keyDown, flags: [], key: 7, at: 0).swallow)
            #expect(state.handle(.flagsChanged, flags: flags, key: 58, at: 0).event == .down)
        } else {
            #expect(state.handle(.flagsChanged, flags: flags, key: 58, at: 0).event == nil)
            #expect(state.handle(.keyDown, flags: flags, key: 7, at: 0).event == .down)
        }
        #expect(state.handle(.keyDown, flags: flags, key: 7, repeated: true, at: 0).event == nil)
        #expect(state.reconcile(flags: flags, keyDown: true, at: 0) == nil)
        #expect(state.reconcile(flags: flags, keyDown: false, at: 0) == nil)
        #expect(state.expire(at: ShortcutState.settle) == .up)
        #expect(state.handle(.keyUp, flags: flags, key: 7, at: 0).event == nil)
    }
}

@Test func hoverAndDragShareInkWithRestDisplayAndLockBoundaries() {
    var trace = Trace(start: 0)
    var rendered = [Point]()
    var lifts = 0
    func input(_ ms: Int, _ x: Double, _ y: Double, _ display: UInt32 = 2,
               _ type: CGEventType = .mouseMoved) {
        let event = ShortcutMonitor.Input(type: type, timestamp: UInt64(ms) * 1_000_000,
                                          location: CGPoint(x: x, y: y), button: 0)
        trace.add(event, display: display) { point, begins in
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
    trace.lift()
    input(1000, 90, 420, 1)
    input(1010, 190, 420, 1)
    #expect(trace.events.strokes.map { $0.points.count } == [4, 2, 2, 2])
    #expect(trace.events.clicks.map(\.down) == [true, false])
    #expect(rendered == trace.events.strokes.flatMap(\.points))
    #expect(lifts == 4)
}

@Test func incompleteFirstPollIsNotARelease() {
    var state = ShortcutState()
    let flags = Shortcut.standard.flags
    #expect(state.cancel() == nil)
    #expect(state.handle(.flagsChanged, flags: .maskControl, key: 59, at: 0).event == nil)
    #expect(state.handle(.flagsChanged, flags: flags, key: 63, at: 0).event == .down)
    #expect(state.reconcile(flags: .maskControl, keyDown: false, at: 0) == nil)
    #expect(state.reconcile(flags: .maskControl, keyDown: false, at: 0) == nil)
    #expect(state.handle(.flagsChanged, flags: .maskControl, key: 63, at: 0).event == nil)
    #expect(state.expire(at: ShortcutState.settle) == .up)
    #expect(state.handle(.flagsChanged, flags: flags, key: 63, at: 0).event == .down)
    #expect(state.reconcile(flags: flags, keyDown: false, at: 0) == nil)
    #expect(state.reconcile(flags: .maskSecondaryFn, keyDown: false, at: 0) == nil)
    #expect(state.expire(at: ShortcutState.settle) == .up)
}

@Test func escapePassesThroughAndCancelsOnlyTheCurrentTake() {
    let flags = Shortcut.standard.flags
    for locked in [false, true] {
        var state = ShortcutState()
        let idle = state.handle(.keyDown, flags: [], key: 53, at: 0)
        #expect(idle.event == nil && !idle.swallow)
        #expect(state.handle(.flagsChanged, flags: flags, key: 63, at: 0).event == .down)
        let heldEscape = state.handle(.keyDown, flags: flags, key: 53, repeated: true, at: 0)
        #expect(heldEscape.event == nil && !heldEscape.swallow)
        #expect(!state.handle(.keyUp, flags: flags, key: 53, at: 0).swallow)
        if locked {
            #expect(state.handle(.keyDown, flags: flags, key: 49, at: 0).event == .lock)
            #expect(state.handle(.flagsChanged, flags: [], key: 59, at: 0).event == nil)
        }
        let escape = state.handle(.keyDown, flags: locked ? [] : flags, key: 53, at: 0)
        #expect(escape.event == .cancel && !escape.swallow)
        #expect(state.handle(.flagsChanged, flags: [], key: 63, at: 0).event == nil)
    }
}

@Test func physicalFnReleaseAndInterruptedLockRecover() {
    var state = ShortcutState()
    let flags = Shortcut.standard.flags
    #expect(state.handle(.flagsChanged, flags: flags, key: 63, at: 0).event == .down)
    #expect(state.reconcile(flags: .maskControl, keyDown: false, physicalFn: true, at: 0) == nil)
    #expect(state.reconcile(flags: .maskControl, keyDown: false, physicalFn: false, at: 0) == nil)
    #expect(state.expire(at: ShortcutState.settle) == .up)
    #expect(state.handle(.flagsChanged, flags: flags, key: 63, at: 0).event == .down)
    #expect(state.handle(.keyDown, flags: flags, key: 49, at: 0).event == .lock)
    #expect(state.cancel() == .cancel)
    state.reset()
    #expect(!state.handle(.keyDown, flags: [], key: 49, repeated: true, at: 0).swallow)
    #expect(state.handle(.flagsChanged, flags: flags, key: 59, at: 0).event == .down)
}

@Test func longLockedMovementBoundsSavedInkAndPreservesEndpoints() {
    var trace = Trace(start: 0)
    var rendered = 0
    for i in 0...50_000 {
        let event = ShortcutMonitor.Input(type: .mouseMoved, timestamp: UInt64(i) * 20_000_000,
                                          location: CGPoint(x: (i * 5) % 600, y: 30), button: 0)
        trace.add(event, display: 1) { _, _ in rendered += 1 }
    }
    #expect(rendered == 50_001)
    #expect(trace.events.strokes.count == 1)
    #expect(trace.events.strokes.first?.points.first?.time == 0)
    #expect(trace.events.strokes.last?.points.last?.time == 1000)
    #expect(trace.events.strokes.flatMap(\.points).count <= Trace.pointLimit)
}

@Test func fastSpaceLocksInEitherOrderAndTheNextPressStops() {
    let both = Shortcut.standard.flags
    for (first, key) in [(CGEventFlags.maskControl, CGKeyCode(59)), (.maskSecondaryFn, 63)] {
        var state = ShortcutState()
        #expect(state.handle(.flagsChanged, flags: first, key: key, at: 0).event == nil)
        #expect(state.handle(.flagsChanged, flags: both, key: key == 59 ? 63 : 59, at: 0).event == .down)
        let space = state.handle(.keyDown, flags: both, key: 49, at: 0)
        #expect(space.event == .lock && space.swallow)
        #expect(state.handle(.keyDown, flags: both, key: 49, repeated: true, at: 0).swallow)
        #expect(state.handle(.flagsChanged, flags: first, key: key == 59 ? 63 : 59, at: 0).event == nil)
        #expect(state.handle(.flagsChanged, flags: [], key: key, at: 0).event == nil)
        #expect(state.handle(.keyUp, flags: [], key: 49, at: 0).swallow)
        #expect(state.handle(.flagsChanged, flags: both, key: 63, at: 0).event == .up)
    }
}

// Construct events without posting them or installing a global tap.
@Test @MainActor func modifierSourcesCannotReleaseEachOthersKeys() throws {
    let source = try #require(CGEventSource(stateID: .privateState))
    let other = try #require(CGEventSource(stateID: .privateState))
    var events = [ShortcutEvent]()
    var times = [UInt64]()
    let monitor = ShortcutMonitor { event, time in
        events.append(event)
        times.append(time)
    }
    defer { monitor.stop() }
    func modifier(_ sender: CGEventSource, _ code: CGKeyCode, _ flags: CGEventFlags) throws {
        let event = try #require(CGEvent(keyboardEventSource: sender, virtualKey: code, keyDown: true))
        event.type = .flagsChanged
        event.flags = flags
        event.setIntegerValueField(.eventSourceUnixProcessID, value: 0)
        _ = monitor.receive(.flagsChanged, event)
    }
    try modifier(source, 56, .maskSecondaryFn)
    try modifier(source, 59, .maskControl)
    try modifier(source, 63, Shortcut.standard.flags)
    try modifier(other, 63, [])
    try modifier(source, 56, [])
    #expect(events == [.warm, .down])
    #expect(times.first == times.last)
    try modifier(source, 63, .maskControl)
    try modifier(source, 59, [])
    #expect(events == [.warm, .down, .up])
}

@Test @MainActor func leftPressKeepsItsMeaningAfterRecordingStops() throws {
    let source = try #require(CGEventSource(stateID: .privateState))
    for stop in [false, true] {
        var events = [ShortcutEvent]()
        let monitor = ShortcutMonitor { event, _ in events.append(event) }
        defer { monitor.stop() }
        func key(_ code: CGKeyCode, _ flags: CGEventFlags, _ type: CGEventType = .flagsChanged) throws {
            let event = try #require(CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true))
            event.type = type
            event.flags = flags
            event.setIntegerValueField(.eventSourceUnixProcessID, value: 0)
            _ = monitor.receive(type, event)
        }
        func mouse(_ type: CGEventType, swallowed: Bool, flags: CGEventFlags) throws {
            let event = try #require(CGEvent(mouseEventSource: source, mouseType: type,
                                            mouseCursorPosition: CGPoint(x: 5, y: 5), mouseButton: .left))
            event.flags = [.maskControl, .maskShift]
            let result = monitor.click(type, event)
            #expect(result == swallowed)
            #expect(event.flags == flags)
        }
        let both = Shortcut.standard.flags
        try key(63, both)
        if stop {
            try key(49, both, .keyDown)
            monitor.stopRegion = CGRect(x: 0, y: 0, width: 10, height: 10)
        }
        let original: CGEventFlags = [.maskControl, .maskShift]
        try mouse(.leftMouseDown, swallowed: stop, flags: stop ? original : .maskShift)
        try key(63, .maskControl)
        try key(59, [])
        #expect(events == (stop ? [.warm, .down, .lock, .up] : [.warm, .down, .up]))
        try mouse(.leftMouseDragged, swallowed: stop, flags: stop ? original : .maskShift)
        try mouse(.leftMouseUp, swallowed: stop, flags: stop ? original : .maskShift)
        try mouse(.leftMouseDown, swallowed: false, flags: original)
        try mouse(.leftMouseUp, swallowed: false, flags: original)
    }
}

@Test @MainActor func handsFreeSurvivesTapTimeoutAndShiftUntilFunction() throws {
    var events = [ShortcutEvent]()
    let monitor = ShortcutMonitor { event, _ in events.append(event) }
    defer { monitor.stop() }
    let source = try #require(CGEventSource(stateID: .privateState))
    func send(_ key: CGKeyCode, _ flags: CGEventFlags, _ type: CGEventType = .flagsChanged) throws {
        let event = try #require(CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true))
        event.flags = flags
        event.setIntegerValueField(.eventSourceUnixProcessID, value: 0)
        _ = monitor.receive(type, event)
    }
    try send(63, Shortcut.standard.flags)
    try send(49, Shortcut.standard.flags, .keyDown)
    try send(49, Shortcut.standard.flags, .keyUp)
    try send(63, .maskControl)
    try send(59, [])
    try send(0, [], .tapDisabledByTimeout)
    try send(56, .maskShift)
    try send(0, .maskShift, .keyDown)
    try send(0, .maskShift, .keyUp)
    try send(56, [])
    #expect(events == [.warm, .down, .lock])
    try send(63, .maskSecondaryFn)
    #expect(events == [.warm, .down, .lock, .up])
}
