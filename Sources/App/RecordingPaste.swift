import AppKit
import Carbon
import Recording
import Transcription
import os

@MainActor final class TakeLog {
    private var steps = [(String, Date, String)]()
    var release: Date?
    var folder: String? {
        didSet {
            for (category, date, message) in steps { write(category, message, at: date) }
            steps.removeAll()
        }
    }

    func write(_ category: String, _ message: String, at date: Date = Date()) {
        guard let folder else {
            steps.append((category, date, message))
            return
        }
        let elapsed = Int(date.timeIntervalSince(release ?? date) * 1000)
        Logger(subsystem: "dev.almanac.cysms", category: category)
            .notice("\(folder, privacy: .public) \(elapsed, privacy: .public)ms \(message, privacy: .public)")
    }
}

@MainActor struct RecordingPaste {
    private let board: NSPasteboard
    private let release: Int
    private let previous: String?
    private let target: Editor?
    private let commit: (NSPasteboardItem) -> Bool
    private static var restoreWatch: Task<Void, Never>?

    init(_ board: NSPasteboard, commit: ((NSPasteboardItem) -> Bool)? = nil) {
        self.board = board
        release = board.changeCount
        previous = board.string(forType: .string)
        target = board.name == NSPasteboard.general.name ? Editor.focused() : nil
        self.commit = commit ?? { board.writeObjects([$0]) }
    }

    struct Plan: Equatable {
        let clipboard: String
        let insertion: String?

        init(text: String, folder: URL, wisprInserted: Bool, autoPaste: Bool) {
            let suffix = Library.paste("", folder: folder)
            clipboard = text.isEmpty ? String(suffix.dropFirst()) : text + suffix
            insertion = autoPaste ? (wisprInserted && !text.isEmpty ? suffix : clipboard) : nil
        }
    }

    // The companion adds a trailing space and can continue a sentence
    // with a lowercase initial even when history starts with a capital.
    static func matchesDictation(_ clipboard: String?, history: String) -> Bool {
        guard let clipboard, let initial = history.first else { return false }
        let candidate = clipboard.last == " " ? clipboard.dropLast() : clipboard[...]
        guard let first = candidate.first else { return false }
        return first.lowercased() == initial.lowercased() && candidate.dropFirst() == history.dropFirst()
    }

    static func shouldRestore(_ value: String?, empty: Bool, previous: String?,
                              text: String, plan: Plan) -> Bool {
        guard value != plan.clipboard else { return false }
        guard let value else { return empty && previous == nil }
        return value == previous || value == plan.insertion || matchesDictation(value, history: text)
    }

    func publish(_ paste: String) throws {
        guard board.changeCount == release else { throw TakeFailure.changed }
        try write(paste)
    }

    func deliver(text: String, folder: URL, flow: WisprFlow?, autoPaste: Bool,
                 log: TakeLog) async throws -> Bool {
        Self.restoreWatch?.cancel()
        let wispr = flow != nil && !text.isEmpty
        if wispr {
            // In copy mode the row can precede Wispr's temporary clipboard
            // write. In paste mode the key precedes the editor reading it.
            let deadline = ContinuousClock.now + .milliseconds(250)
            while .now < deadline {
                if autoPaste, let target {
                    if target.changed { break }
                } else if flow?.helperSeen == true { break }
                try await Task.sleep(for: .milliseconds(8))
            }
        }
        let plan = Plan(text: text, folder: folder, wisprInserted: wispr, autoPaste: autoPaste)
        let current = board.string(forType: .string)
        // Wispr adapts capitalization and spacing to the cursor. Its
        // temporary text can legitimately differ from the saved sentence.
        let helperWrite = wispr && Self.matchesDictation(current, history: text)
        if board.changeCount != release, current != previous, !helperWrite { throw TakeFailure.changed }
        var pasted = false
        if let insertion = plan.insertion, let target, target.stillFocused,
           !wispr || target.changed || flow?.helperSeen == true {
            try write(insertion)
            pasted = await target.paste(insertion, log: log)
        }
        if board.string(forType: .string) != plan.clipboard {
            let now = board.string(forType: .string)
            guard now == current || now == previous || now == plan.insertion else { throw TakeFailure.changed }
            try write(plan.clipboard)
        }
        log.write("paste", "clipboard final chars=\(plan.clipboard.count)")
        if wispr {
            var count = board.changeCount
            Self.restoreWatch = Task {
                let deadline = ContinuousClock.now + .seconds(2)
                while .now < deadline {
                    do { try await Task.sleep(for: .milliseconds(35)) } catch { return }
                    guard board.changeCount != count else { continue }
                    count = board.changeCount
                    let value = board.string(forType: .string)
                    log.write("paste", "clipboard changed count=\(count) chars=\(value?.count ?? 0)")
                    if value == plan.clipboard { continue }
                    let empty = board.types?.isEmpty != false
                    // clearContents and the following write can straddle polls.
                    if empty && previous != nil { continue }
                    guard Self.shouldRestore(value, empty: empty,
                                             previous: previous, text: text, plan: plan) else {
                        log.write("paste", "preserved newer copy")
                        return
                    }
                    guard board.changeCount == count else { continue }
                    do {
                        try write(plan.clipboard)
                        count = board.changeCount
                        log.write("paste", "clipboard restored")
                    } catch {
                        log.write("paste", "clipboard restore failed")
                        return
                    }
                }
                log.write("paste", "watch complete chars=\(board.string(forType: .string)?.count ?? 0)")
            }
        }
        return pasted
    }

    private func write(_ paste: String) throws {
        let item = NSPasteboardItem()
        guard item.setString(paste, forType: .string) else { throw TakeFailure.write }
        let old = board.string(forType: .string)
        let cleared = board.clearContents()
        guard board.changeCount == cleared else { throw TakeFailure.changed }
        guard commit(item) else {
            if board.changeCount == cleared, let old { board.setString(old, forType: .string) }
            throw TakeFailure.write
        }
    }
}

@MainActor private struct Editor {
    let pid: pid_t
    let element: AXUIElement
    let initial: String?

    static func focused() -> Editor? {
        guard AXIsProcessTrusted(), !IsSecureEventInputEnabled(),
              let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.1)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        let element = value as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.1)
        guard attribute(element, kAXSubroleAttribute) != kAXSecureTextFieldSubrole,
              let role = attribute(element, kAXRoleAttribute),
              [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role) else { return nil }
        return Editor(pid: pid, element: element, initial: attribute(element, kAXValueAttribute))
    }

    static func attribute(_ element: AXUIElement, _ name: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? String
    }

    var changed: Bool { Self.attribute(element, kAXValueAttribute) != initial }
    var stillFocused: Bool {
        guard let other = Self.focused() else { return false }
        return pid == other.pid && CFEqual(element, other.element)
    }

    func paste(_ insertion: String, log: TakeLog) async -> Bool {
        guard stillFocused,
              let down = CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: false) else { return false }
        let before = Self.attribute(element, kAXValueAttribute)
        for event in [down, up] {
            event.flags = .maskCommand
            event.postToPid(pid)
        }
        log.write("paste", "paste posted chars=\(insertion.count)")
        let deadline = ContinuousClock.now + .milliseconds(350)
        while .now < deadline {
            // Editors reformat pasted text, so any change after the key counts.
            if let value = Self.attribute(element, kAXValueAttribute), value != before { return true }
            do { try await Task.sleep(for: .milliseconds(8)) } catch { return false }
        }
        return false
    }
}
