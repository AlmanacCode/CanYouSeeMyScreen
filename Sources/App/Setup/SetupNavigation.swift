import AppKit
import Coast

extension SetupView {
    var showForward: Bool {
        guard flow.revisiting, !flow.confirming else { return false }
        if let permission = stage.permission { return allowed.contains(permission) }
        return stage.waiting || stage == .manual || stage == .bridge || !stage.lesson
            || stage.replay || stage == .done || stage == .handsStopped
    }
    static let navigationWidth: CGFloat = 67
    func navigation() {
        for (item, title, x) in [
            (Action.back, "‹  Back", CGFloat(632)), (.forward, stage.forwardLabel + "  ›", 707),
        ] {
            if item == .forward && !showForward { continue }
            let r = CGRect(x: x, y: 10, width: Self.navigationWidth, height: 25)
            let enabled = item != .back || stage != .welcome
            Canvas.group(enabled ? 1 : 0.4) {
                Canvas.box(
                    r, Coast.corner, Paint.guide.withAlphaComponent(pressed == item ? 0.65 : 0.32),
                    Paint.keyBorder)
                Canvas.text(title, Layout.status, r.midX, r.midY)
            }
            if enabled { targets.append((item, r)) }
        }
    }
    func installButtons() {
        for (index, type) in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton]
            .enumerated()
        {
            guard
                let button = NSWindow.standardWindowButton(
                    type, for: [.titled, .closable, .miniaturizable])
            else { continue }
            button.setFrameOrigin(CGPoint(x: 14 + 19 * index, y: 15))
            button.target = self
            button.action = type == .closeButton ? #selector(closeSetup) : #selector(minimizeSetup)
            button.isEnabled = type != .zoomButton
            addSubview(button)
        }
    }
    @objc private func closeSetup() { action?(.close, 0) }
    @objc private func minimizeSetup() { action?(.minimize, 0) }
    func drawButtons() {
        for button in subviews.compactMap({ $0 as? NSButton }) {
            Canvas.group {
                Canvas.context.translateBy(x: button.frame.minX, y: button.frame.minY)
                button.draw(button.bounds)
            }
        }
    }
}

extension SetupController {
    func navigate(back: Bool) {
        if view.showingSkill {
            handle(.skill, 0)
            return
        }
        guard !recording, view.flow.awaiting == nil else {
            view.notice = recording ? view.stopCue : "Finishing recording…"
            view.needsDisplay = true
            return
        }
        guard back || view.showForward else { return }
        if back {
            let from = stage
            guard
                let prior = stage.previous(
                    wispr: view.hasChoice, apple: UserDefaults.standard.bool(forKey: Self.choiceKey)
                )
            else { return }
            replay.pause()
            interrupted = nil
            move(prior)
            if from == .login && prior.lesson { resumeLessons(at: prior) }
        } else if stage == .login {
            handle(.skip, 0)
        } else if stage.waiting || stage == .manual {
            move(Stage.steps[stage.index + 1][0])
        } else if stage != .ready {
            handle(.advance, 0)
        }
    }
}
