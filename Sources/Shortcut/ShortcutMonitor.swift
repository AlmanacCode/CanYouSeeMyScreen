import AppKit
import Carbon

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
        case idle, held, lockedHeld, locked, stopping
    }

    public let shortcut: Shortcut
    private var phase = Phase.idle
    private var awaitingRelease = false
    private var consumed = Set<CGKeyCode>()

    public init(shortcut: Shortcut = .standard) {
        self.shortcut = shortcut
    }

    public mutating func cancel() -> ShortcutEvent? {
        let recording = phase == .held || phase == .lockedHeld || phase == .locked
        phase = .idle
        awaitingRelease = true
        return recording ? .cancel : nil
    }

    public mutating func reconcile(flags: CGEventFlags, keyDown: Bool) -> ShortcutEvent? {
        let requiredPresent = flags.contains(shortcut.flags)
        let released = flags.intersection(shortcut.flags).isEmpty && !keyDown
        if awaitingRelease && released { awaitingRelease = false }
        if !requiredPresent || (shortcut.key != nil && !keyDown) {
            switch phase {
            case .held:
                // A missing key-up and a normal release have the same meaning.
                phase = .idle
                return .up
            case .lockedHeld, .stopping:
                // Wait for a clean release even if a key-up went missing.
                phase = phase == .lockedHeld ? .locked : .idle
                awaitingRelease = !released
            case .idle, .locked: break
            }
        }
        return nil
    }

    public mutating func handle(
        _ type: CGEventType, flags: CGEventFlags, key: CGKeyCode, repeated: Bool = false
    ) -> (event: ShortcutEvent?, swallow: Bool) {
        let current = flags.intersection(Shortcut.modifiers)
        let exact = current == shortcut.flags
        let requiredPresent = current.contains(shortcut.flags)
        let release = (type == .flagsChanged && !requiredPresent)
            || (type == .keyUp && key == shortcut.key)
        var swallow = false
        if type == .keyUp {
            swallow = consumed.remove(key) != nil
        } else if type == .keyDown {
            if repeated {
                swallow = consumed.contains(key)
            } else {
                // A fresh down also clears ownership left by a missing key-up.
                consumed.remove(key)
            }
        }

        if release {
            switch phase {
            case .held:
                phase = .idle
                return (.up, swallow)
            case .lockedHeld, .stopping:
                phase = phase == .lockedHeld ? .locked : .idle
                awaitingRelease = shortcut.key == nil && !current.intersection(shortcut.flags).isEmpty
            case .idle, .locked: break
            }
        }

        if awaitingRelease {
            if shortcut.key == nil, type == .flagsChanged, current.intersection(shortcut.flags).isEmpty {
                awaitingRelease = false
            }
            return (nil, swallow)
        }

        let activation = exact && !repeated && (
            (shortcut.key == nil && type == .flagsChanged)
            || (type == .keyDown && key == shortcut.key && !swallow)
        )
        if activation && (phase == .idle || phase == .locked) {
            if type == .keyDown {
                consumed.insert(key)
                swallow = true
            }
            if phase == .locked {
                phase = .stopping
                return (.up, swallow)
            }
            phase = .held
            return (.down, swallow)
        }

        if phase == .held && type == .keyDown && !swallow {
            if key == 49 && exact && !repeated {
                consumed.insert(key)
                phase = .lockedHeld
                return (.lock, true)
            }
            return (cancel(), false)
        }
        if phase == .held && type == .flagsChanged && !exact {
            return (cancel(), swallow)
        }
        return (nil, swallow)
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
    public var onInterruption: (@MainActor (String) -> Void)?
    public var onInput: (@MainActor (Input) -> Void)?
    private var drawing = false
    public var stopRegion: CGRect?
    private var dragging = false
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
            .rightMouseDown, .rightMouseUp, .rightMouseDragged, .otherMouseDown, .otherMouseUp
        ]) else {
            tearDown()
            return false
        }
        self.mouse = mouse
        CFRunLoopAddSource(CFRunLoopGetMain(), mouseSource, .commonModes)
        _ = state.cancel()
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

    private func install(_ types: [CGEventType]) -> (CFMachPort, CFRunLoopSource)? {
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask, callback: { _, type, event, context in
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
        }
        set(tap, enabled: policy.keyboard)
        set(mouse, enabled: policy.mouse)
    }

    private func receive(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if type == .tapDisabledByUserInput, let tap, !CGEvent.tapIsEnabled(tap: tap), !paused {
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
        if type == .leftMouseDown {
            dragging = drawing
            if let stopRegion, stopRegion.contains(event.location), timer != nil, !drawing {
                dragging = true
                _ = state.cancel()
                emit(.up, at: event.timestamp)
                return true
            }
        }
        if dragging && [.leftMouseDown, .leftMouseDragged, .leftMouseUp].contains(type) {
            if type == .leftMouseUp { dragging = false }
            return true
        }
        guard keyboard else { return false }
        let key = CGKeyCode(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
        if key == 9, type == .keyDown || type == .keyUp, event.flags.contains(.maskCommand),
           let filterPaste, filterPaste(pid_t(truncatingIfNeeded: event.getIntegerValueField(.eventSourceUnixProcessID)),
                                        type == .keyDown) { return true }
        let repeated = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        if type == .flagsChanged && key == 63 &&
            event.flags.intersection(Shortcut.modifiers) == .maskSecondaryFn && timer == nil {
            onFunctionDown?()
            onEvent(.warm, event.timestamp)
        }
        var next = state
        let result = next.handle(type, flags: event.flags, key: key, repeated: repeated)
        if result.event == .down && !canStart() { return false }
        state = next
        emit(result.event, at: event.timestamp)
        return result.swallow
    }

    // A stop already handled by the owner must not report a second interruption.
    @discardableResult public func endGesture() -> Bool {
        dragging = false
        guard state.cancel() != nil else { return false }
        timer?.invalidate()
        timer = nil
        drawing = false
        rearm()
        return true
    }

    public func interrupt(_ reason: String = "The recording shortcut was interrupted.") {
        guard endGesture() else { return }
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
        let event = state.reconcile(flags: flags, keyDown: keyDown)
        emit(event)
    }

    private func emit(_ event: ShortcutEvent?, at timestamp: UInt64 = DispatchTime.now().uptimeNanoseconds) {
        guard let event else { return }
        switch event {
        case .down:
            drawing = true
            reconcileWhileActive()
            rearm()
        case .up, .cancel:
            timer?.invalidate()
            timer = nil
            drawing = false
            dragging = false
            rearm()
        case .lock: drawing = false
        case .warm: break
        }
        onEvent(event, timestamp)
    }
}
