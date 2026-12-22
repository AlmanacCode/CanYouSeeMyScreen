import AppKit
import Coast

extension SetupView {
    // Settings can stay active even after the setup window is back in front.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func hit(_ e: NSEvent) -> Action? {
        let p = convert(e.locationInWindow, from: nil)
        return targets.first { $0.1.contains(p) }?.0
    }
    override func mouseDown(with event: NSEvent) {
        pressed = hit(event)
        if pressed == nil {
            window?.performDrag(with: event)
            return
        }
        window?.makeFirstResponder(self)
        focus = nil
        needsDisplay = true
    }
    override func mouseUp(with event: NSEvent) {
        defer {
            pressed = nil
            needsDisplay = true
        }
        if let pressed, pressed == hit(event), pressed != .seek { action?(pressed, 0) }
    }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if [123, 124].contains(event.keyCode), !event.isARepeat,
            !(window?.firstResponder is NSTextView),
            event.modifierFlags.intersection([.command, .control, .option]).isEmpty
        {
            action?(event.keyCode == 123 ? .back : .forward, 0)
            return true
        }
        if event.modifierFlags.contains(.command), let key = event.charactersIgnoringModifiers,
            ["q", "w", "m"].contains(key)
        {
            action?(key == "m" ? .minimize : .close, 0)
            return true
        }
        if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers == "v" || event.keyCode == 9,
            stage.acceptsPaste || flow.awaiting != nil
        {
            guard !event.isARepeat else { return true }
            receivePaste(NSPasteboard.general.string(forType: .string) ?? "")
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
    func receivePaste(_ text: String) {
        setupLog.notice("paste received characters=\(text.count, privacy: .public)")
        let before = stage
        guard stage.acceptsPaste, stage != .pasted else { return }
        firstNewLine = flow.draft.split(whereSeparator: \.isNewline).count
        notice = flow.paste(text)
        if notice == nil { insertedAt = elapsed }
        logStep(before, stage, "event paste")
        needsDisplay = true
    }

    override func keyDown(with event: NSEvent) {
        if showingSkill && [53, 36, 76].contains(event.keyCode) {
            action?(.skill, 0)
            return
        }
        if stage.replay, event.keyCode == 49, focus != .advance,
            let player = subviews.compactMap({ $0 as? RecordingPlayer }).first
        {
            player.keyDown(with: event)
            return
        }
        guard !event.isARepeat else { return }
        switch event.keyCode {
        case 48:
            focus = nextFocus(
                targets.map(\.0), after: focus, backward: event.modifierFlags.contains(.shift))
            needsDisplay = true
        case 123, 124:
            action?(event.keyCode == 123 ? .back : .forward, 0)
        case 36, 76, 49:
            if stage == .manual || stage == .receiving { return }
            if stage == .pasted && focus == nil {
                if event.keyCode != 49 { action?(.advance, 0) }
                return
            }
            if let focus {
                if focus == .seek {
                    action?(.seek, min(1, playerPosition + 0.05))
                } else {
                    action?(focus, 0)
                    if case .voice = focus { self.focus = focus }
                }
            } else if targets.contains(where: { $0.0 == .advance }) {
                action?(.advance, 0)
            }
        default: super.keyDown(with: event)
        }
    }
}
