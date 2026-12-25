import AppKit
import Carbon
import os

private let log = Logger(subsystem: "dev.almanac.cysms", category: "shortcut")

public enum ShortcutEvent: String, Sendable {
    case warm, down, up, lock, cancel
}

public struct Shortcut: Sendable {
    public static let modifiers: CGEventFlags = [
        .maskControl, .maskSecondaryFn, .maskShift, .maskAlternate, .maskCommand
    ]
    public let flags: CGEventFlags
    public let key: CGKeyCode?

    public init?(flags: CGEventFlags, key: CGKeyCode? = nil) {
        let bindableKeys: Set<CGKeyCode> = [
            0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 12, 13, 14, 15, 16, 17,
            18, 19, 20, 21, 22, 23, 25, 26, 28, 29, 31, 32, 34, 35, 37, 38, 40, 45, 46
        ]
        guard !flags.isEmpty, flags.isSubset(of: Self.modifiers) else { return nil }
        if let key {
            guard bindableKeys.contains(key), flags.rawValue.nonzeroBitCount >= 2 else { return nil }
        } else {
            guard flags.rawValue.nonzeroBitCount >= 2, !flags.contains(.maskCommand) else { return nil }
        }
        self.flags = flags
        self.key = key
    }

    func includesModifier(_ code: CGKeyCode) -> Bool {
        switch Int(code) {
        case kVK_Function: flags.contains(.maskSecondaryFn)
        case kVK_Control, kVK_RightControl: flags.contains(.maskControl)
        case kVK_Shift, kVK_RightShift: flags.contains(.maskShift)
        case kVK_Option, kVK_RightOption: flags.contains(.maskAlternate)
        case kVK_Command, kVK_RightCommand: flags.contains(.maskCommand)
        default: false
        }
    }

    public static let standard = Shortcut(flags: [.maskControl, .maskSecondaryFn])!
}

// Independent of WindowServer so the same transitions can be exercised in the demo.
//
// The grip is what the fingers do: closed when every key is down, loose when one
// has lifted, open when all have. A loose grip that closes again within `settle`
// never happened. The phase is what the grip means.
public struct ShortcutState {
    /// The only gesture timer. It forgives a slip and separates a tap from a hold.
    public static let settle: UInt64 = 300_000_000

    private enum Phase {
        case idle, held, lockedHeld, locked
    }

    public let shortcut: Shortcut
    private var phase = Phase.idle
    private var pressedAt: UInt64 = 0
    private var observedGrip = false
    private var letterDown = false
    fileprivate private(set) var functionDown = false
    private var spaceDown = false
    private var awaitingRelease = false
    private var consumed = Set<CGKeyCode>()
    /// When the first key lifted, while the others are still down.
    public private(set) var looseSince: UInt64?
    /// When the recording really ended. A loose grip is only judged later.
    public private(set) var endedAt: UInt64?
    /// Space was already down when the last key arrived.
    public private(set) var lockPending = false

    public init(shortcut: Shortcut = .standard) {
        self.shortcut = shortcut
    }

    public var gripped: Bool { phase == .held || phase == .lockedHeld }

    fileprivate var locked: Bool { phase == .locked || phase == .lockedHeld }

    private var functionStops: Bool {
        shortcut.key == nil && shortcut.flags.contains(.maskSecondaryFn)
    }

    public mutating func cancel() -> ShortcutEvent? {
        guard phase != .idle else { return nil }
        awaitingRelease = phase != .locked
        phase = .idle
        looseSince = nil
        lockPending = false
        return .cancel
    }

    public mutating func reset() {
        self = ShortcutState(shortcut: shortcut)
    }

    public mutating func takeLock() -> ShortcutEvent? {
        guard lockPending, phase == .held else { return nil }
        lockPending = false
        phase = .lockedHeld
        return .lock
    }

    fileprivate mutating func joinHandsFree(holdingChord: Bool) {
        phase = holdingChord ? .lockedHeld : .locked
        endedAt = nil
        lockPending = false
        spaceDown = false
    }

    /// Ends a grip that stayed loose for longer than a slip.
    public mutating func expire(at time: UInt64) -> ShortcutEvent? {
        guard let since = looseSince, time >= since, time - since >= Self.settle else { return nil }
        return open(at: since)
    }

    private mutating func open(at time: UInt64) -> ShortcutEvent? {
        looseSince = nil
        lockPending = false
        if phase == .lockedHeld { phase = .locked }
        guard phase == .held else { return nil }
        phase = .idle
        endedAt = time
        // One finger may rest on its key and start the next recording with the other.
        awaitingRelease = false
        return .up
    }

    public mutating func reconcile(
        flags: CGEventFlags, keyDown: Bool, physicalFn: Bool? = nil, at time: UInt64
    ) -> ShortcutEvent? {
        var flags = flags
        guard gripped else { return nil }
        if let physicalFn {
            if physicalFn { flags.insert(.maskSecondaryFn) } else { flags.remove(.maskSecondaryFn) }
        }
        // A synthetic chord may never appear in hardware. Only infer a
        // release after this same source observed every key of this hold.
        if flags.isSuperset(of: shortcut.flags), shortcut.key == nil || keyDown {
            observedGrip = true
        }
        guard observedGrip else { return nil }
        letterDown = keyDown
        if !flags.contains(.maskSecondaryFn) { functionDown = false }
        // Polling can lag an event, so it may loosen the grip but never close it.
        return settle(flags, closes: false, at: time)
    }

    private mutating func settle(_ flags: CGEventFlags, closes: Bool, at time: UInt64) -> ShortcutEvent? {
        if let event = expire(at: time) { return event }
        let present = flags.intersection(shortcut.flags)
        if present.isEmpty && !letterDown {
            awaitingRelease = false
            spaceDown = false
            return gripped ? open(at: looseSince ?? time) : nil
        }
        guard gripped else { return nil }
        if present == shortcut.flags && (shortcut.key == nil || letterDown) {
            if closes { looseSince = nil }
        } else if looseSince == nil {
            looseSince = time
        }
        return nil
    }

    public mutating func handle(
        _ type: CGEventType, flags: CGEventFlags, key: CGKeyCode, repeated: Bool = false, at time: UInt64
    ) -> (event: ShortcutEvent?, swallow: Bool) {
        var swallow = false
        if type == .keyUp {
            if key == 49 { spaceDown = false }
            swallow = consumed.remove(key) != nil
            guard key == shortcut.key else { return (nil, swallow) }
            letterDown = false
        } else if type == .keyDown {
            if repeated { return (nil, consumed.contains(key)) }
            consumed.remove(key)
            if key == shortcut.key { letterDown = true }
        }
        if type == .flagsChanged || type == .keyUp {
            return advance(flags, activation: type == .flagsChanged, swallow: swallow, at: time)
        }
        guard type == .keyDown else { return (nil, false) }
        if let event = expire(at: time) {
            // The grip was already open when this key arrived.
            return (event, false)
        }
        if key == 53 { return (cancel(), false) }
        if key == 49 {
            if gripped {
                consumed.insert(key)
                guard phase == .held else { return (nil, true) }
                phase = .lockedHeld
                return (.lock, true)
            }
            spaceDown = phase == .idle && !flags.intersection(shortcut.flags).isEmpty
            return (nil, false)
        }
        if gripped && key != shortcut.key {
            // Once the hold is committed, only Escape can discard it.
            guard phase == .held, time - min(time, pressedAt) < Self.settle else { return (nil, false) }
            return (cancel(), false)
        }
        let result = advance(flags, activation: key == shortcut.key, swallow: false, at: time)
        if result.event != nil {
            consumed.insert(key)
            return (result.event, true)
        }
        return result
    }

    private mutating func advance(
        _ flags: CGEventFlags, activation: Bool, swallow: Bool, at time: UInt64
    ) -> (event: ShortcutEvent?, swallow: Bool) {
        let functionPressed = activation && flags.contains(.maskSecondaryFn) && !functionDown
        if activation { functionDown = flags.contains(.maskSecondaryFn) }
        if let event = settle(flags, closes: true, at: time) { return (event, swallow) }
        let modifiers = flags.intersection(Shortcut.modifiers)
        if phase == .locked, functionStops, functionPressed, modifiers.isSubset(of: shortcut.flags) {
            return (stop(at: time), swallow)
        }
        guard activation, !awaitingRelease, phase == .idle || phase == .locked,
              modifiers == shortcut.flags, shortcut.key == nil || letterDown else { return (nil, swallow) }
        if phase == .locked { return (stop(at: time), swallow) }
        observedGrip = false
        phase = .held
        pressedAt = time
        endedAt = nil
        looseSince = nil
        lockPending = spaceDown
        if spaceDown { consumed.insert(49) }
        return (.down, swallow)
    }

    // The press that stops a recording never starts the next one.
    private mutating func stop(at time: UInt64) -> ShortcutEvent {
        phase = .idle
        awaitingRelease = true
        endedAt = time
        return .up
    }
}

struct TapPolicy: Equatable {
    let keyboard: Bool
    let mouse: Bool

    init(paused: Bool, recording: Bool) {
        keyboard = !paused
        mouse = !paused && recording
    }
}

// Create, start and stop on the main thread. The callback must enqueue any heavy work.
@MainActor public final class ShortcutMonitor {
    public struct Input: Sendable {
        public let type: CGEventType
        public let timestamp: UInt64
        public let location: CGPoint
        public let button: Int
    }
    public var canStart: @MainActor () -> Bool = { true }
    public var onCancel: (@MainActor () -> Void)?
    public var onInterruption: (@MainActor (String) -> Void)?
    public var onInput: (@MainActor (Input) -> Void)?
    private var watched: UInt64 = 0
    // Private event sources have their own modifier state. Mixing that
    // state with the Mac keyboard can manufacture a release in either direction.
    private var gripSource: Int64?
    // The process that posted a private hold can exit without releasing
    // its keys. A physical modifier poll cannot see that private state.
    private var gripSender: pid_t?
    public var stopRegion: CGRect?
    private enum LeftPress { case plain, stop }
    private var leftPress: LeftPress?
    private var clickTap: CFMachPort?
    private var pasteTap: CFMachPort?
    private var consumedEscape = false
    private var state: ShortcutState
    private let onEvent: @MainActor (ShortcutEvent, UInt64) -> Void
    public var filterPaste: ((pid_t, Bool) -> Bool)?
    /// Only valid inside the input callback. Do not retain the proxy.
    public var onLock: ((CGEventTapProxy) -> Void)?
    public var onFunctionDown: (() -> Void)?
    /// Only a witnessed Fn-Space can arm a later standalone Control, tapped or held.
    public var onFnSpace: (() -> Bool)?
    public var onJoinReset: (() -> Void)?
    public var joinHandsFree: ((UInt64) -> Bool)?
    var mouseDown: () -> Bool = { NSEvent.pressedMouseButtons != 0 }
    private var fnSource: Int64?
    private var joinSource: Int64?
    private var controlCandidate: CGKeyCode? { didSet { controlHold?.cancel(); controlHold = nil } }
    private var controlHold: Task<Void, Never>?
    private var controlDown = false
    private var heldKeyCount = 0

    private func resetJoin() {
        if joinSource != nil { onJoinReset?() }
        joinSource = nil
        fnSource = nil
        controlCandidate = nil
        heldKeyCount = 0
        controlDown = false
    }

    /// Whether another app still owns the words. Its Escape must reach it, once,
    /// from the person's own key. Otherwise the key is ours and goes no further.
    public var passesEscape: () -> Bool = { false }
    /// Escape outside a recording. Returns true when it was ours.
    public var onIdleEscape: @MainActor () -> Bool = { false }
    /// One key has lifted and may still come back.
    public var loose: Bool { state.looseSince != nil }
    private var pointerTimer: Timer?
    private var lastPointerSample: UInt64?
    private var longestPointerGap: UInt64 = 0
    private var pointerSamples = 0
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var suspended = false
    private var sleeping = false
    private var sessionInactive = false
    private var paused: Bool { suspended || sleeping || sessionInactive }

    public init(
        shortcut: Shortcut = .standard, onEvent: @escaping @MainActor (ShortcutEvent, UInt64) -> Void
    ) {
        self.state = ShortcutState(shortcut: shortcut)
        self.onEvent = onEvent
    }

    public static var accessibilityTrusted: Bool { AXIsProcessTrusted() }
    public static var inputMonitoringGranted: Bool { CGPreflightListenEventAccess() }

    @discardableResult
    public func start() -> Bool {
        precondition(Thread.isMainThread)
        guard tap == nil else {
            tick()
            return true
        }
        // Wispr also listens for Fn, and hides Fn and Escape from everyone after
        // it. Session taps run newest first, so our place there would depend on
        // which app opened last. The HID tap always runs before all of them.
        // Observe clicks and scrolls at the same tap as Control. The recording
        // mouse tap is disabled while idle and would miss Control-click.
        let keys: [CGEventType] = [.flagsChanged, .keyDown, .keyUp, .scrollWheel,
                                    .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp,
                                    .otherMouseDown, .otherMouseUp]
        guard let (port, runLoopSource) = install(keys, at: .cghidEventTap) ?? install(keys) else { return false }
        tap = port
        source = runLoopSource
        // The session sees Wispr's paste after the HID keyboard tap.
        guard let (pasteTap, pasteSource) = install([.keyDown, .keyUp], callback: pasteCallback),
              let (clickTap, clickSource) = install([
                  .leftMouseDown, .leftMouseDragged, .leftMouseUp, .rightMouseDown, .rightMouseUp,
                  .otherMouseDown, .otherMouseUp
              ], callback: clickCallback)
        else {
            tearDown()
            return false
        }
        self.pasteTap = pasteTap
        self.clickTap = clickTap
        for source in [pasteSource, clickSource] {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }
        rearm()
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        let center = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification,
            NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification
        ] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) {
                [weak self] notification in
                let name = notification.name
                MainActor.assumeIsolated { self?.workspaceChanged(name) }
            })
        }
        return true
    }

    private func install(
        _ types: [CGEventType], at location: CGEventTapLocation = .cgSessionEventTap,
        options: CGEventTapOptions = .defaultTap, callback: @escaping CGEventTapCallBack = eventCallback
    ) -> (CFMachPort, CFRunLoopSource)? {
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let port = CGEvent.tapCreate(
            tap: location, place: options == .listenOnly ? .tailAppendEventTap : .headInsertEventTap,
            options: options, eventsOfInterest: mask, callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return nil }
        guard let runLoopSource = CFMachPortCreateRunLoopSource(nil, port, 0) else {
            CFMachPortInvalidate(port)
            return nil
        }
        return (port, runLoopSource)
    }

    // The host can also bind its screen-lock/session lifecycle to these methods.
    public func suspend() {
        suspended = true
        interrupt()
        rearm()
    }

    public func resume() {
        suspended = false
        rearm()
        tick()
    }

    public func stop() {
        precondition(Thread.isMainThread)
        tearDown()
        interrupt()
        state = ShortcutState(shortcut: state.shortcut)
        suspended = false
        sleeping = false
        sessionInactive = false
    }


    private func tearDown() {
        timer?.invalidate()
        timer = nil
        for observer in observers { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        observers.removeAll()
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        stopPointer()
        if let clickTap { CFMachPortInvalidate(clickTap) }
        if let pasteTap { CFMachPortInvalidate(pasteTap) }
        clickTap = nil
        leftPress = nil
        pasteTap = nil
        consumedEscape = false
        source = nil
        tap = nil
    }

    private func workspaceChanged(_ name: Notification.Name) {
        switch name {
        case NSWorkspace.willSleepNotification: sleeping = true
        case NSWorkspace.didWakeNotification: sleeping = false
        case NSWorkspace.sessionDidResignActiveNotification: sessionInactive = true
        case NSWorkspace.sessionDidBecomeActiveNotification: sessionInactive = false
        default: return
        }
        rearm()
        tick()
    }

    // A disabled event does not identify the port. Reconcile both ports
    // against the current gesture, including when returning from suspension.
    private func rearm() {
        let policy = TapPolicy(paused: paused, recording: timer != nil)
        func set(_ port: CFMachPort?, enabled: Bool) {
            guard let port, CGEvent.tapIsEnabled(tap: port) != enabled else { return }
            CGEvent.tapEnable(tap: port, enable: enabled)
            let name = port === tap ? "keyboard" : port === pasteTap ? "paste" : "click"
            log.notice("\(name, privacy: .public) tap enabled=\(enabled, privacy: .public)")
        }
        set(tap, enabled: policy.keyboard)
        // Setup can lose focus while Flow is finishing. Its pending paste
        // still needs filtering even when shortcut capture is suspended.
        set(pasteTap, enabled: !sleeping && !sessionInactive)
        if paused { leftPress = nil }
        set(clickTap, enabled: policy.mouse || leftPress != nil)
    }

    // The down edge owns the complete button sequence. The person may
    // release the shortcut before finishing a drag or a click on Stop.
    func click(_ type: CGEventType, _ event: CGEvent) -> Bool {
        switch type {
        case .leftMouseDown:
            leftPress = nil
            guard !paused, timer != nil else { rearm(); return false }
            if state.locked, stopRegion?.contains(event.location) == true {
                leftPress = .stop
                _ = state.cancel()
                emit(.up)
            } else if state.gripped {
                leftPress = .plain
            }
        case .leftMouseDragged, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp:
            break
        default:
            if type == .tapDisabledByTimeout { log.notice("click tap disabled by timeout") }
            leftPress = nil
            rearm()
            return false
        }
        defer {
            if type == .leftMouseUp, leftPress != nil {
                leftPress = nil
                if timer == nil { rearm() }
            }
        }
        let left = type == .leftMouseDown || type == .leftMouseUp || type == .leftMouseDragged
        if timer != nil, type != .leftMouseDragged, !left || leftPress != .stop {
            onInput?(Input(type: type, timestamp: DispatchTime.now().uptimeNanoseconds,
                           location: event.location, button: Int(event.getIntegerValueField(.mouseEventButtonNumber))))
        }
        guard left else { return false }
        switch leftPress {
        case .stop: return true
        case .plain: event.flags.subtract(state.shortcut.flags)
        case nil: break
        }
        return false
    }

    fileprivate func pasteKey(_ type: CGEventType, _ event: CGEvent) -> Bool {
        guard type == .keyDown || type == .keyUp else {
            rearm()
            return false
        }
        guard !sleeping, !sessionInactive, event.getIntegerValueField(.keyboardEventKeycode) == 9,
              event.flags.contains(.maskCommand), let filterPaste else { return false }
        return filterPaste(pid_t(truncatingIfNeeded: event.getIntegerValueField(.eventSourceUnixProcessID)),
                           type == .keyDown)
    }

    func receive(_ type: CGEventType, _ event: CGEvent, proxy: CGEventTapProxy? = nil) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            // A timeout signals lost events, not a key release. Re-enable the
            // port at the notification, then reconcile a witnessed physical hold.
            // Hands-free has no held keys to reconcile.
            resetJoin()
            log.notice("keyboard tap interrupted; restoring input")
            if let tap, !paused { CGEvent.tapEnable(tap: tap, enable: true) }
            if type == .tapDisabledByUserInput { interrupt("macOS restricted keyboard input.") }
            else if tap != nil { tick() }
            return false
        }
        if type != .flagsChanged && type != .keyDown && type != .keyUp {
            if controlCandidate != nil { log.notice("join dropped by pointer event=\(type.rawValue, privacy: .public)") }
            controlCandidate = nil
            return false
        }
        guard !paused, !IsSecureEventInputEnabled() else {
            interrupt("macOS restricted keyboard input.")
            return false
        }

        // HID timestamps on Apple silicon can be Mach ticks. Polls, pointer
        // samples and capture all use uptime nanoseconds. Stamp once at entry.
        let now = DispatchTime.now().uptimeNanoseconds
        // The dictation bridge posts its own modifier and Space events.
        let pid = event.getIntegerValueField(.eventSourceUnixProcessID)
        guard pid != Int64(getpid()) else { return false }
        let source = event.getIntegerValueField(.eventSourceStateID)
        let key = CGKeyCode(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
        let repeated = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        if type == .flagsChanged {
            if state.gripped && source != gripSource { return false }
            // Navigation and function-row keys can carry the Fn bit. Only
            // an actual Fn press can identify the start of a dictation.
            if key == kVK_Function, event.flags.contains(.maskSecondaryFn),
               !state.functionDown, !state.locked, !state.gripped {
                resetJoin()
                fnSource = source
                onFunctionDown?()
                if state.shortcut.flags.contains(.maskSecondaryFn) { emit(.warm, at: now) }
            }
            // Unrelated modifier snapshots cannot open or close a grip.
            guard state.shortcut.includesModifier(key) else {
                controlCandidate = nil
                return false
            }
        }
        let flags = event.flags.intersection(Shortcut.modifiers)
        if type == .keyDown, !repeated,
           key == kVK_Escape || (key == kVK_Space && flags == .maskSecondaryFn && joinSource != nil) {
            resetJoin()
        }
        if type == .keyDown, key == kVK_Space, !repeated, flags == .maskSecondaryFn,
           state.functionDown, fnSource == source, !state.gripped, !state.locked,
           state.shortcut.flags == Shortcut.standard.flags, state.shortcut.key == nil {
            resetJoin()
            let watching = onFnSpace?() == true
            if watching { joinSource = source }
            log.notice("Fn + Space seen, watching for Control=\(watching, privacy: .public)")
        }
        var next = state
        if key == 53, type == .keyUp || repeated, consumedEscape {
            if type == .keyUp { consumedEscape = false }
            return true
        }
        let result = next.handle(type, flags: event.flags, key: key, repeated: repeated, at: now)
        var joining = false
        if let joinSource {
            // Every intervening event invalidates the press, including
            // key repeats, Control-arrows, Control-click and Control-scroll.
            let candidate = controlCandidate
            controlCandidate = nil
            if type == .keyDown && !repeated { heldKeyCount += 1 }
            if type == .keyUp { heldKeyCount = max(0, heldKeyCount - 1) }
            if type == .flagsChanged, source == joinSource, key == kVK_Control || key == kVK_RightControl {
                if flags == .maskControl, !controlDown, heldKeyCount == 0,
                   !mouseDown(), !state.functionDown {
                    controlCandidate = key
                    watchHold(source: source, pid: pid)
                }
                if flags.contains(.maskControl), !controlDown {
                    log.notice("Control seen joinable=\(self.controlCandidate != nil, privacy: .public) onlyControl=\(flags == .maskControl, privacy: .public) heldKeys=\(self.heldKeyCount, privacy: .public) mouse=\(self.mouseDown(), privacy: .public) fn=\(self.state.functionDown, privacy: .public)")
                }
                controlDown = flags.contains(.maskControl)
                joining = (flags.isEmpty && candidate == key) || result.event == .down
            }
        }
        if (joining || result.event == .down) && !canStart() {
            resetJoin()
            log.notice("chord rejected while unavailable")
            return false
        }
        if joining {
            guard joinHandsFree?(now) == true else {
                log.notice("join refused: Wispr session not confirmed")
                resetJoin()
                return false
            }
            next.joinHandsFree(holdingChord: result.event == .down)
        }
        if result.event == .cancel { onCancel?() }
        if result.event == .down || joining { grip(source: source, pid: pid) }
        state = next
        // The local chord may outlive Fn during staggered release. Only
        // forward Space in key order while Fn is still physically present.
        if result.event == .lock, state.functionDown, event.flags.contains(.maskSecondaryFn), let proxy {
            onLock?(proxy)
        }
        if joining {
            emit(.down, at: now)
            emit(.lock, at: now)
        } else {
            emit(result.event, at: result.event == .up ? state.endedAt ?? now : now)
            emit(state.takeLock(), at: now)
        }
        watchLoose()
        if key == 53, type == .keyDown, !repeated {
            consumedEscape = result.event == .cancel ? !passesEscape() : result.event == nil && onIdleEscape()
            return consumedEscape
        }
        return result.swallow
    }

    private func grip(source: Int64, pid: Int64) {
        resetJoin()
        gripSource = source
        gripSender = source != Int64(CGEventSourceStateID.hidSystemState.rawValue)
            && source != Int64(CGEventSourceStateID.combinedSessionState.rawValue)
            && pid > 1 ? pid_t(exactly: pid) : nil
        log.notice("hardware grip=\(source == CGEventSourceStateID.hidSystemState.rawValue, privacy: .public)")
    }

    // People hold Control and keep talking. Waiting for the release would leave
    // those words out of the video. Any other input clears the candidate first.
    private func watchHold(source: Int64, pid: Int64) {
        controlHold = Task { [weak self] in
            try? await Task.sleep(nanoseconds: ShortcutState.settle)
            guard !Task.isCancelled, let self else { return }
            guard !paused, !IsSecureEventInputEnabled(), !mouseDown() else {
                log.notice("join refused: input unavailable")
                return
            }
            let now = DispatchTime.now().uptimeNanoseconds
            guard canStart() else {
                log.notice("join refused: recorder unavailable")
                resetJoin()
                return
            }
            guard joinHandsFree?(now) == true else {
                log.notice("join refused: Wispr session not confirmed")
                resetJoin()
                return
            }
            grip(source: source, pid: pid)
            state.joinHandsFree(holdingChord: false)
            log.notice("joined by holding Control")
            emit(.down, at: now)
            emit(.lock, at: now)
        }
    }

    // Polling runs every 100 ms. A finished hold should not wait for the next one.
    private func watchLoose(polled: Bool = false) {
        guard let since = state.looseSince, since != watched else { return }
        watched = since
        log.notice("one key lifted polled=\(polled, privacy: .public)")
        DispatchQueue.main.asyncAfter(deadline: DispatchTime(uptimeNanoseconds: since + ShortcutState.settle)) {
            [weak self] in
            guard let self, state.looseSince == since else { return }
            let now = max(DispatchTime.now().uptimeNanoseconds, since + ShortcutState.settle)
            let event = state.expire(at: now)
            emit(event, at: state.endedAt ?? now)
        }
    }

    // A stop already handled by the owner must not report a second interruption.
    @discardableResult public func endGesture() -> Bool {
        resetJoin()
        let active = state.cancel() != nil
        state.reset()
        guard active else { return false }
        timer?.invalidate()
        timer = nil
        stopPointer()
        rearm()
        return true
    }

    public func interrupt(_ reason: String = "The recording shortcut was interrupted.") {
        guard endGesture() else { return }
        log.notice("cancel \(reason, privacy: .public)")
        if let onInterruption { onInterruption(reason) }
        else { onEvent(.up, DispatchTime.now().uptimeNanoseconds) }
    }

    private func reconcileWhileActive() {
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
        // One position per frame drives display choice, recording and live ink.
        // High-rate mice must never enqueue thousands of callbacks on the UI thread.
        let pointer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.samplePointer() }
        }
        pointerTimer = pointer
        // Establish the anchor on the first turn after the shortcut callback.
        // Do not wait two sampling intervals to see the first line.
        pointer.fireDate = Date()
        RunLoop.main.add(pointer, forMode: .common)
    }

    private func samplePointer() {
        guard let onInput, let location = CGEvent(source: nil)?.location else { return }
        let now = DispatchTime.now().uptimeNanoseconds
        if let lastPointerSample { longestPointerGap = max(longestPointerGap, now - lastPointerSample) }
        lastPointerSample = now
        pointerSamples += 1
        onInput(Input(type: .mouseMoved, timestamp: now,
                      location: location, button: 0))
    }

    private func stopPointer() {
        pointerTimer?.invalidate()
        pointerTimer = nil
        // Saved events omit stationary samples. Measure before compaction,
        // including a stall that lasted until stop. Never log positions.
        if let lastPointerSample {
            let gap = max(longestPointerGap, DispatchTime.now().uptimeNanoseconds - lastPointerSample)
            log.notice("pointer samples=\(self.pointerSamples, privacy: .public) maxGapMs=\(gap / 1_000_000, privacy: .public)")
        }
        lastPointerSample = nil
        longestPointerGap = 0
        pointerSamples = 0
    }

    private func tick() {
        guard let tap, !paused, !IsSecureEventInputEnabled(), CFMachPortIsValid(tap) else {
            if sleeping { interrupt("The Mac went to sleep.") }
            else if sessionInactive { interrupt("The session ended.") }
            else if IsSecureEventInputEnabled() { interrupt("macOS restricted keyboard input.") }
            else { interrupt("Keyboard monitoring became unavailable.") }
            return
        }
        if state.gripped, let gripSender, kill(gripSender, 0) == -1, errno == ESRCH {
            interrupt("The app holding the shortcut closed.")
            return
        }
        // A downstream app can consume Fn or rewrite Control. Never infer
        // a release from the combined session flags it leaves behind.
        guard state.gripped, gripSource == Int64(CGEventSourceStateID.hidSystemState.rawValue) else { return }
        let flags = CGEventSource.flagsState(.hidSystemState)
        let physicalFn = flags.contains(.maskSecondaryFn) || CGEventSource.keyState(.hidSystemState, key: 63)
        let keyDown = state.shortcut.key.map { CGEventSource.keyState(.hidSystemState, key: $0) } ?? false
        let now = DispatchTime.now().uptimeNanoseconds
        let event = state.reconcile(flags: flags, keyDown: keyDown, physicalFn: physicalFn, at: now)
        watchLoose(polled: true)
        emit(event, at: state.endedAt ?? now, reconciled: true)
    }

    private func emit(_ event: ShortcutEvent?, at timestamp: UInt64 = DispatchTime.now().uptimeNanoseconds, reconciled: Bool = false) {
        guard let event else { return }
        switch event {
        case .down:
            log.notice("chord down")
            reconcileWhileActive()
            rearm()
        case .up, .cancel:
            if event == .cancel { log.notice("cancel non-modifier") }
            else if reconciled { log.notice("up after missed release") }
            else { log.notice("up") }
            timer?.invalidate()
            timer = nil
            stopPointer()
            rearm()
        case .lock:
            log.notice("lock")
            rearm()
        case .warm:
            log.notice("fn down at \(timestamp, privacy: .public)")
        }
        onEvent(event, timestamp)
    }
}

private func monitor(_ context: UnsafeMutableRawPointer?) -> ShortcutMonitor {
    Unmanaged<ShortcutMonitor>.fromOpaque(context!).takeUnretainedValue()
}

// The taps are on the main run loop. The event pointer cannot cross into the actor directly.
private func handle(_ event: CGEvent, _ context: UnsafeMutableRawPointer?,
                    _ body: @MainActor (ShortcutMonitor, CGEvent) -> Bool) -> Unmanaged<CGEvent>? {
    let monitor = monitor(context)
    let pointer = UInt(bitPattern: Unmanaged.passUnretained(event).toOpaque())
    let swallow = withoutActuallyEscaping(body) { body in
        MainActor.assumeIsolated {
            body(monitor, Unmanaged<CGEvent>.fromOpaque(UnsafeRawPointer(bitPattern: pointer)!).takeUnretainedValue())
        }
    }
    return swallow ? nil : Unmanaged.passUnretained(event)
}

private let eventCallback: CGEventTapCallBack = { proxy, type, event, context in
    let address = UInt(bitPattern: proxy)
    return handle(event, context) { $0.receive(type, $1, proxy: CGEventTapProxy(bitPattern: address)) }
}
private let pasteCallback: CGEventTapCallBack = { _, type, event, context in
    handle(event, context) { $0.pasteKey(type, $1) }
}
private let clickCallback: CGEventTapCallBack = { _, type, event, context in
    handle(event, context) { $0.click(type, $1) }
}
