import AppKit
import Shortcut
import Transcription

extension Desk {
    func checkShortcut() {
        shortcutRead?.cancel()
        guard !owner.fixture, page == .general, WisprFlow.installed else {
            shortcutNote = ""
            return
        }
        shortcutNote = ""
        let chord = owner.prefs.shortcut
        let modifiers = Set(Preferences.modifierKeys.compactMap { chord.flags.contains($0.flag) ? $0.code : nil })
        var keys = modifiers
        if let key = chord.key { keys.insert(key) }
        shortcutRead = Task {
            do {
                let bindings = try await Task.detached { try WisprFlow.bindings() }.value
                guard !Task.isCancelled else { return }
                if let match = bindings.first(where: { $0.active && $0.keys == keys }) {
                    let action =
                        [
                            "popo": "hands-free dictation", "dismiss": "dismissing dictation",
                            "lens": "opening Lens", "ptt": "dictation",
                        ][match.action] ?? "a Wispr Flow shortcut"
                    shortcutNote =
                        "Wispr Flow uses these keys for " + action + ". Choose another shortcut."
                } else if !bindings.contains(where: { $0.keys == keys }),
                    !(chord.flags == Shortcut.standard.flags && chord.key == nil),
                    bindings.contains(where: {
                        $0.active && !$0.keys.isEmpty && $0.keys.isSubset(of: modifiers) && $0.keys != keys
                    })
                {
                    shortcutNote = "Wispr Flow starts on part of this shortcut. Recording can use that dictation."
                } else {
                    shortcutNote = ""
                }
            } catch {
                if !Task.isCancelled {
                    shortcutNote = "Couldn’t check Wispr Flow shortcuts. Check them in Wispr Flow."
                }
            }
        }
    }
}
