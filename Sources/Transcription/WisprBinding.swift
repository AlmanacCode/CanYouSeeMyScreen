import Foundation

public struct WisprBinding: Sendable, Equatable {
    public let keys: Set<UInt16>
    public let action: String
}

extension WisprFlow {
    /// Every shortcut Wispr Flow has bound right now, read fresh from its preferences.
    public nonisolated static func bindings() throws -> [WisprBinding] {
        guard installed else { throw FlowFailure.missing }
        return try FlowPreferences.read().bindings()
    }
}

extension FlowPreferences {
    func bindings() throws -> [WisprBinding] {
        guard let shortcuts = user?.shortcuts else { throw FlowFailure.preferencesUnavailable }
        return shortcuts.keys.sorted().compactMap { raw in
            let parts = raw.split(separator: "+", omittingEmptySubsequences: false)
            let keys = Set(parts.compactMap { UInt16($0) })
            guard !keys.isEmpty, keys.count == parts.count, let action = shortcuts[raw] else {
                NSLog("Skipped a malformed Wispr Flow shortcut.")
                return nil
            }
            return WisprBinding(keys: keys, action: action)
        }
    }
}
