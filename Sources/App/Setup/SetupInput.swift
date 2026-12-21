import AppKit
import Coast

extension SetupView {
    func hit(_ e: NSEvent) -> Action? {
        let p = convert(e.locationInWindow, from: nil)
        if p.y < 36 && p.x < 33 { return .close }
        if p.y < 36 && p.x < 51 { return .minimize }
        return targets.first { $0.1.contains(p) }?.0
    }
    override func mouseDown(with event: NSEvent) {
        pressed = hit(event)
        if pressed == nil && convert(event.locationInWindow, from: nil).y < 42 {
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
        if event.modifierFlags.contains(.command), let key = event.charactersIgnoringModifiers,
            ["q", "w", "m"].contains(key)
        {
            action?(key == "m" ? .minimize : .close, 0)
            return true
        }
        if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers == "v",
            stage == .copied
        {
            action?(.advance, 0)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
    override func keyDown(with event: NSEvent) {
        if stage.replay, [49, 123, 124].contains(event.keyCode), focus != .advance,
            let player = subviews.compactMap({ $0 as? RecordingPlayer }).first
        {
            player.keyDown(with: event)
            return
        }
        guard !event.isARepeat else { return }
        switch event.keyCode {
        case 48:
            guard !targets.isEmpty else { return }
            let direction = event.modifierFlags.contains(.shift) ? -1 : 1
            let i = targets.firstIndex { $0.0 == focus } ?? (direction > 0 ? -1 : 0)
            focus = targets[(i + direction + targets.count) % targets.count].0
            needsDisplay = true
        case 123, 124:
            if focus == .seek {
                action?(
                    .seek, min(1, max(0, playerPosition + (event.keyCode == 123 ? -0.05 : 0.05))))
            }
        case 36, 76, 49:
            if stage == .copied { return }
            if event.keyCode != 49 && targets.contains(where: { $0.0 == .advance }) {
                action?(.advance, 0)
                return
            }
            if let focus {
                action?(focus, 0)
            } else if targets.contains(where: { $0.0 == .advance }) {
                action?(.advance, 0)
            }
        default: super.keyDown(with: event)
        }
    }
}
