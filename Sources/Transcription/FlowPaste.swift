import AppKit

/// Filter only the running companion's Command-V. The callback never reads the pasteboard.
@MainActor final class FlowPaste {
    private let pid: pid_t
    private var tail: CFMachPort?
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
        if let tail { CFMachPortInvalidate(tail) }
        tail = nil
        tap = nil
    }
}

extension FlowPaste {
    // The companion runs at the session tap. Drop our own tagged events at
    // the final tap so a missed shortcut cannot type a space in the editor.
    private nonisolated static let tag: Int64 = 0x4359534D53464C
    private func post(_ key: CGKeyCode, _ type: CGEventType, flags: CGEventFlags) {
        if tail == nil {
            let mask = (1 << CGEventType.flagsChanged.rawValue) | (1 << CGEventType.keyDown.rawValue)
                | (1 << CGEventType.keyUp.rawValue)
            guard let port = CGEvent.tapCreate(
                tap: .cgAnnotatedSessionEventTap, place: .tailAppendEventTap, options: .defaultTap,
                eventsOfInterest: CGEventMask(mask), callback: { _, _, event, _ in
                    if event.getIntegerValueField(.eventSourceUserData) == FlowPaste.tag { return nil }
                    return Unmanaged.passUnretained(event)
                }, userInfo: nil
            ) else { return }
            tail = port
            CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes)
        }
        guard let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: type == .keyDown) else { return }
        event.type = type
        event.flags = flags
        event.setIntegerValueField(.eventSourceUserData, value: Self.tag)
        event.post(tap: .cghidEventTap)
    }

    func promote() {
        post(59, .flagsChanged, flags: .maskSecondaryFn)
        post(49, .keyDown, flags: .maskSecondaryFn)
        post(49, .keyUp, flags: .maskSecondaryFn)
    }

    func dismiss() {
        post(53, .keyDown, flags: [])
        post(53, .keyUp, flags: [])
    }
}

/// Only materialize the old items on cancellation. A release already in
/// flight can win the race with Escape and leave a bare dictation behind.
@MainActor struct CancelledPaste {
    private let board = NSPasteboard.general
    private let items: [NSPasteboardItem]
    private let count: Int

    init() {
        count = board.changeCount
        items = (board.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) { copy.setData(data, forType: type) }
            }
            return copy
        }
    }

    func restore(ifDictation text: String) async throws {
        try await Task.sleep(for: .milliseconds(1250))
        let now = board.changeCount
        guard now != count,
              board.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) == text,
              board.changeCount == now else { return }
        board.clearContents()
        if !items.isEmpty && !board.writeObjects(items) { throw CocoaError(.fileWriteUnknown) }
    }
}
