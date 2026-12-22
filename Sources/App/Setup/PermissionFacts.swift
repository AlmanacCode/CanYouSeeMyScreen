import AVFoundation
import AppKit
import ScreenCaptureKit

enum SetupPermission: String, CaseIterable {
    case microphone = "Microphone"
    case screen = "Screen & System Audio Recording"
    case direct = "Let it record directly"
    case shortcut = "Accessibility"

    var symbol: String {
        switch self {
        case .microphone: "mic.fill"
        case .screen: "display"
        case .direct: "record.circle"
        case .shortcut: "keyboard.fill"
        }
    }

    var confirmation: String {
        switch self {
        case .microphone: "Microphone on"
        case .screen: "Screen recording allowed"
        case .direct: "Screen capture checked"
        case .shortcut: "Shortcut enabled"
        }
    }

    var stage: Stage {
        switch self {
        case .microphone: .mic
        case .screen: .screen
        case .direct: .direct
        case .shortcut: .keys
        }
    }
    var anchor: String {
        switch self {
        case .microphone: "Microphone"
        case .screen, .direct: "ScreenCapture"
        case .shortcut: "Accessibility"
        }
    }

    static func resume(_ saved: Stage, granted: Set<Self>) -> Stage {
        // A relaunch can be the first time we see a grant. Show its confirmation.
        allCases.first { $0.stage.index < saved.index && !granted.contains($0) }?.stage
            ?? saved.checkpoint
    }

    func decision(live: Bool, fresh: Bool?, refused: Bool, requested: Bool) -> PermissionDecision {
        if self == .screen {
            if live && fresh != false { return requested ? .advance : .allowed }
            if fresh == true { return .restart }

        } else if live {
            return requested ? .advance : .allowed
        }
        return self == .microphone && refused ? .refused : .ask
    }

    static let guidance = "Can You See My Screen"
    func detail(found: Bool) -> String {
        if found || self == .microphone { return "Turn on the switch next to the app." }
        return "Turn on the switch. If the app is missing, drag this card into the list."
    }
}

enum PermissionDecision { case advance, allowed, restart, refused, ask }

extension Stage {
    var section: String {
        if permission != nil { return "Permissions" }
        if lesson { return "Practice" }
        switch self {
        case .voice, .apple, .agents: return "Connect your tools"
        case .login: return "Finish setup"
        default: return ""
        }
    }

    var permission: SetupPermission? {
        switch self {
        case .mic, .refused: .microphone
        case .screen, .reopen: .screen
        case .direct: .direct
        case .keys: .shortcut
        default: nil
        }
    }
    func previous(wispr: Bool, apple: Bool) -> Stage? {
        if self == .juniperHold { return .bridge }
        guard index > 0 else { return nil }
        if index == Stage.agents.index { return wispr && !apple ? .voice : .apple }
        return Stage.steps[index - 1][0]
    }
}

enum ScreenProbe {
    // Reuse the signed binary's existing, pre-AppKit status command. A fresh
    // answer may justify a relaunch but never authorizes a recording.
    static func fresh() async -> Bool? {
        await Task.detached(priority: .utility) {
            guard let url = Bundle.main.executableURL else { return nil as Bool? }
            let process = Process()
            let pipe = Pipe()
            process.executableURL = url
            process.arguments = ["--status"]
            process.standardOutput = pipe
            do { try process.run() } catch { return nil }
            for _ in 0..<40 where process.isRunning {
                try? await Task.sleep(for: .milliseconds(50))
            }
            guard !process.isRunning else {
                process.terminate()
                return nil
            }
            guard process.terminationStatus == 0,
                let data = try? pipe.fileHandleForReading.readToEnd()
            else { return nil }
            let prefix = SetupPermission.screen.rawValue + ": "
            let lines = String(decoding: data, as: UTF8.self).components(separatedBy: "\n")
            if lines.contains(prefix + "granted") { return true }
            if lines.contains(prefix + "missing") { return false }
            return nil
        }.value
    }
}
