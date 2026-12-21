import AppKit

/// Flow can write either the prior clipboard or its own bare dictation after
/// Copied. Repair only those values. Any other copy ends the watch.
@MainActor struct RecordingPaste {
    private let board: NSPasteboard
    private let original: String?
    private let wasEmpty: Bool

    init(_ board: NSPasteboard) {
        self.board = board
        original = board.string(forType: .string)
        wasEmpty = board.pasteboardItems?.isEmpty != false
    }

    func publish(_ paste: String, wispr: Bool) throws {
        let temporary = wispr ? board.string(forType: .string) : nil
        try write(paste)
        guard wispr else { return }
        var count = board.changeCount
        Task {
            let end = ContinuousClock.now + .milliseconds(2200)
            while .now < end {
                try await Task.sleep(for: .milliseconds(3))
                let current = board.changeCount
                if current == count { continue }
                // clearContents advances the count before the writer sets its item.
                var text = board.string(forType: .string)
                if text == nil {
                    try await Task.sleep(for: .milliseconds(6))
                    text = board.string(forType: .string)
                }
                guard board.changeCount == current else { return }
                let restored = wasEmpty ? board.pasteboardItems?.isEmpty == true
                    : original != nil && text == original
                let bare = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let dictation = !bare.isEmpty && paste.hasPrefix(bare + "\nHere's my screen recording:\n")
                guard restored || dictation || (temporary != nil && text == temporary) else { return }
                do { try write(paste) }
                catch { NSLog("Could not restore the recording paste."); return }
                count = board.changeCount
                if restored { return }
            }
        }
    }

    private func write(_ paste: String) throws {
        board.clearContents()
        guard board.setString(paste, forType: .string) else { throw CocoaError(.fileWriteUnknown) }
    }
}
