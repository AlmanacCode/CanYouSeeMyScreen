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
        case .shortcut: "keyboard"
        }
    }

    var confirmation: String {
        switch self {
        case .microphone: "Microphone on"
        case .screen: "Screen recording allowed"
        case .direct: "Direct recording allowed"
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
        var stage =
            allCases.first { $0.stage.index < saved.index && !granted.contains($0) }?.stage
            ?? saved.checkpoint
        // Allowing screen recording can be what closed the app, so that step is already done.
        while let permission = stage.permission, granted.contains(permission) {
            stage = Stage.steps[stage.index + 1][0]
        }
        return stage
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

    static let guidance = "Switch on Can You See My Screen."
    /// Asking macOS normally adds the app to the list, but we can only see its row once
    /// Accessibility is on. So dragging is the fallback, never the instruction.
    func detail(_ progress: String, found: Bool) -> String {
        found || self == .microphone ? progress : progress + ". Not in the list? Drag this icon in."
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

    func heading(allowed: Set<SetupPermission>) -> String {
        guard let previous = SetupPermission.allCases.first(where: { $0.stage.index + 1 == index }),
            allowed.contains(previous)
        else { return section }
        return "✓ " + previous.confirmation + "    ·    " + section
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
