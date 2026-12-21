import AppKit
import Coast
import Shortcut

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
            failedSpeech = false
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
    func report(_ message: String) {
        if message.hasPrefix("transcription ") {
            failedSpeech = true
            view.notice = "No transcript. Check your transcription settings."
            view.needsDisplay = true
            return
        }
        if message == "copied", let next = view.flow.published() {
            if failedSpeech && next == .copied {
                view.flow.resetLesson()
                view.notice = "No transcript. Check your transcription settings and try again."
                view.needsDisplay = true
                return
            }
            if next.replay {
                do {
                    let url = try services.recording()
                    Task {
                        do {
                            try await replay.open(
                                folder: url, autoplay: !view.reduced)
                            if view.reduced && next == .drawReplay { replay.seek(0.99) }
                            move(next)
                        } catch { failed() }
                    }
                } catch { failed() }
            } else {
                move(next)
            }
        } else if message.hasPrefix("error ") {
            failed()
        } else if message == "cancelled" {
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
