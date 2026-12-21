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

    public static let standard = Shortcut(flags: [.maskControl, .maskSecondaryFn])!
}

// Independent of WindowServer so the same transitions can be exercised in the demo.
public struct ShortcutState {
    private enum Phase {
        case idle, held, lockedHeld, locked
    }

    public let shortcut: Shortcut
    private var phase = Phase.idle
    private var polledFlags: CGEventFlags = []
    private var letterDown = false
    private var awaitingRelease = false
    private var consumed = Set<CGKeyCode>()

    public init(shortcut: Shortcut = .standard) {
        self.shortcut = shortcut
    }

    public mutating func cancel() -> ShortcutEvent? {
        guard phase != .idle else { return nil }
        awaitingRelease = phase != .locked
        phase = .idle
        return .cancel
    }

    public mutating func reset() {
        self = ShortcutState(shortcut: shortcut)
    }

    public mutating func reconcile(
        flags: CGEventFlags, keyDown: Bool, physicalFn: Bool? = nil
    ) -> ShortcutEvent? {
        var flags = flags
        if let physicalFn, shortcut.flags.contains(.maskSecondaryFn) {
            if physicalFn {
                flags.insert(.maskSecondaryFn)
            } else {
                flags.remove(.maskSecondaryFn)
                letterDown = keyDown
                return releaseIfNeeded(flags)
            }
        }
        letterDown = keyDown
        if phase == .held || phase == .lockedHeld {
            // Session state can omit Fn for the entire chord. A missing bit
            // is a release only if polling saw it set, or all modifiers are up.
            let present = flags.intersection(shortcut.flags)
            let lost = !polledFlags.isSubset(of: present)
            polledFlags = present
            if !present.isEmpty && !lost && (shortcut.key == nil || keyDown) { return nil }
        }
        return releaseIfNeeded(flags)
    }

    private mutating func releaseIfNeeded(_ flags: CGEventFlags) -> ShortcutEvent? {
        if flags.intersection(shortcut.flags).isEmpty && !letterDown {
            awaitingRelease = false
        }
        guard !flags.contains(shortcut.flags) || (shortcut.key != nil && !letterDown) else { return nil }
        switch phase {
        case .held:
            phase = .idle
            return .up
        case .lockedHeld:
            phase = .locked
            awaitingRelease = !flags.intersection(shortcut.flags).isEmpty || letterDown
        case .idle, .locked: break
        }
        return nil
    }

    public mutating func handle(
        _ type: CGEventType, flags: CGEventFlags, key: CGKeyCode, repeated: Bool = false
    ) -> (event: ShortcutEvent?, swallow: Bool) {
        var swallow = false
        if type == .keyUp {
            swallow = consumed.remove(key) != nil
            guard key == shortcut.key else { return (nil, swallow) }
            letterDown = false
        } else if type == .keyDown {
            if repeated { return (nil, consumed.contains(key)) }
            consumed.remove(key)
            if key == shortcut.key { letterDown = true }
        }
        if type == .flagsChanged || type == .keyUp {
            return advance(flags, activation: type == .flagsChanged, swallow: swallow)
        }
        guard type == .keyDown else { return (nil, false) }
        if key == 53 { return (cancel(), false) }
        if phase == .held {
            if key == 49 {
                consumed.insert(key)
                phase = .lockedHeld
                return (.lock, true)
            }
            return (cancel(), false)
        }
        let result = advance(flags, activation: key == shortcut.key, swallow: false)
        if result.event != nil {
            consumed.insert(key)
            return (result.event, true)
        }
        return result
    }

    private mutating func advance(
        _ flags: CGEventFlags, activation: Bool, swallow: Bool
    ) -> (event: ShortcutEvent?, swallow: Bool) {
        if let event = releaseIfNeeded(flags) { return (event, swallow) }
        guard activation, !awaitingRelease, phase == .idle || phase == .locked,
              flags.intersection(Shortcut.modifiers) == shortcut.flags,
              shortcut.key == nil || letterDown else { return (nil, swallow) }
        if phase == .locked {
            phase = .idle
            awaitingRelease = true
            return (.up, swallow)
        }
        polledFlags = []
        phase = .held
        return (.down, swallow)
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
    private var locked = false
    private var hardwareFn = false
    public var stopRegion: CGRect?
    private var stopTap: CFMachPort?
    private var functionHeld = false
    private var state: ShortcutState
    private let onEvent: @MainActor (ShortcutEvent, UInt64) -> Void
    public var filterPaste: ((pid_t, Bool) -> Bool)?
    public var onFunctionDown: (() -> Void)?
    private var mouse: CFMachPort?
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
        guard let (port, runLoopSource) = install([.flagsChanged, .keyDown, .keyUp]) else { return false }
        tap = port
        source = runLoopSource
        guard let (mouse, mouseSource) = install([
            .mouseMoved, .leftMouseDown, .leftMouseDragged, .leftMouseUp,
            .rightMouseDown, .rightMouseUp, .rightMouseDragged, .otherMouseDown, .otherMouseUp, .otherMouseDragged
        ], options: .listenOnly) else {
            tearDown()
            return false
        }
        self.mouse = mouse
        CFRunLoopAddSource(CFRunLoopGetMain(), mouseSource, .commonModes)
        guard let (stopTap, stopSource) = install([.leftMouseDown], stopOnly: true) else {
            tearDown()
            return false
        }
        self.stopTap = stopTap
        CFRunLoopAddSource(CFRunLoopGetMain(), stopSource, .commonModes)
        tick()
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

    private func install(_ types: [CGEventType], options: CGEventTapOptions = .defaultTap, stopOnly: Bool = false) -> (CFMachPort, CFRunLoopSource)? {
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: options == .listenOnly ? .tailAppendEventTap : .headInsertEventTap, options: options,
            eventsOfInterest: mask, callback: stopOnly ? { _, type, event, context in
                let monitor = Unmanaged<ShortcutMonitor>.fromOpaque(context!).takeUnretainedValue()
                let location = event.location
                let timestamp = event.timestamp
                let swallow = MainActor.assumeIsolated {
                    monitor.stopClick(type, location: location, at: timestamp)
                }
                return swallow ? nil : Unmanaged.passUnretained(event)
            } : { _, type, event, context in
                let monitor = Unmanaged<ShortcutMonitor>.fromOpaque(context!).takeUnretainedValue()
                let pointer = Unmanaged.passUnretained(event).toOpaque()
                let swallow = MainActor.assumeIsolated {
                    monitor.receive(type, Unmanaged<CGEvent>.fromOpaque(pointer).takeUnretainedValue())
                }
                return swallow ? nil : Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()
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
        if let mouse { CFMachPortInvalidate(mouse) }
        if let stopTap { CFMachPortInvalidate(stopTap) }
        stopTap = nil
        functionHeld = false
        mouse = nil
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
        tick()
    }

    // A disabled event does not identify the port. Reconcile both ports
    // against the current gesture, including when returning from suspension.
    private func rearm() {
        let policy = TapPolicy(paused: paused, recording: timer != nil)
        func set(_ port: CFMachPort?, enabled: Bool) {
            guard let port, CGEvent.tapIsEnabled(tap: port) != enabled else { return }
            CGEvent.tapEnable(tap: port, enable: enabled)
            let name = port === tap ? "keyboard" : (port === mouse ? "mouse" : "stop")
            log.notice("\(name, privacy: .public) tap enabled=\(enabled, privacy: .public)")
        }
        set(tap, enabled: policy.keyboard)
        set(mouse, enabled: policy.mouse)
        set(stopTap, enabled: policy.mouse && locked)
    }

    private func stopClick(_ type: CGEventType, location: CGPoint, at time: UInt64) -> Bool {
        guard type == .leftMouseDown else {
            if type == .tapDisabledByTimeout { log.notice("stop tap disabled by timeout") }
            rearm()
            return false
        }
        guard !paused, timer != nil, locked, stopRegion?.contains(location) == true else { return false }
        _ = state.cancel()
        emit(.up, at: time)
        return true
    }

    private func receive(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if type == .tapDisabledByTimeout { log.notice("tap disabled by timeout") }
            if type == .tapDisabledByUserInput, let tap, !CGEvent.tapIsEnabled(tap: tap), !paused {
                log.notice("keyboard tap disabled by system")
                interrupt("macOS stopped sending keyboard input.")
            }
            tick()
            return false
        }
        guard !paused, !IsSecureEventInputEnabled() else {
            interrupt("macOS restricted keyboard input.")
            return false
        }

        let keyboard = [.keyDown, .keyUp, .flagsChanged].contains(type)
        if !keyboard && timer != nil {
            onInput?(Input(type: type, timestamp: event.timestamp, location: event.location,
                           button: Int(event.getIntegerValueField(.mouseEventButtonNumber))))
        }
        guard keyboard else { return false }
        // The dictation bridge posts its own modifier and Space events.
        guard event.getIntegerValueField(.eventSourceUnixProcessID) != Int64(getpid()) else { return false }
        let key = CGKeyCode(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
        if key == 9, type == .keyDown || type == .keyUp, event.flags.contains(.maskCommand),
           let filterPaste, filterPaste(pid_t(truncatingIfNeeded: event.getIntegerValueField(.eventSourceUnixProcessID)),
                                        type == .keyDown) { return true }
        let repeated = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        if type == .flagsChanged {
            let down = event.flags.contains(.maskSecondaryFn)
            if down && !functionHeld {
                onFunctionDown?()
                emit(.warm, at: event.timestamp)
            }
            functionHeld = down
        }
        var next = state
        let result = next.handle(type, flags: event.flags, key: key, repeated: repeated)
        if result.event == .down && !canStart() {
            log.notice("chord rejected while unavailable")
            return false
        }
        if result.event == .cancel { onCancel?() }
        if result.event == .down {
            hardwareFn = event.getIntegerValueField(.eventSourceUnixProcessID) == 0
                || CGEventSource.keyState(.hidSystemState, key: 63)
        }
        state = next
        emit(result.event, at: event.timestamp)
        return result.swallow
    }

    // A stop already handled by the owner must not report a second interruption.
    @discardableResult public func endGesture() -> Bool {
        let active = state.cancel() != nil
        state.reset()
        functionHeld = false
        hardwareFn = false
        guard active else { return false }
        timer?.invalidate()
        timer = nil
        locked = false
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

    }

    private func tick() {
        rearm()
        guard let tap, !paused, !IsSecureEventInputEnabled(),
              CGEvent.tapIsEnabled(tap: tap) else {
            if sleeping { interrupt("The Mac went to sleep.") }
            else if sessionInactive { interrupt("The session ended.") }
            else if IsSecureEventInputEnabled() { interrupt("macOS restricted keyboard input.") }
            else { interrupt("Keyboard monitoring became unavailable.") }
            return
        }
        let flags = CGEventSource.flagsState(.combinedSessionState)
        let keyDown = state.shortcut.key.map { CGEventSource.keyState(.combinedSessionState, key: $0) } ?? false
        // A posted chord may never register as a physical Fn press.
        let physicalFn = hardwareFn ? (CGEventSource.keyState(.hidSystemState, key: 63)
            || CGEventSource.flagsState(.hidSystemState).contains(.maskSecondaryFn)) : nil
        let event = state.reconcile(flags: flags, keyDown: keyDown, physicalFn: physicalFn)
        if physicalFn == false || (!flags.contains(.maskSecondaryFn) && (event != nil || timer == nil)) {
            functionHeld = false
        }
        emit(event, reconciled: true)
    }

    private func emit(_ event: ShortcutEvent?, at timestamp: UInt64 = DispatchTime.now().uptimeNanoseconds, reconciled: Bool = false) {
        guard let event else { return }
        switch event {
        case .down:
            log.notice("chord down")
            locked = false
            reconcileWhileActive()
            rearm()
        case .up, .cancel:
            hardwareFn = false
            if event == .cancel { log.notice("cancel non-modifier") }
            else if reconciled { log.notice("up after missed release") }
            else { log.notice("up") }
            timer?.invalidate()
            timer = nil
            locked = false
            rearm()
        case .lock:
            log.notice("lock")
            locked = true
            rearm()
        case .warm:
            log.notice("fn down at \(timestamp, privacy: .public)")
        }
        onEvent(event, timestamp)
    }
}
