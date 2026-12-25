import AppKit
import Carbon
import os

/// What one attempt to type into the editor is known to have done.
enum Insertion { case refused, posted, seen }

@MainActor protocol PasteTarget {
    var changed: Bool { get }
    var stillFocused: Bool { get }
    func paste(_ insertion: String, log: TakeLog) async -> Insertion
}

@MainActor struct Editor: PasteTarget {
    let pid: pid_t
    let element: AXUIElement
    let initial: String
    let selection: CFRange

    private static func selectedRange(_ element: AXUIElement) -> CFRange? {
        var value: CFTypeRef?
        var range = CFRange()
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID(),
              AXValueGetValue(value as! AXValue, .cfRange, &range) else { return nil }
        return range
    }

    /// Reasons name the check and the control's role, never what it contains.
    static func focused(logging: Bool = false) -> Editor? {
        func none(_ reason: String) -> Editor? {
            if logging {
                Logger(subsystem: "dev.almanac.cysms", category: "paste").notice("no editor: \(reason, privacy: .public)")
            }
            return nil
        }
        guard AXIsProcessTrusted() else { return none("accessibility off") }
        guard !IsSecureEventInputEnabled() else { return none("secure input") }
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return none("no front app") }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.1)
        var value: CFTypeRef?
        let found = AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &value)
        guard found == .success, let value, CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return none("focused element error=\(found.rawValue)") }
        let element = value as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.1)
        guard attribute(element, kAXSubroleAttribute) != kAXSecureTextFieldSubrole else { return none("secure field") }
        let role = attribute(element, kAXRoleAttribute)
        guard let role, [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role)
        else { return none("role=\(role ?? "unreadable")") }
        guard let initial = attribute(element, kAXValueAttribute) else { return none("text unreadable role=\(role)") }
        guard let selection = selectedRange(element) else { return none("selection unreadable role=\(role)") }
        return Editor(pid: pid, element: element, initial: initial, selection: selection)
    }

    static func attribute(_ element: AXUIElement, _ name: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? String
    }

    var changed: Bool {
        guard let current = Self.selectedRange(element) else { return true }
        return current.location != selection.location || current.length != selection.length
            || Self.attribute(element, kAXValueAttribute) != initial
    }
    var stillFocused: Bool {
        guard let other = Self.focused() else { return false }
        return pid == other.pid && CFEqual(element, other.element)
    }

    private static func confirms(_ message: String, before: String, after: String) -> Bool {
        // Rich editors can insert extra line breaks. All words and the unique
        // folder must appear together, even if some other edit also occurred.
        func normalized(_ text: String) -> String {
            text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        let content = normalized(message)
        return !normalized(before).contains(content) && normalized(after).contains(content)
    }

    func paste(_ insertion: String, log: TakeLog) async -> Insertion {
        guard stillFocused,
              let down = CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: false) else { return .refused }
        guard !changed,
              NSPasteboard.general.string(forType: .string) == insertion else { return .refused }
        for event in [down, up] {
            event.flags = .maskCommand
            event.postToPid(pid)
        }
        log.write("paste", "paste posted chars=\(insertion.count)")
        // Give rich editors time to update their accessibility tree. Never
        // post another key if the result is ambiguous.
        for delay in [16, 32, 64, 128, 256, 512] {
            do { try await Task.sleep(for: .milliseconds(delay)) } catch { return .posted }
            if let value = Self.attribute(element, kAXValueAttribute), value != initial,
               Self.confirms(insertion, before: initial, after: value) { return .seen }
        }
        return .posted
    }
}
