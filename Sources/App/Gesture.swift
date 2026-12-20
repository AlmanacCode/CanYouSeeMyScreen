import Shortcut

enum Phase: Equatable {
    case idle, provisional, recording, locked, finishing, copied

    var live: Bool { self == .provisional || self == .recording || self == .locked }

    enum Signal { case shortcut(ShortcutEvent), started, published, reset }

    mutating func accept(_ signal: Signal) -> Bool {
        switch (self, signal) {
        case (.idle, .shortcut(.down)), (.copied, .shortcut(.down)): self = .provisional
        case (.provisional, .started): self = .recording
        case (.provisional, .shortcut(.lock)), (.recording, .shortcut(.lock)): self = .locked
        case (_, .shortcut(.cancel)), (_, .shortcut(.up)):
            guard live else { return false }
            self = .finishing
        case (.finishing, .published): self = .copied
        case (.copied, .reset), (.finishing, .reset): self = .idle
        default: return false
        }
        return true
    }
}
