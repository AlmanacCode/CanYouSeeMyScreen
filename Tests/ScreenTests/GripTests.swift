import CoreGraphics
import Foundation
import Testing
@testable import Shortcut
@testable import Transcription

private let fn = CGEventFlags.maskSecondaryFn
private let control = CGEventFlags.maskControl
private let both: CGEventFlags = [.maskSecondaryFn, .maskControl]

/// Replays keys in milliseconds the way the monitor does, including its timer.
private final class Keys {
    var state = ShortcutState()
    var flags: CGEventFlags = []
    var log = [String]()

    func wait(until ms: UInt64) {
        guard let since = state.looseSince, since + ShortcutState.settle <= ms * 1_000_000 else { return }
        note(state.expire(at: since + ShortcutState.settle), state.endedAt)
    }

    func note(_ event: ShortcutEvent?, _ time: UInt64?) {
        if let event { log.append("\(event.rawValue) \((event == .up ? state.endedAt ?? 0 : time ?? 0) / 1_000_000)") }
    }

    @discardableResult func modifier(_ next: CGEventFlags, _ ms: UInt64) -> Bool {
        wait(until: ms)
        flags = next
        let result = state.handle(.flagsChanged, flags: next, key: 63, at: ms * 1_000_000)
        note(result.event, ms * 1_000_000)
        note(state.takeLock(), ms * 1_000_000)
        return result.swallow
    }

    @discardableResult func key(_ key: CGKeyCode, _ ms: UInt64, down: Bool = true, repeated: Bool = false) -> Bool {
        wait(until: ms)
        let result = state.handle(down ? .keyDown : .keyUp, flags: flags, key: key, repeated: repeated, at: ms * 1_000_000)
        note(result.event, ms * 1_000_000)
        return result.swallow
    }
}

@Test func aSlipIsOneRecordingAndARealReleaseEndsWhenTheFirstKeyLifted() {
    let keys = Keys()
    keys.modifier(fn, 0)
    keys.modifier(both, 80)
    keys.modifier(control, 4000)
    keys.modifier(both, 4290)
    keys.modifier(fn, 7000)
    keys.modifier(both, 7100)
    #expect(keys.log == ["down 80"])
    keys.modifier(control, 9000)
    keys.modifier([], 9040)
    #expect(keys.log == ["down 80", "up 9000"])
    // One finger never leaves its key between two recordings.
    keys.modifier(both, 10_000)
    keys.modifier(control, 12_000)
    keys.modifier(both, 12_400)
    #expect(keys.log == ["down 80", "up 9000", "down 10000", "up 12000", "down 12400"])
}

@Test func spaceBelongsToUsWhileEitherKeyIsDownAndIsNeverTyped() {
    var keys = Keys()
    keys.modifier(both, 0)
    #expect(keys.key(49, 20))
    #expect(keys.key(49, 520, repeated: true))
    #expect(keys.key(49, 560, down: false))
    #expect(keys.key(49, 700))
    #expect(keys.key(49, 760, down: false))
    keys.modifier([], 900)
    #expect(keys.log == ["down 0", "lock 20"])
    #expect(!keys.key(49, 2000))
    #expect(!keys.key(49, 2050, down: false))

    keys = Keys()
    keys.modifier(both, 0)
    keys.modifier(control, 1000)
    #expect(keys.key(49, 1050))
    keys.modifier([], 1100)
    #expect(keys.log == ["down 0", "lock 1050"])

    keys = Keys()
    keys.modifier(fn, 0)
    keys.key(49, 30)
    keys.modifier(both, 50)
    #expect(keys.key(49, 400, repeated: true))
    #expect(keys.key(49, 450, down: false))
    #expect(keys.log == ["down 50", "lock 50"])
}

@Test func functionAloneStopsHandsFreeOnceAndNeverStartsAgain() {
    for press in [[fn], [fn, both], [control, both]] {
        let keys = Keys()
        keys.modifier(both, 0)
        keys.key(49, 100)
        keys.key(49, 150, down: false)
        keys.modifier(control, 300)
        keys.modifier([], 340)
        for (i, flags) in press.enumerated() { keys.modifier(flags, 5000 + UInt64(i) * 50) }
        let stopped = press.first == control ? 5050 : 5000
        #expect(keys.log == ["down 0", "lock 100", "up \(stopped)"])
        keys.modifier(control, 5900)
        keys.modifier(both, 6000)
        #expect(keys.log.count == 3)
        keys.modifier([], 6100)
        keys.modifier(both, 7000)
        #expect(keys.log.last == "down 7000")
    }
}

@Test func controlOrTypingAloneNeverStopsHandsFree() {
    let keys = Keys()
    keys.modifier(both, 0)
    keys.key(49, 100)
    keys.modifier(control, 200)
    keys.modifier([], 900)
    keys.modifier(control, 1500)
    #expect(!keys.key(8, 1550))
    keys.modifier([], 1600)
    #expect(!keys.key(0, 1700))
    keys.modifier([fn, .maskCommand], 1800)
    #expect(keys.log == ["down 0", "lock 100"])
}

@Test func anotherKeyOnlyMeansADifferentShortcutAtTheStart() {
    let keys = Keys()
    keys.modifier(both, 0)
    #expect(!keys.key(123, 200))
    #expect(keys.log == ["down 0", "cancel 200"])
    keys.modifier([], 300)
    keys.modifier(both, 1000)
    #expect(!keys.key(123, 1300))
    #expect(!keys.key(123, 2500))
    #expect(keys.log == ["down 0", "cancel 200", "down 1000"])
}

@Test func randomKeysNeverTypeASpaceMidGripOrLeaveARecordingRunning() {
    var random = SystemRandomNumberGenerator()
    for _ in 0..<20_000 {
        let keys = Keys()
        var time: UInt64 = 0
        var running = false
        for _ in 0..<14 {
            time += UInt64.random(in: 5...600, using: &random)
            switch Int.random(in: 0..<7, using: &random) {
            case 0, 1: keys.modifier(keys.flags.symmetricDifference(fn), time)
            case 2, 3: keys.modifier(keys.flags.symmetricDifference(control), time)
            case 4:
                keys.wait(until: time)
                let gripped = keys.state.gripped
                #expect(keys.key(49, time) == gripped)
                keys.key(49, time, down: false)
            case 5: keys.key(53, time)
            default: keys.key(0, time)
            }
        }
        keys.modifier([], time + 700)
        keys.modifier(fn, time + 1400)
        keys.modifier([], time + 1500)
        for event in keys.log {
            let name = event.split(separator: " ")[0]
            if name == "down" { #expect(!running); running = true }
            else if name != "lock" { #expect(running); running = false }
            else { #expect(running) }
        }
        #expect(!running)
    }
}

@Test func delayedControlAndLateSpaceSurviveUnrelatedHardwarePolls() {
    let keys = Keys()
    keys.modifier(fn, 0)
    keys.modifier(both, 788)
    for tick in stride(from: 800, through: 9300, by: 100) {
        let snapshot: CGEventFlags = tick.isMultiple(of: 200) ? [] : control
        let event = keys.state.reconcile(flags: snapshot, keyDown: false, physicalFn: false,
                                         at: UInt64(tick) * 1_000_000)
        #expect(event == nil)
    }
    #expect(keys.key(49, 9324))
    keys.modifier(control, 9403)
    keys.modifier([], 9440)
    #expect(keys.key(49, 9450, down: false))
    keys.modifier(fn, 21050)
    keys.modifier([], 21110)
    #expect(keys.log == ["down 788", "lock 9324", "up 21050"])
}

@Test func lockedTypingPassesEveryOrdinaryKeyWithEditingModifiers() {
    // Exercise reserved/system shortcuts here, never send them to the desktop.
    let modifiers: [CGEventFlags] = [.maskShift, .maskControl, .maskAlternate, .maskCommand]
    let modifierKeys: Set<CGKeyCode> = [54, 55, 56, 57, 58, 59, 60, 61, 62, 63]
    for mask in 0..<16 {
        let keys = Keys()
        keys.modifier(both, 0)
        keys.key(49, 90)
        keys.key(49, 91, down: false)
        keys.modifier([], 105)
        var flags: CGEventFlags = []
        for index in modifiers.indices where mask & (1 << index) != 0 { flags.insert(modifiers[index]) }
        keys.modifier(flags, 150)
        for code: CGKeyCode in 0...127 where !modifierKeys.contains(code) && code != 53 {
            let time = 200 + UInt64(code) * 80
            #expect(!keys.key(code, time))
            #expect(!keys.key(code, time + 20, repeated: true))
            #expect(!keys.key(code, time + 50, down: false))
        }
        keys.modifier([], 11000)
        keys.modifier(fn, 11100)
        #expect(keys.log == ["down 0", "lock 90", "up 11100"])
    }
}
