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

struct FlowPreferences: Decodable {
    struct Session: Decodable {
        let uuid: String
        let startTimestamp: Double

        func startedSince(_ firstFn: Date?) -> Bool {
            guard let firstFn else { return false }
            return startTimestamp >= floor(firstFn.timeIntervalSince1970 * 1000)
        }
    }
    struct User: Decodable {
        let shortcuts: [String: String]?
        let email: String?
        let localDataPolicy: String?
        let commandModeEnabled: Bool?

        private enum Keys: CodingKey { case shortcuts, email, localDataPolicy, commandModeEnabled }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: Keys.self)
            shortcuts = try values.decodeIfPresent([String: String].self, forKey: .shortcuts)
            email = try values.decodeIfPresent(String.self, forKey: .email)
            localDataPolicy = try values.decodeIfPresent(String.self, forKey: .localDataPolicy)
            // An unrecognized switch value cannot establish that a feature is disabled.
            do { commandModeEnabled = try values.decodeIfPresent(Bool.self, forKey: .commandModeEnabled) }
            catch DecodingError.typeMismatch { commandModeEnabled = nil }
        }
    }
    let user: User?
    let activeDictationSession: Session?

    private enum Keys: CodingKey { case user, activeDictationSession }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: Keys.self)
        user = try values.decode(User?.self, forKey: .user)
        activeDictationSession = try values.decode(Session?.self, forKey: .activeDictationSession)
    }

    static let folder = URL.homeDirectory.appending(path: "Library/Application Support/Wispr Flow")
    static func read() throws -> Self {
        struct Config: Decodable { let prefs: FlowPreferences }
        do {
            let data = try Data(contentsOf: folder.appending(path: "config.json"))
            return try JSONDecoder().decode(Config.self, from: data).prefs
        } catch { throw FlowFailure.preferencesUnavailable }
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
