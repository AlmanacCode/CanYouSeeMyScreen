import os
import Foundation

public struct WisprBinding: Sendable, Equatable {
    public let keys: Set<UInt16>
    public let action: String
    public let active: Bool

    init(keys: Set<UInt16>, action: String, active: Bool = true) {
        self.keys = keys
        self.action = action
        self.active = active
    }
}

extension WisprFlow {
    /// Every shortcut Wispr Flow has bound right now, read fresh from its preferences.
    /// A binding is active unless the preferences explicitly disable its feature.
    /// Currently only Lens depends on the command mode switch.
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
                Logger(subsystem: "dev.almanac.cysms", category: "wispr").error("Skipped a malformed Wispr Flow shortcut.")
                return nil
            }
            let active = action != "lens" || user?.commandModeEnabled != false
            return WisprBinding(keys: keys, action: action, active: active)
        }
    }
}
