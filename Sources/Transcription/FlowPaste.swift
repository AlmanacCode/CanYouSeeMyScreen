import AppKit

/// Filter only the running companion's Command-V. The callback never reads the pasteboard.
@MainActor final class FlowPaste {
    let pid: pid_t
    private var tap: CFMachPort?
    private(set) var attempted = false

    init(pid: pid_t) throws {
        self.pid = pid
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue),
            callback: { _, type, event, context in
                let guardTap = Unmanaged<FlowPaste>.fromOpaque(context!).takeUnretainedValue()
                let source = event.getIntegerValueField(.eventSourceUnixProcessID)
                let paste = event.getIntegerValueField(.keyboardEventKeycode) == 9 && event.flags.contains(.maskCommand)
                let swallow = MainActor.assumeIsolated {
                    if type == .tapDisabledByTimeout, let tap = guardTap.tap {
                        CGEvent.tapEnable(tap: tap, enable: true)
                    }
                    if source == guardTap.pid && paste {
                        guardTap.attempted = true
                        return true
                    }
                    return false
                }
                return swallow ? nil : Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { throw FlowFailure.noPasteGuard }
        tap = port
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes)
    }

    func close() {
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil
    }
}

extension FlowPaste {
    // Once the recorder has locked, present Fn+Space to the companion as
    // Control-up, Space-down, Space-up. It promotes the existing UUID.
    func promote() {
        func post(_ key: CGKeyCode, _ type: CGEventType) {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: type == .keyDown) else { return }
            event.type = type
            event.flags = .maskSecondaryFn
            event.post(tap: .cghidEventTap)
        }
        post(59, .flagsChanged)
        post(49, .keyDown)
        post(49, .keyUp)
    }
}
