import AppKit
import Shortcut
import Transcription

/// Another app that acts on the same keys.
struct Clash: Equatable {
    enum App: String { case wispr = "com.electron.wispr-flow", clicky = "com.humansongs.clicky" }
    let app: App
    let keys: Set<UInt16>
    /// What Wispr Flow does with them. HeyClicky does not say which keys it uses.
    var action = ""

    /// Only a shortcut the other app acts on counts. A binding it has switched off is not a clash.
    static func find(_ keys: Set<UInt16>, bindings: [WisprBinding], clickyIsOpen: Bool) -> Clash? {
        if let match = bindings.first(where: { $0.active && $0.keys == keys }) {
            return .init(app: .wispr, keys: keys, action: match.action)
        }
        return clickyIsOpen && keys == Shortcut.standard.codes ? .init(app: .clicky, keys: keys) : nil
    }

    /// Remembered when someone keeps their keys, for this app and these keys only.
    var id: String { app.rawValue + " " + keys.sorted().map(String.init).joined(separator: "+") }
    var icon: NSImage? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.rawValue).map {
            NSWorkspace.shared.icon(forFile: $0.path)
        }
    }
    func title(_ labels: [String]) -> String {
        (app == .wispr ? "Wispr Flow uses " : "HeyClicky may use ") + labels.joined(separator: " + ") + " too"
    }
    var detail: String {
        guard app == .wispr else {
            return "HeyClicky is open. If it also starts when you hold these keys, change yours here."
        }
        let effect = [
            "popo": "starts hands-free dictation", "dismiss": "dismisses dictation", "lens": "opens Lens",
            "ptt": "starts dictation",
        ][action] ?? "runs a shortcut"
        return "Holding them \(effect) in Wispr Flow as well as starting a recording."
    }
    var accepted: String {
        (app == .wispr ? "Wispr Flow uses" : "HeyClicky may use") + " these too. You kept them."
    }
}

extension Shortcut {
    var codes: Set<UInt16> {
        Set(Preferences.modifierKeys.compactMap { flags.contains($0.flag) ? $0.code : nil } + (key.map { [$0] } ?? []))
    }
}

extension AppWindows {
    /// The clash still waiting for an answer.
    var openClash: Clash? { clash.flatMap { prefs.acceptedClashes.contains($0.id) ? nil : $0 } }
    var clash: Clash? { view.clash }

    func accept(_ clash: Clash) {
        prefs.acceptedClashes.append(clash.id)
        view.needsDisplay = true
    }
}

extension Desk {
    func checkShortcut() {
        shortcutRead?.cancel()
        guard !owner.fixture else { return }
        let chord = owner.prefs.shortcut
        let clickyIsOpen = !NSRunningApplication.runningApplications(
            withBundleIdentifier: Clash.App.clicky.rawValue).isEmpty
        shortcutRead = Task {
            var bindings = [WisprBinding]()
            var note = ""
            do {
                bindings = try await Task.detached { WisprFlow.installed ? try WisprFlow.bindings() : [] }.value
                let keys = chord.codes
                let modifiers = keys.subtracting(chord.key.map { [$0] } ?? [])
                if chord.codes != Shortcut.standard.codes, !bindings.contains(where: { $0.keys == keys }),
                    bindings.contains(where: { $0.active && !$0.keys.isEmpty && $0.keys.isStrictSubset(of: modifiers) })
                {
                    note = "Wispr Flow starts on part of this shortcut. Recording can use that dictation."
                }
            } catch {
                note = "Couldn’t check Wispr Flow shortcuts. Check them in Wispr Flow."
            }
            guard !Task.isCancelled else { return }
            clash = Clash.find(chord.codes, bindings: bindings, clickyIsOpen: clickyIsOpen)
            shortcutNote = note
        }
    }
}
