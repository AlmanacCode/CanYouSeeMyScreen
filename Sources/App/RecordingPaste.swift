import AppKit

/// Flow may put back the old item a second after our copy. Stop watching at
/// the first change, even if that change is an unrelated copy by the person.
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
        try write(paste)
        guard wispr, original != nil || wasEmpty else { return }
        let count = board.changeCount
        Task {
            let end = ContinuousClock.now + .milliseconds(1800)
            while .now < end {
                try await Task.sleep(for: .milliseconds(4))
                let current = board.changeCount
                if current == count { continue }
                let restored = wasEmpty ? board.pasteboardItems?.isEmpty == true
                    : board.string(forType: .string) == original
                if restored && board.changeCount == current {
                    do { try write(paste) }
                    catch { NSLog("Could not restore the recording paste.") }
                }
                return
            }
        }
    }

    private func write(_ paste: String) throws {
        board.clearContents()
        guard board.setString(paste, forType: .string) else { throw CocoaError(.fileWriteUnknown) }
    }
}
