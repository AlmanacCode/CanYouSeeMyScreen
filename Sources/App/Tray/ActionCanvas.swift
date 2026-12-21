import AppKit
import Coast

/// Each drawn control has one action shared by pointer, keyboard and VoiceOver.
@MainActor final class CanvasAction: NSAccessibilityElement {
    private nonisolated let perform: @MainActor @Sendable (Bool) -> Void
    init(_ perform: @escaping @MainActor @Sendable (Bool) -> Void) {
        self.perform = perform
        super.init()
    }
    override func accessibilityPerformPress() -> Bool {
        Task { @MainActor [perform] in perform(true) }
        return true
    }
    override func setAccessibilityFocused(_ focused: Bool) {
        if focused { Task { @MainActor [perform] in perform(false) } }
        super.setAccessibilityFocused(focused)
    }
}

class ActionCanvas: NSView {
    typealias Target = (frame: CGRect, run: () -> Void, label: String, clip: URL?, keyboardOnly: Bool)
    var targets = [Target]()
    var focused: Int?
    private var children = [Int: CanvasAction]()
    override var acceptsFirstResponder: Bool { true }
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
    }
    required init?(coder: NSCoder) { nil }

    func hit(
        _ rect: CGRect, _ label: String, clip: URL? = nil, keyboardOnly: Bool = false, _ run: @escaping () -> Void
    ) {
        targets.append((rect, run, label, clip, keyboardOnly))
    }
    func invoke(_ index: Int) {
        guard targets.indices.contains(index) else { return }
        targets[index].run()
        needsDisplay = true
    }
    func focus(_ index: Int) {
        guard targets.indices.contains(index), !targets[index].label.isEmpty else { return }
        window?.makeFirstResponder(self)
        focused = index
        needsDisplay = true
        if let child = accessible(index) {
            NSAccessibility.post(element: child, notification: .focusedUIElementChanged)
        }
    }
    func ring() {
        guard let focused, targets.indices.contains(focused),
            window?.firstResponder === self, !targets[focused].label.isEmpty
        else { return }
        Canvas.box(targets[focused].frame.insetBy(dx: -2, dy: -2), Coast.corner + 2, .clear, Paint.accent, 2)
    }
    func advance(backward: Bool) {
        let indices = targets.indices.filter { !targets[$0].label.isEmpty }
        guard !indices.isEmpty else { return }
        let step = backward ? -1 : 1
        let position = focused.flatMap { indices.firstIndex(of: $0) } ?? (backward ? 0 : -1)
        focus(indices[(position + step + indices.count) % indices.count])
    }
    func handleKey(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown, event.modifierFlags.intersection([.command, .control, .option]).isEmpty
        else { return false }
        if event.keyCode == 48 {
            advance(backward: event.modifierFlags.contains(.shift))
            return true
        }
        if [36, 49, 76].contains(event.keyCode), let focused, window?.firstResponder === self {
            if !event.isARepeat { invoke(focused) }
            return true
        }
        return false
    }
    private func accessible(_ index: Int) -> CanvasAction? {
        guard let window, targets.indices.contains(index), !targets[index].keyboardOnly,
            !targets[index].label.isEmpty
        else { return nil }
        let label = targets[index].label
        let child: CanvasAction
        if let cached = children[index], cached.accessibilityLabel() == label {
            child = cached
        } else {
            child = CanvasAction { [weak self] press in
                // A redraw can replace a button while an accessibility action is queued.
                guard let self, targets.indices.contains(index), targets[index].label == label else { return }
                if press { invoke(index) } else if focused != index { focus(index) }
            }
            children[index] = child
        }
        child.setAccessibilityParent(self)
        child.setAccessibilityRole(.button)
        child.setAccessibilityLabel(targets[index].label)
        child.setAccessibilityFrame(window.convertToScreen(convert(targets[index].frame, to: nil)))
        return child
    }
    override func accessibilityChildren() -> [Any]? {
        var elements: [Any] = targets.indices.compactMap { accessible($0) }
        elements.append(contentsOf: subviews.filter { !$0.isHidden })
        return elements
    }
}
