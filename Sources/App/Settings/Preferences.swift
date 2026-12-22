import AppKit
import Capture
import Coast
import Recording
import ServiceManagement
import Shortcut

@MainActor final class Preferences {
    let defaults: UserDefaults
    init(_ defaults: UserDefaults = .standard) { self.defaults = defaults }
    var voice: Dictation.Choice {
        get { Dictation.Choice.selected }
        set { Dictation.Choice.selected = newValue }
    }
    var ink: Int {
        get { Paint.selectedIndex }
        set { Paint.selectedIndex = newValue }
    }
    var dock: Bool {
        get { defaults.bool(forKey: "showDock") }
        set { defaults.set(newValue, forKey: "showDock") }
    }
    /// Hours before a recording is deleted. Zero is never.
    var hours: Int {
        get {
            if defaults.object(forKey: "retentionHours") != nil {
                return max(0, defaults.integer(forKey: "retentionHours"))
            }
            // The first release stored days and left Never unwritten by default.
            if defaults.object(forKey: "retention") != nil {
                let days = defaults.integer(forKey: "retention")
                return [1, 7, 30].contains(days) ? days * 24 : 0
            }
            let previousSetup = defaults.object(forKey: "setupComplete") != nil
                || defaults.object(forKey: SetupController.checkpointKey) != nil
                || defaults.object(forKey: SetupController.agentsKey) != nil
                || defaults.bool(forKey: "hasRecorded")
            return previousSetup ? 0 : 24
        }
        set { defaults.set(newValue, forKey: "retentionHours") }
    }
    /// Save the first-launch decision before setup writes any progress markers.
    func initializeRetention() {
        if defaults.object(forKey: "retentionHours") == nil { defaults.set(hours, forKey: "retentionHours") }
    }
    var subtitles: Bool {
        get { defaults.object(forKey: Library.subtitlesKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Library.subtitlesKey) }
    }
    /// Clashes someone has seen and chosen to live with, one entry for each app and set of keys.
    var acceptedClashes: [String] {
        get { defaults.stringArray(forKey: "acceptedClashes") ?? [] }
        set { defaults.set(newValue, forKey: "acceptedClashes") }
    }
    var fps: Int {
        get {
            let n = defaults.integer(forKey: "fps")
            return [15, 60].contains(n) ? n : 30
        }
        set { defaults.set(newValue, forKey: "fps") }
    }
    var height: Int {
        get { defaults.integer(forKey: "height") == 1080 ? 1080 : 720 }
        set { defaults.set(newValue, forKey: "height") }
    }
    /// Paste where the cursor is when a recording ends. The paste is copied either way.
    var autoPaste: Bool {
        get { defaults.object(forKey: Self.autoPasteKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Self.autoPasteKey) }
    }
    static let autoPasteKey = "autoPaste"
    var microphone: String? {
        get { defaults.string(forKey: "microphone") }
        set { defaults.set(newValue, forKey: "microphone") }
    }
    var shortcut: Shortcut {
        get {
            let data = defaults.dictionary(forKey: "chord")
            return Shortcut(flags: .init(rawValue: data?["flags"] as? UInt64 ?? 0), key: data?["key"] as? UInt16)
                ?? .standard
        }
        set {
            var data: [String: Any] = ["flags": newValue.flags.rawValue, "label": letter]
            data["key"] = newValue.key
            defaults.set(data, forKey: "chord")
        }
    }
    var letter = ""
    var labels: [String] {
        var keys = Self.labels(shortcut.flags)
        if shortcut.key != nil { keys.append(defaults.dictionary(forKey: "chord")?["label"] as? String ?? "") }
        return keys
    }
    nonisolated static let modifierKeys: [(flag: CGEventFlags, code: UInt16, label: String)] = [
        (.maskSecondaryFn, 63, "function"), (.maskControl, 59, "control"), (.maskAlternate, 58, "option"),
        (.maskShift, 56, "shift"), (.maskCommand, 55, "command"),
    ]
    static func labels(_ flags: CGEventFlags) -> [String] {
        modifierKeys.compactMap { flags.contains($0.flag) ? $0.label : nil }
    }
}

extension Preferences {
    var capture: Capture.Settings {
        .init(
            resolution: .init(rawValue: height) ?? .hd, rate: .init(rawValue: Int32(fps)) ?? .normal,
            microphone: microphone)
    }
}
