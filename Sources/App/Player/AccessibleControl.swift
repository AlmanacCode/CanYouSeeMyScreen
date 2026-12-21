import AppKit

@MainActor final class AccessibleControl: NSAccessibilityElement {
    nonisolated let invoke: @MainActor @Sendable (Double) -> Void
    init(_ action: @escaping @MainActor @Sendable (Double) -> Void) {
        invoke = action
        super.init()
    }
    override func accessibilityPerformPress() -> Bool {
        Task { @MainActor [invoke] in invoke(0) }
        return true
    }
    override func accessibilityPerformIncrement() -> Bool {
        Task { @MainActor [invoke] in invoke(1) }
        return true
    }
    override func accessibilityPerformDecrement() -> Bool {
        Task { @MainActor [invoke] in invoke(-1) }
        return true
    }
}
