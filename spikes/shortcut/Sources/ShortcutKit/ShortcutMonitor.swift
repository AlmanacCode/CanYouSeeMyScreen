import AppKit
import Carbon

public enum ShortcutEvent: String {
    case down, up, lock, cancel
}

public struct Shortcut {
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
            case .held: return cancel()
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

// Create, start and stop on the main thread. The callback must enqueue any heavy work.
public final class ShortcutMonitor {
    private var state: ShortcutState
    private let onEvent: (ShortcutEvent, UInt64) -> Void
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var suspended = false
    private var sleeping = false
    private var sessionInactive = false
    private var paused: Bool { suspended || sleeping || sessionInactive }
    private var reportedDisabled = false

    public init(
        shortcut: Shortcut = .standard, onEvent: @escaping (ShortcutEvent, UInt64) -> Void
    ) {
        self.state = ShortcutState(shortcut: shortcut)
        self.onEvent = onEvent
    }

    public static var accessibilityTrusted: Bool { AXIsProcessTrusted() }
    public static var inputMonitoringGranted: Bool { CGPreflightListenEventAccess() }

    @discardableResult
    public func start() -> Bool {
        precondition(Thread.isMainThread)
        guard tap == nil else { return true }
        let mask: CGEventMask = [CGEventType.flagsChanged, .keyDown, .keyUp].reduce(0) {
            $0 | (1 << $1.rawValue)
        }
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask, callback: { _, type, event, context in
                let monitor = Unmanaged<ShortcutMonitor>.fromOpaque(context!).takeUnretainedValue()
                return monitor.receive(type, event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }
        guard let runLoopSource = CFMachPortCreateRunLoopSource(nil, port, 0) else {
            CFMachPortInvalidate(port)
            return false
        }
        tap = port
        source = runLoopSource
        _ = state.cancel()
        tick()
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in self?.tick() }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)

        let center = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification,
            NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification
        ] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) {
                [weak self] notification in self?.workspaceChanged(notification.name)
            })
        }
        return true
    }

    // The host can also bind its screen-lock/session lifecycle to these methods.
    public func suspend() {
        suspended = true
        emit(state.cancel())
    }

    public func resume() {
        suspended = false
        tick()
    }

    public func stop() {
        precondition(Thread.isMainThread)
        tearDown()
        emit(state.cancel())
        state = ShortcutState(shortcut: state.shortcut)
        suspended = false
        sleeping = false
        sessionInactive = false
        reportedDisabled = false
    }

    deinit { tearDown() }

    private func tearDown() {
        timer?.invalidate()
        timer = nil
        for observer in observers { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        observers.removeAll()
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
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

    private func receive(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            emit(state.cancel())
            reportedDisabled = type == .tapDisabledByUserInput
            if type == .tapDisabledByTimeout, let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        guard !paused, !IsSecureEventInputEnabled() else {
            emit(state.cancel())
            return Unmanaged.passUnretained(event)
        }

        let result = state.handle(
            type, flags: event.flags,
            key: CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode)),
            repeated: event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        )
        emit(result.event, at: event.timestamp)
        return result.swallow ? nil : Unmanaged.passUnretained(event)
    }

    private func tick() {
        guard let tap, !reportedDisabled, !paused, !IsSecureEventInputEnabled(),
              CGEvent.tapIsEnabled(tap: tap) else {
            emit(state.cancel())
            return
        }
        let flags = CGEventSource.flagsState(.combinedSessionState)
        let keyDown = state.shortcut.key.map { CGEventSource.keyState(.combinedSessionState, key: $0) } ?? false
        emit(state.reconcile(flags: flags, keyDown: keyDown))
    }

    private func emit(_ event: ShortcutEvent?, at timestamp: UInt64 = DispatchTime.now().uptimeNanoseconds) {
        if let event { onEvent(event, timestamp) }
    }
}
