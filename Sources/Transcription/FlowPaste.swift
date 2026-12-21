import Carbon
import AppKit

/// A helper paste is eligible only while this UUID owns the gesture.
@MainActor final class FlowPaste {
    private let pid: pid_t
    private var tail: CFMachPort?
    private(set) var attemptedAt: Int?
    private static var pending: FlowPaste?
    private static var gesture = 0
    private let generation = FlowPaste.gesture
    var currentGesture: Bool { generation == Self.gesture }
    private static var swallowedDown: pid_t?
    private var uuid: String?
    private var text: String?
    private var eligible = false
    private var active: String?
    private var concealed: String?
    private var observedCount: Int?
    private var collecting = false
    private var monitor: Task<Void, Never>?
    private let board: NSPasteboard
    var onAttempt: ((Int, String) -> Void)?

    init(pid: pid_t, board: NSPasteboard = .general) {
        self.pid = pid
        self.board = board
    }

    func follow(_ id: String) {
        guard currentGesture else { return }
        uuid = id
        active = id
        eligible = true
        Self.pending = self
    }

    func observe() {
        monitor = Task { [weak self] in
            while let self, waiting {
                do {
                    let session = try await Task.detached {
                        try FlowPreferences.read().activeDictationSession?.uuid
                    }.value
                    guard waiting else { return }
                    refresh(session)
                    guard waiting else { return }
                    if collecting || session == nil { readClipboard() }
                    try await Task.sleep(for: .milliseconds(collecting ? 8 : 120))
                } catch {
                    if !Task.isCancelled { NSLog("Wispr session: %@", error.localizedDescription) }
                    close()
                    return
                }
            }
        }
    }

    func refresh(_ session: String?) {
        active = session
        updateEligibility()
        if let session, session != uuid { close() }
    }

    func collectingResult() {
        collecting = true
        if waiting { readClipboard() }
    }

    private func updateEligibility() {
        guard let uuid else { return }
        eligible = Self.matches(owned: uuid, active: active, formatted: text, concealed: concealed)
    }

    private func readClipboard() {
        defer { updateEligibility() }
        let count = board.changeCount
        guard observedCount != count else { return }
        observedCount = nil
        concealed = nil
        guard board.types?.contains(.init("org.nspasteboard.ConcealedType")) == true,
              board.pasteboardItems?.count == 1,
              let value = board.string(forType: .string), board.changeCount == count else { return }
        concealed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        observedCount = count
    }

    func formatted(_ value: String) {
        text = value
        if waiting { readClipboard() }
    }

    static func successor() {
        gesture += 1
        pending = nil
        swallowedDown = nil
    }

    static func matches(owned: String, active: String?, formatted: String?, concealed: String?) -> Bool {
        if let active { return active == owned }
        guard let formatted, !formatted.isEmpty else { return false }
        return concealed == formatted
    }

    static func filter(_ source: pid_t, down: Bool) -> Bool {
        if !down {
            guard swallowedDown == source else { return false }
            swallowedDown = nil
            return true
        }
        guard let take = pending, source == take.pid else { return false }
        // Consume at most one down/up pair. A successor or an ambiguous
        // helper request retires this candidate, even if the text repeats.
        pending = nil
        guard take.eligible else { return false }
        swallowedDown = source
        let witnessed = take.observedCount
        // No preferences, pasteboard or client code on the tap stack.
        Task { @MainActor in
            guard take.currentGesture else { return }
            take.readClipboard()
            guard let count = take.observedCount, let value = take.concealed,
                  witnessed == nil || witnessed == count else { return }
            take.attemptedAt = count
            take.onAttempt?(count, value)
        }
        return true
    }

    var waiting: Bool { Self.pending === self }
    var needsText: Bool { waiting && text == nil }

    func close() {
        monitor?.cancel()
        monitor = nil
        if waiting { Self.pending = nil }
        stopPosting()
    }

    func stopPosting() {
        if let tail { CFMachPortInvalidate(tail) }
        tail = nil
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
            ) else {
                NSLog("Could not protect the Wispr shortcut.")
                return
            }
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

    func restore(ifDictation text: String, attemptedAt: Int?) async throws {
        try await Task.sleep(for: .milliseconds(1250))
        let now = board.changeCount
        guard now != count, now == attemptedAt, board.pasteboardItems?.count == 1,
              board.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) == text,
              board.changeCount == now else { return }
        board.clearContents()
        if !items.isEmpty && !board.writeObjects(items) { throw CocoaError(.fileWriteUnknown) }
    }
}
