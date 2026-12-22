import AppKit
import Coast

extension SetupView {
    override func accessibilityRole() -> NSAccessibility.Role? {
        stage.acceptsPaste ? .textArea : super.accessibilityRole()
    }

    override func accessibilityValue() -> Any? {
        stage.acceptsPaste ? flow.draft : super.accessibilityValue()
    }

    override func accessibilitySelectedTextRange() -> NSRange {
        // This composer only appends. The editor verifies its insertion point in UTF-16.
        guard stage.acceptsPaste else { return super.accessibilitySelectedTextRange() }
        return NSRange(location: flow.draft.utf16.count, length: 0)
    }

    func spokenText(
        _ text: String, _ style: TypeStyle, _ x: CGFloat, _ y: CGFloat, _ color: NSColor = .white,
        left: Bool = false
    ) {
        instructions.append(text)
        Canvas.text(text, style, x, y, color, left: left)
    }
    func label(_ item: Action) -> String {
        switch item {
        case .back: return "Back"
        case .forward: return stage.forwardLabel
        case .close: return "Close"
        case .minimize: return "Minimize"
        case .advance: return stage == .pasted ? "Send" : primary
        case .skip: return "Not now"
        case .skill: return showingSkill ? "Back" : "See the skill"
        case .voice(let flow):
            return flow
                ? "Wispr Flow. Uses your Wispr account."
                : "Apple Speech. Works offline on this Mac."
        case .agent(let i): return Layout.agents[i] + (failedAgents[i].map { ", " + $0 } ?? "")
        case .play: return "Play or pause"
        case .seek: return "Recording position"
        }
    }
    func updateAccess() {
        if stage == .welcome { instructions.append("Recordings stay on this Mac.") }
        if stage == .trySay { instructions.insert("Say Can you see my screen?", at: 0) }
        if stage == .agents && !showingSkill {
            instructions.append(
                "Install the command and skill so your agents can watch the recordings you paste.")
        }
        if [.juniperHold, .ready].contains(stage) { instructions.insert("function and control", at: 1) }
        if stage == .pasted { instructions.insert("return", at: 1) }
        if let notice { instructions.append(notice) }
        let summary = instructions.joined(separator: " ")
        if accessibilityLabel() != summary {
            setAccessibilityLabel(summary)
            if window != nil { NSAccessibility.post(element: self, notification: .layoutChanged) }
        }
    }
    override func accessibilityChildren() -> [Any]? {
        guard let window else { return [] }
        let buttons = subviews.compactMap { $0 as? NSButton }
        let player = subviews.compactMap { $0 as? RecordingPlayer }.first
        let playback = player?.accessibilityChildren() as? [AccessibleControl]
        return buttons as [Any]
            + targets.map { item, frame in
                if let playback, playback.count == 2 {
                    if item == .play { return playback[0] }
                    if item == .seek { return playback[1] }
                }
                let child =
                    accessibleControls[item]
                    ?? AccessibleControl { [weak self] delta in
                        guard let self else { return }
                        action?(
                            item, item == .seek ? min(1, max(0, playerPosition + delta * 0.05)) : 0)
                    }

                accessibleControls[item] = child
                child.setAccessibilityParent(self)
                child.setAccessibilityFrame(window.convertToScreen(convert(frame, to: nil)))
                child.setAccessibilityLabel(label(item))
                child.setAccessibilityRole(.button)
                switch item {
                case .voice(let wispr):
                    child.setAccessibilityRole(.radioButton)
                    child.setAccessibilityValue((stage == .voice) == wispr)
                case .agent(let i):
                    child.setAccessibilityRole(.checkBox)
                    child.setAccessibilityValue(flow.selected.contains(i))
                case .seek:
                    child.setAccessibilityRole(.slider)
                    child.setAccessibilityValue(playerPosition)
                default: break
                }
                return child
            }
    }
}
