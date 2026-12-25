import AppKit

/// The only writer of the clipboard. Whoever asked last holds the turn. Older
/// work may finish, but it can no longer write.
@MainActor final class Outbox {
    let board: NSPasteboard
    private let commit: (NSPasteboardItem) -> Bool
    private weak var holder: Delivery?
    private var followUps = [Task<Void, Never>]()

    init(_ board: NSPasteboard = .general, commit: ((NSPasteboardItem) -> Bool)? = nil) {
        self.board = board
        self.commit = commit ?? { board.writeObjects([$0]) }
    }

    /// Open at the moment the person asks, before preparing anything slow.
    func open(pasting: Bool = false) -> Delivery {
        // A private board belongs to a check, which must never type into the front app.
        open(target: pasting && board.name == NSPasteboard.general.name ? Editor.focused(logging: true) : nil)
    }

    func open(target: (any PasteTarget)?) -> Delivery {
        stopFollowUps()
        let delivery = Delivery(self, target: target)
        holder = delivery
        return delivery
    }

    /// Work that continues after a delivery returns: guarding the clipboard, adding the video.
    func follow(_ work: @escaping @MainActor () async -> Void) {
        followUps.append(Task { await work() })
    }

    func stopFollowUps() {
        for task in followUps { task.cancel() }
        followUps.removeAll()
    }

    func holds(_ delivery: Delivery) -> Bool { holder === delivery }

    /// Returns the revision we wrote. The turn, the revision and the write are
    /// checked together, with nothing of ours able to run between them.
    func write(_ item: NSPasteboardItem, for delivery: Delivery, replacing revision: Int, old: String?) throws -> Int {
        guard holds(delivery), !delivery.withdrawn, board.changeCount == revision else { throw TakeFailure.changed }
        let cleared = board.clearContents()
        guard board.changeCount == cleared else { throw TakeFailure.changed }
        guard commit(item) else {
            if board.changeCount == cleared, let old { board.setString(old, forType: .string) }
            throw TakeFailure.write
        }
        guard board.changeCount == cleared else { throw TakeFailure.changed }
        return cleared
    }
}
