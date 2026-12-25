import AppKit
import Recording
import Wispr

/// What is known about one delivery. "Posted" means the keys were sent and the
/// editor never showed the text, which is normal for some apps.
enum Receipt: Equatable { case withheld, copied, posted, pasted }

/// One message's way to the clipboard and the editor, from the moment it was asked for.
@MainActor final class Delivery {
    private let outbox: Outbox
    private(set) var withdrawn = false
    private var video: VideoClipboard?
    private var board: NSPasteboard { outbox.board }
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

    init(_ outbox: Outbox, target: (any PasteTarget)?) {
        self.outbox = outbox
        self.target = target
        let board = outbox.board
        release = board.changeCount
        previous = board.string(forType: .string)
        previousImage = previous == nil ? Self.screenshot(board) : nil
    }

    /// Escape, a failure or quitting. The recording is still saved.
    func withdraw() { withdrawn = true }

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

    /// Copies the message, and the movie for apps that accept one.
    func copy(_ message: String, movie: URL? = nil) throws {
        if let movie { video = try VideoClipboard(movie: movie) }
        try write(message, replacing: release, old: previous)
    }

    /// Offers a file to Finder and movie bytes to chat apps. It has no text
    /// that might paste a local path into a chat.
    func copyVideo(_ url: URL) throws {
        let item = NSPasteboardItem()
        guard try VideoClipboard(movie: url).offer(on: item), item.setString(url.absoluteString, forType: .fileURL)
        else { throw TakeFailure.write }
        _ = try outbox.write(item, for: self, replacing: release, old: previous)
    }

    func deliver(text: String, folder: URL, flow: WisprFlow?, autoPaste: Bool,
                 log: TakeLog, subtitles: Bool = false) async throws -> Receipt {
        if let flow, flow.mayInsertWords, !text.isEmpty {
            // History can commit before the helper posts its key. The deadline
            // limits waiting; its expiry never authorizes an insertion.
            let deadline = ContinuousClock.now + .milliseconds(250)
            while flow.mayInsertWords && !flow.superseded && !withdrawn && .now < deadline {
                try await Task.sleep(for: .milliseconds(8))
            }
        }
        guard !withdrawn else { return .withheld }
        guard flow?.superseded != true else { throw TakeFailure.changed }
        let message = Library.paste(text, folder: folder)
        let intercepted = flow?.interceptedPaste == true
        let uncertain = flow?.mayInsertWords == true
        let copyOnly = !uncertain && (!autoPaste || target == nil)
        if copyOnly {
            await offerMovie(folder, subtitles: subtitles, log: log)
            guard !withdrawn else { return .withheld }
            guard flow?.superseded != true else { throw TakeFailure.changed }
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
        let version = try write(message, replacing: observed, old: current)
        log.write("paste", "target=\(target != nil) intercepted=\(intercepted) uncertain=\(uncertain)")
        if intercepted && flow?.superseded != true {
            outbox.follow {
                await self.watch(version: version, text: text, message: message, log: log)
            }
        }
        func skip(_ reason: String) throws -> Receipt {
            try verifyCopy(message)
            log.write("paste", "copy only: " + reason)
            return .copied
        }
        guard autoPaste else { return try skip("disabled") }
        guard !uncertain else { return try skip("helper unresolved") }
        guard let target else { return try skip("no eligible editor") }
        guard target.stillFocused else { return try skip("focus changed") }
        guard !target.changed else { return try skip("text or selection changed") }
        guard board.changeCount == version else { return try skip("clipboard changed") }
        guard !withdrawn else { return .withheld }
        guard outbox.holds(self) else { throw TakeFailure.changed }
        let insertion = await target.paste(message, log: log)
        log.write("paste", "editor \(insertion)")
        guard insertion == .seen else {
            guard !withdrawn else { return .withheld }
            try verifyCopy(message)
            return insertion == .posted ? .posted : .copied
        }
        if subtitles {
            // The editor already received text. Never hold the recorder open for an export.
            outbox.follow { await self.addVideo(folder, subtitles: true, message: message, version: version, log: log) }
        } else {
            await addVideo(folder, subtitles: false, message: message, version: version, log: log)
        }
        return .pasted
    }

    private func addVideo(_ folder: URL, subtitles: Bool, message: String, version: Int, log: TakeLog) async {
        guard board.changeCount == version else { return }
        await offerMovie(folder, subtitles: subtitles, log: log)
        guard !Task.isCancelled, video != nil, board.changeCount == version else { return }
        do { _ = try write(message, replacing: version, old: message) }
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
            let written = try write(message, replacing: revision, old: value)
            log.write("paste", "clipboard restored")
            return written
        } catch {
            log.write("paste", "clipboard restore failed")
            return nil
        }
    }

    @discardableResult
    private func write(_ message: String, replacing revision: Int, old: String?) throws -> Int {
        let item = NSPasteboardItem()
        if let video, !video.offer(on: item) { throw TakeFailure.write }
        guard item.setString(message, forType: .string) else { throw TakeFailure.write }
        let written = try outbox.write(item, for: self, replacing: revision, old: old)
        try verifyCopy(message)
        return written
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
