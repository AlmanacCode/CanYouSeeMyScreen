import AppKit
import Coast
import Shortcut
import os

let setupLog = Logger(subsystem: "dev.almanac.cysms", category: "setup")

func logStep(_ from: Stage, _ to: Stage, _ reason: String) {
    guard from != to else { return }
    setupLog.notice("\(from.rawValue, privacy: .public) → \(to.rawValue, privacy: .public) (\(reason, privacy: .public))")
}

extension SetupController {
    func shortcut(_ event: ShortcutEvent) -> Bool {
        guard swap == nil, (stage.waiting && flight.window.isKeyWindow) || recording else {
            return false
        }
        let before = stage
        view.flow.shortcut(event)
        if event == .down {
            recording = true
            view.insertedAt = -1
            view.notice = nil
        }
        if event == .up || event == .cancel { recording = false }
        if before != stage {
            logStep(before, stage, "event " + String(describing: event))
            entered = CACurrentMediaTime()
        }
        if view.flow.awaiting != nil && stage != .receiving {
            view.notice = "Finishing recording…"
        }
        view.needsDisplay = true
        return true
    }

    func point(_ p: CGPoint) {
        guard recording else { return }
        view.flow.point(p)
        view.needsDisplay = true
    }

    func report(_ message: TakeReport) {
        guard stage.lesson else { return }
        recording = false
        let original = stage
        let result = view.flow.result(message)
        guard case .saved(let take) = message else {
            let reason: String
            switch message {
            case .tooShort: reason = "report too short"
            case .cancelled: reason = "report cancelled"
            default: reason = "report failed"
            }
            logStep(original, stage, reason)
            entered = CACurrentMediaTime()
            services.listen(stage.waiting && flight.window.isKeyWindow)
            view.notice = result.notice
            view.needsDisplay = true
            return
        }
        logStep(original, stage, "report stop")
        let next = result.next
        let lesson = stage.index
        requesting = true
        Task {
            var notice: String?
            if next.replay {
                do {
                    try await replay.open(folder: take.folder, autoplay: !view.reduced)
                    if view.reduced && next == .drawReplay { replay.seek(0.99) }
                } catch {
                    notice = "Recording saved. Open it in Recordings to play it."
                }
            }
            // A posted paste can arrive either side of the save report.
            if stage != .pasted { move(next, reason: "report saved") }
            requesting = false
            view.notice = notice
            view.needsDisplay = true
            if stage == .receiving {
                Task {
                    try? await Task.sleep(for: .milliseconds(450))
                    if view.flow.needsManualPaste {
                        move(.manual, reason: "report without paste")
                    }
                }
            }
            do {
                try await archive.keepPractice(take.folder, lesson: lesson)
            } catch {
                setupLog.error("Could not clean up a previous practice recording")
            }
        }
    }
}
