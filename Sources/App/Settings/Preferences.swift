import AppKit
import Capture
import Coast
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
    var days: Int {
        get {
            let n = defaults.integer(forKey: "retention")
            return [1, 7, 30].contains(n) ? n : 0
        }
        set { defaults.set(newValue, forKey: "retention") }
    }
    var fps: Int {
        get {
            let n = defaults.integer(forKey: "fps")
            return [15, 60].contains(n) ? n : 30
        }
        set { defaults.set(newValue, forKey: "fps") }
    }
    var height: Int {
        get { defaults.integer(forKey: "height") == 720 ? 720 : 1080 }
        set { defaults.set(newValue, forKey: "height") }
    }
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
    static let modifierKeys: [(flag: CGEventFlags, code: UInt16, label: String)] = [
        (.maskSecondaryFn, 63, "fn"), (.maskControl, 59, "control"), (.maskAlternate, 58, "option"),
        (.maskShift, 56, "shift"), (.maskCommand, 55, "command"),
    ]
    static func labels(_ flags: CGEventFlags) -> [String] {
        modifierKeys.compactMap { flags.contains($0.flag) ? $0.label : nil }
    }
}

extension Preferences {
    var capture: Capture.Settings {
        .init(
            resolution: .init(rawValue: height) ?? .fullHD, rate: .init(rawValue: Int32(fps)) ?? .normal,
            microphone: microphone)
    }
}
