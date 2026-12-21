import AppKit
import Coast
import Shortcut

extension SetupFlow {
    mutating func savedLesson(copied: Bool) -> Stage? {
        guard let next = published() else { return nil }
        // The composer is simulated. Never ask for a paste of unrelated data.
        return next == .copied && !copied ? .pasted : next
    }
}

extension SetupController {
    func shortcut(_ e: ShortcutEvent, _ time: UInt64) -> ShortcutEvent? {
        guard swap == nil, (stage.waiting && flight.window.isKeyWindow) || recording else {
            return nil
        }
        if e == .lock && stage != .handsHeld {
            recording = false
            view.flow.resetLesson()
            view.needsDisplay = true
            return .cancel
        }
        let before = stage
        view.flow.shortcut(e, at: Double(time) / 1e9)
        if e == .down {
            recording = true
            view.notice = nil
        }
        if e == .up || e == .cancel { recording = false }
        if before != stage {
            entered = CACurrentMediaTime()
            view.needsDisplay = true
        }
        if view.flow.awaiting != nil {
            view.notice = "Finishing recording…"
            view.needsDisplay = true
        }
        if e == .up && view.flow.awaiting == nil { return .cancel }
        return e
    }
    func point(_ p: CGPoint) {
        guard recording, view.flow.awaiting == nil else { return }
        let r = stage.practice ? Layout.lasso : Layout.pad
        let old = stage
        view.flow.point(
            .init(x: (p.x - r.minX) / r.width, y: (p.y - r.minY) / r.height),
            at: CACurrentMediaTime())
        if old != stage && stage != .juniperCircle { entered = CACurrentMediaTime() }
        view.needsDisplay = true
    }
    func report(_ message: TakeReport) {
        switch message {
        case .saved(let folder, let copied):
            guard let next = view.flow.savedLesson(copied: copied) else { return }
            if next.replay {
                Task {
                    do {
                        try await replay.open(folder: folder, autoplay: !view.reduced)
                        if view.reduced && next == .drawReplay { replay.seek(0.99) }
                        move(next)
                    } catch { failed() }
                }
            } else {
                move(next)
                if !copied {
                    view.notice = "Recording saved. The recording wasn’t copied."
                    view.needsDisplay = true
                }
            }
        case .failed:
            failed()
        case .cancelled:
            recording = false
            view.flow.resetLesson()
            view.notice =
                stage == .handsHold
                ? "Tap space before you let go."
                : stage == .juniperHold
                    ? "Circle the button while you hold."
                    : "Keep holding while you talk, then let go."
            view.needsDisplay = true
        }
    }
    func failed() {
        recording = false
        view.flow.resetLesson()
        view.notice = "Couldn’t finish the recording. Check permissions and try again."
        view.needsDisplay = true
    }
}
