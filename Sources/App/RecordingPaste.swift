import AppKit

@MainActor struct RecordingPaste {
    private let board: NSPasteboard

    init(_ board: NSPasteboard) {
        self.board = board
    }

    func publish(_ paste: String, wispr: Bool = true, dictation: String? = nil, attemptedAt: Int? = nil) throws {
        let before = board.changeCount
        let published = try write(paste)
        guard wispr, board.name == NSPasteboard.general.name, let attemptedAt,
              before == attemptedAt, let dictation, !dictation.isEmpty else { return }
        Task {
            let end = ContinuousClock.now + .milliseconds(1600)
            while .now < end {
                try await Task.sleep(for: .milliseconds(3))
                let current = board.changeCount
                if current == published { continue }
                // This helper clears and rewrites its bare result. Never repair
                // rich data, the old clipboard, or a second intervening copy.
                guard (1...2).contains(current - published),
                      board.pasteboardItems?.count == 1,
                      board.types?.allSatisfy({ $0 == .string || $0.rawValue == "NSStringPboardType" }) == true,
                      board.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) == dictation,
                      board.changeCount == current else { return }
                do { _ = try write(paste) }
                catch { NSLog("Could not restore the recording paste.") }
                return
            }
        }
    }

    private func write(_ paste: String) throws -> Int {
        let item = NSPasteboardItem()
        guard item.setString(paste, forType: .string) else { throw CocoaError(.fileWriteUnknown) }
        board.clearContents()
        guard board.writeObjects([item]) else { throw CocoaError(.fileWriteUnknown) }
        return board.changeCount
    }
}
