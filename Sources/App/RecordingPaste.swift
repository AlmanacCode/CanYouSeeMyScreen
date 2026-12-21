import AppKit
import Transcription

@MainActor struct RecordingPaste {
    private let board: NSPasteboard
    private let release: Int
    private let commit: (NSPasteboardItem) -> Bool

    init(_ board: NSPasteboard, commit: ((NSPasteboardItem) -> Bool)? = nil) {
        self.board = board
        release = board.changeCount
        self.commit = commit ?? { board.writeObjects([$0]) }
    }

    enum Failure: LocalizedError {
        case changed, write, restore
        var errorDescription: String? {
            switch self {
            case .changed: "The clipboard changed. Copy the saved recording from Recordings."
            case .write: "Couldn’t copy the recording. Try Copy in Recordings."
            case .restore: "Couldn’t restore the clipboard. The recording is saved in Recordings."
            }
        }
    }

    func publish(_ paste: String, wispr: Bool = true, dictation: String? = nil,
                 attemptedAt: Int? = nil, flow: WisprFlow? = nil) throws {
        let current = board.changeCount
        if wispr && current != release {
            guard current == attemptedAt, board.pasteboardItems?.count == 1,
                  let dictation, !dictation.isEmpty,
                  board.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) == dictation
            else { throw Failure.changed }
        }
        let published = try write(paste, replacing: current)
        guard wispr, board.name == NSPasteboard.general.name, let flow else { return }
        flow.onInsertion { count, text in
            // Only the intercepted helper event authorizes repair. A later
            // restore or another copy with identical text has no such proof.
            guard count > published, count <= published + 2, board.changeCount == count,
                  board.pasteboardItems?.count == 1, text == dictation else { return }
            do { _ = try write(paste, replacing: count) }
            catch { NSLog("Recording paste: %@", error.localizedDescription) }
        }
    }

    private func write(_ paste: String, replacing count: Int) throws -> Int {
        let item = NSPasteboardItem()
        guard item.setString(paste, forType: .string) else { throw Failure.write }
        let previous = try (board.pasteboardItems ?? []).map { original in
            let copy = NSPasteboardItem()
            for type in original.types {
                guard let data = original.data(forType: type), copy.setData(data, forType: type)
                else { throw Failure.write }
            }
            return copy
        }
        guard board.changeCount == count else { throw Failure.changed }
        let cleared = board.clearContents()
        guard board.changeCount == cleared else { throw Failure.changed }
        guard commit(item) else {
            if board.changeCount == cleared, !previous.isEmpty, !board.writeObjects(previous) {
                throw Failure.restore
            }
            throw Failure.write
        }
        return board.changeCount
    }
}
