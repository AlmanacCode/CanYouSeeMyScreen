import AppKit
import os

@MainActor final class FlowPaste {
    private let pid: pid_t
    private var tail: CFMachPort?
    private static weak var pending: FlowPaste?
    private var expiry: Task<Void, Never>?

    func retire() {
        guard currentGesture, Self.pending === self else {
            close()
            return
        }
        expiry?.cancel()
        expiry = Task {
            do { try await Task.sleep(for: .seconds(2)) }
            catch { return }
            close()
        }
    }
    private(set) static var gesture = 0
    private let generation = FlowPaste.gesture
    var currentGesture: Bool { generation == Self.gesture }
    private static var suppressed: pid_t?
    var observed: (() -> Void)?
    private(set) var seen = false

    init(pid: pid_t) {
        self.pid = pid
    }

    func follow() {
        if currentGesture && !seen { Self.pending = self }
    }

    static func successor() {
        gesture += 1
        pending?.close()
    }

    static func filter(_ source: pid_t, down: Bool) -> Bool {
        if !down {
            guard suppressed == source else { return false }
            suppressed = nil
            return true
        }
        guard let take = pending, source == take.pid else { return false }
        pending = nil
        take.seen = true
        take.observed?()
        suppressed = source
        return true
    }

    func close() {
        expiry?.cancel()
        expiry = nil
        if Self.pending === self { Self.pending = nil }
        if let tail { CFMachPortInvalidate(tail) }
        tail = nil
    }
}

extension FlowPaste {
    // The companion runs at the session tap. Drop our own tagged events at
    // the final tap so a missed shortcut cannot type a space in the editor.
    private nonisolated static let tag: Int64 = 0x4359534D53464C
    func prepareShortcut() {
        if tail == nil {
            let mask = (1 << CGEventType.flagsChanged.rawValue) | (1 << CGEventType.keyDown.rawValue)
                | (1 << CGEventType.keyUp.rawValue)
            guard let port = CGEvent.tapCreate(
                tap: .cgAnnotatedSessionEventTap, place: .tailAppendEventTap, options: .defaultTap,
                eventsOfInterest: CGEventMask(mask), callback: { _, _, event, _ in
                    if event.getIntegerValueField(.eventSourceUserData) == FlowPaste.tag { return nil }
                    return Unmanaged.passUnretained(event)
                }, userInfo: nil
            ) else {
                Logger(subsystem: "dev.almanac.cysms", category: "wispr").error("Could not protect the Wispr shortcut.")
                return
            }
            tail = port
            CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes)
        }
    }

    private func post(_ keys: [(CGKeyCode, CGEventType)], flags: CGEventFlags,
                      proxy: CGEventTapProxy? = nil) -> Bool {
        guard let tail, CGEvent.tapIsEnabled(tap: tail) else { return false }
        var events = [CGEvent]()
        for (key, type) in keys {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: type == .keyDown)
            else { return false }
            event.type = type
            event.flags = flags
            event.setIntegerValueField(.eventSourceUserData, value: Self.tag)
            events.append(event)
        }
        for event in events {
            // Insert at the current event position, before any queued Fn-up.
            if let proxy { event.tapPostEvent(proxy) }
            else { event.post(tap: .cghidEventTap) }
        }
        return true
    }

    func promote(proxy: CGEventTapProxy?) -> Bool {
        post([(59, .flagsChanged), (49, .keyDown), (49, .keyUp)], flags: .maskSecondaryFn, proxy: proxy)
    }

    func dismiss() {
        prepareShortcut()
        _ = post([(53, .keyDown), (53, .keyUp)], flags: [])
    }
}
