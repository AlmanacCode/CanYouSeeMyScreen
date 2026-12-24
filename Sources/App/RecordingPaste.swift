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

@MainActor protocol PasteTarget {
    var changed: Bool { get }
    var stillFocused: Bool { get }
    func paste(_ insertion: String, log: TakeLog) async -> Bool
}

@MainActor final class RecordingPaste {
    private var video: VideoClipboard?
    private let board: NSPasteboard
    private let release: Int
    private let previous: String?
    private let previousImage: Data?

    // Wispr can put a screenshot back after its paste. Compare the encoded
    // bytes, never just the type or the fact that both items lack text.
    private static func screenshot(_ board: NSPasteboard) -> Data? {
        guard board.pasteboardItems?.count == 1, let types = board.types,
              types.contains(.png), types.allSatisfy({
                  [.png, .tiff].contains($0) || ["Apple PNG pasteboard type", "NeXT TIFF v4.0 pasteboard type"].contains($0.rawValue)
              }) else { return nil }
        return board.data(forType: .png)
    }

    private let target: (any PasteTarget)?
    private let commit: (NSPasteboardItem) -> Bool
    private static var pendingMovie: Task<Void, Never>?
    private static var restoreWatch: Task<Void, Never>?

    init(_ board: NSPasteboard, target: (any PasteTarget)? = nil, commit: ((NSPasteboardItem) -> Bool)? = nil) {
        self.board = board
        release = board.changeCount
        previous = board.string(forType: .string)
        previousImage = previous == nil ? Self.screenshot(board) : nil
        self.target = target
        self.commit = commit ?? { board.writeObjects([$0]) }
    }

    static func forDelivery(_ board: NSPasteboard, autoPaste: Bool) -> RecordingPaste {
        pendingMovie?.cancel()
        return RecordingPaste(board, target: autoPaste && board.name == NSPasteboard.general.name ? Editor.focused() : nil)
    }

    static func stopRestoring() {
        pendingMovie?.cancel()
        pendingMovie = nil
        restoreWatch?.cancel()
        restoreWatch = nil
    }

    nonisolated static func message(text: String, folder: URL) -> String {
        Library.paste(text, folder: folder)
    }

    // The companion adds a space on either side and can continue a sentence
    // with a lowercase initial even when history starts with a capital.
    static func matchesDictation(_ clipboard: String?, history: String) -> Bool {
        guard let clipboard, let initial = history.first else { return false }
        func padding(_ c: Character?) -> Bool { c == " " || c == "\u{00a0}" }
        var candidate = padding(clipboard.last) ? clipboard.dropLast() : clipboard[...]
        if padding(candidate.first) { candidate = candidate.dropFirst() }
        guard let first = candidate.first else { return false }
        return first.lowercased() == initial.lowercased() && candidate.dropFirst() == history.dropFirst()
    }

    static func shouldRestore(_ value: String?, empty: Bool, previous: String?,
                              text: String, message: String) -> Bool {
        guard value != message else { return false }
        guard let value else { return empty && previous == nil }
        return value == previous || matchesDictation(value, history: text)
    }

    func matchesPrevious(_ value: String?) -> Bool {
        if let value { return value == previous }
        guard let previousImage else { return false }
        return Self.screenshot(board) == previousImage
    }

    func publish(_ paste: String, movie: URL? = nil) throws {
        if let movie { video = try VideoClipboard(movie: movie) }
        guard board.changeCount == release else { throw TakeFailure.changed }
        Self.stopRestoring()
        try write(paste, replacing: release, old: previous)
    }

    func deliver(text: String, folder: URL, flow: WisprFlow?, autoPaste: Bool,
                 log: TakeLog, subtitles: Bool = false, withheld: () -> Bool = { false }) async throws -> Bool {
        if let flow, flow.mayInsertWords, !text.isEmpty {
            // History can commit before the helper posts its key. The deadline
            // limits waiting; its expiry never authorizes an insertion.
            let deadline = ContinuousClock.now + .milliseconds(250)
            while flow.mayInsertWords && !flow.superseded && !withheld() && .now < deadline {
                try await Task.sleep(for: .milliseconds(8))
            }
        }
        guard !withheld() else { return false }
        guard flow?.superseded != true else { throw TakeFailure.changed }
        let message = Self.message(text: text, folder: folder)
        let intercepted = flow?.interceptedPaste == true
        let uncertain = flow?.mayInsertWords == true
        let copyOnly = !uncertain && (!autoPaste || target == nil)
        if copyOnly {
            await offerMovie(folder, subtitles: subtitles, log: log)
            guard !withheld(), flow?.superseded != true else { throw TakeFailure.changed }
        }
        let observed = board.changeCount
        let current = board.string(forType: .string)
        guard board.changeCount == observed else {
            log.write("paste", "clipboard changed during read")
            throw TakeFailure.changed
        }
        let helperWrite = intercepted && Self.matchesDictation(current, history: text)
        if observed != release, !helperWrite {
            guard intercepted, matchesPrevious(current) else {
                log.write("paste", "preserved new clipboard intercepted=\(intercepted) hasText=\(current != nil)")
                throw TakeFailure.changed
            }
        }
        Self.stopRestoring()
        try write(message, replacing: observed, old: current)
        let version = board.changeCount
        log.write("paste", "target=\(target != nil) intercepted=\(intercepted) uncertain=\(uncertain)")
        if intercepted && flow?.superseded != true && !withheld() {
            Self.restoreWatch = Task {
                await self.watch(version: version, text: text, message: message, log: log)
            }
        }
        func skip(_ reason: String) throws -> Bool {
            try verifyCopy(message)
            log.write("paste", "copy only: " + reason)
            return false
        }
        guard autoPaste else { return try skip("disabled") }
        guard !uncertain else { return try skip("helper unresolved") }
        guard let target else { return try skip("no eligible editor") }
        guard target.stillFocused else { return try skip("focus changed") }
        guard !target.changed else { return try skip("text or selection changed") }
        guard board.changeCount == version else { return try skip("clipboard changed") }
        guard !withheld() else { return try skip("withheld") }
        let pasted = await target.paste(message, log: log)
        log.write("paste", "editor verified=\(pasted)")
        if !pasted && !withheld() { try verifyCopy(message) }
        if pasted && !withheld() && board.changeCount == version {
            // The editor already received text. Never hold the recorder open for an export.
            if subtitles {
                Self.pendingMovie = Task { await self.addVideo(folder, subtitles: true, message: message, version: version, log: log) }
            } else {
                await addVideo(folder, subtitles: false, message: message, version: version, log: log)
            }
        }
        return pasted
    }

    private func addVideo(_ folder: URL, subtitles: Bool, message: String, version: Int, log: TakeLog) async {
        guard board.changeCount == version else { return }
        await offerMovie(folder, subtitles: subtitles, log: log)
        guard !Task.isCancelled, video != nil, board.changeCount == version else { return }
        do { try write(message, replacing: version, old: message) }
        catch { log.write("paste", "skipped adding video after editor delivery") }
    }

    private func offerMovie(_ folder: URL, subtitles: Bool, log: TakeLog) async {
        do {
            let url = try await SharedVideo.prepare(folder: folder, subtitles: subtitles)
            video = try VideoClipboard(movie: url)
        } catch { log.write("paste", "movie unavailable, preserving text delivery") }
    }

    private func watch(version: Int, text: String, message: String, log: TakeLog) async {
        var owned = version
        let deadline = ContinuousClock.now + .seconds(2)
        while .now < deadline {
            do { try await Task.sleep(for: .milliseconds(35)) } catch { return }
            guard let next = checkClipboard(owned: owned, text: text, message: message, log: log) else { return }
            owned = next
        }
        log.write("paste", "watch finished messagePresent=\(board.string(forType: .string) == message)")
    }

    /// Returns the revision we own, or nil when the watcher should stop.
    func checkClipboard(owned: Int, text: String, message: String, log: TakeLog) -> Int? {
        let revision = board.changeCount
        guard revision != owned else { return owned }
        // changeCount tracks ownership. A clear and the following write
        // can share one revision. Only cache revisions we wrote ourselves.
        let value = board.string(forType: .string)
        guard let types = board.types, board.changeCount == revision else { return owned }
        if value == message { return owned }
        if value == nil && types.contains(.string) { return owned }
        if types.isEmpty && (previous != nil || previousImage != nil) { return owned }
        let restored = matchesPrevious(value) || Self.shouldRestore(
            value, empty: types.isEmpty, previous: previous, text: text, message: message)
        guard board.changeCount == revision else { return owned }
        guard restored else {
            log.write("paste", "preserved newer copy hasText=\(value != nil) priorImage=\(previousImage != nil)")
            return nil
        }
        do {
            try write(message, replacing: revision, old: value)
            let written = board.changeCount
            log.write("paste", "clipboard restored")
            return written
        } catch {
            log.write("paste", "clipboard restore failed")
            return nil
        }
    }

    private func write(_ paste: String, replacing revision: Int, old: String?) throws {
        let item = NSPasteboardItem()
        if let video, !video.offer(on: item) { throw TakeFailure.write }
        guard item.setString(paste, forType: .string) else { throw TakeFailure.write }
        guard board.changeCount == revision else { throw TakeFailure.changed }
        let cleared = board.clearContents()
        guard board.changeCount == cleared else { throw TakeFailure.changed }
        guard commit(item) else {
            if board.changeCount == cleared, let old { board.setString(old, forType: .string) }
            throw TakeFailure.write
        }
        try verifyCopy(paste)
    }

    // A successful pasteboard call alone does not prove Command-V will
    // recover this recording. Another process can replace it before return.
    private func verifyCopy(_ message: String) throws {
        let revision = board.changeCount
        guard board.string(forType: .string) == message, board.changeCount == revision else {
            throw TakeFailure.changed
        }
    }
}

@MainActor private struct Editor: PasteTarget {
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
        guard let initial = attribute(element, kAXValueAttribute), let selection = selectedRange(element) else { return nil }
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

    func paste(_ insertion: String, log: TakeLog) async -> Bool {
        guard stillFocused,
              let down = CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: false) else { return false }
        guard !changed,
              NSPasteboard.general.string(forType: .string) == insertion else { return false }
        for event in [down, up] {
            event.flags = .maskCommand
            event.postToPid(pid)
        }
        log.write("paste", "paste posted chars=\(insertion.count)")
        // Give rich editors time to update their accessibility tree. Never
        // post another key if the result is ambiguous.
        for delay in [16, 32, 64, 128, 256, 512] {
            do { try await Task.sleep(for: .milliseconds(delay)) } catch { return false }
            if let value = Self.attribute(element, kAXValueAttribute), value != initial,
               Self.confirms(insertion, before: initial, after: value) { return true }
        }
        return false
    }
}
