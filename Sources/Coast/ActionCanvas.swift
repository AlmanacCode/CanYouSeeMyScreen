import AppKit

@MainActor public final class AccessibleControl: NSAccessibilityElement {
    nonisolated let invoke: @MainActor @Sendable (Double) -> Void
    private nonisolated let onFocus: (@MainActor @Sendable () -> Void)?
    public init(onFocus: (@MainActor @Sendable () -> Void)? = nil, _ action: @escaping @MainActor @Sendable (Double) -> Void) {
        self.onFocus = onFocus
        invoke = action
        super.init()
    }
    public override func accessibilityPerformPress() -> Bool {
        Task { @MainActor [invoke] in invoke(0) }
        return true
    }
    public override func accessibilityPerformIncrement() -> Bool {
        Task { @MainActor [invoke] in invoke(1) }
        return true
    }
    public override func accessibilityPerformDecrement() -> Bool {
        Task { @MainActor [invoke] in invoke(-1) }
        return true
    }
    public override func setAccessibilityFocused(_ focused: Bool) {
        if focused, let onFocus { Task { @MainActor in onFocus() } }
        super.setAccessibilityFocused(focused)
    }
}

open class FocusCanvas: NSView {
    public override var acceptsFirstResponder: Bool { true }
    public override var isFlipped: Bool { true }

    public func nextFocus<T: Equatable>(_ items: [T], after current: T?, backward: Bool) -> T? {
        guard !items.isEmpty else { return nil }
        let i = current.flatMap { items.firstIndex(of: $0) } ?? (backward ? 0 : -1)
        return items[(i + (backward ? -1 : 1) + items.count) % items.count]
    }
}

open class ActionCanvas: FocusCanvas {
    public typealias Target = (frame: CGRect, run: () -> Void, label: String, clip: URL?, keyboardOnly: Bool)
    public var targets = [Target]()
    public var focused: Int?
    private var children = [Int: AccessibleControl]()
    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    public override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
    }
    public required init?(coder: NSCoder) { nil }

    public func hit(
        _ rect: CGRect, _ label: String, clip: URL? = nil, keyboardOnly: Bool = false, _ run: @escaping () -> Void
    ) {
        targets.append((rect, run, label, clip, keyboardOnly))
    }
    public func invoke(_ index: Int) {
        guard targets.indices.contains(index) else { return }
        targets[index].run()
        needsDisplay = true
    }
    public func focus(_ index: Int) {
        guard targets.indices.contains(index), !targets[index].label.isEmpty else { return }
        window?.makeFirstResponder(self)
        focused = index
        needsDisplay = true
        if let child = accessible(index) {
            NSAccessibility.post(element: child, notification: .focusedUIElementChanged)
        }
    }
    public func ring() {
        guard let focused, targets.indices.contains(focused),
            window?.firstResponder === self, !targets[focused].label.isEmpty
        else { return }
        Canvas.box(targets[focused].frame.insetBy(dx: -2, dy: -2), Coast.corner + 2, .clear, Paint.accent, 2)
    }
    open func advance(backward: Bool) {
        let indices = targets.indices.filter { !targets[$0].label.isEmpty }
        if let next = nextFocus(indices, after: focused, backward: backward) { focus(next) }
    }
    open func handleKey(_ event: NSEvent) -> Bool {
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
    private func accessible(_ index: Int) -> AccessibleControl? {
        guard let window, targets.indices.contains(index), !targets[index].keyboardOnly,
            !targets[index].label.isEmpty
        else { return nil }
        let label = targets[index].label
        let child: AccessibleControl
        if let cached = children[index], cached.accessibilityLabel() == label {
            child = cached
        } else {
            child = AccessibleControl(onFocus: { [weak self] in
                guard let self, targets.indices.contains(index), targets[index].label == label else { return }
                if focused != index { focus(index) }
            }) { [weak self] _ in
                guard let self, targets.indices.contains(index), targets[index].label == label else { return }
                invoke(index)
            }
            children[index] = child
        }
        child.setAccessibilityParent(self)
        child.setAccessibilityRole(.button)
        child.setAccessibilityLabel(targets[index].label)
        child.setAccessibilityFrame(window.convertToScreen(convert(targets[index].frame, to: nil)))
        return child
    }
    open override func accessibilityChildren() -> [Any]? {
        var elements: [Any] = targets.indices.compactMap { accessible($0) }
        elements.append(contentsOf: subviews.filter { !$0.isHidden })
        return elements
    }
}
