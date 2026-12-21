import AppKit
import AVFoundation
import Speech
import Shortcut

enum Permissions {
    static func status() -> String {
        func label(_ state: Int) -> String {
            switch state {
            case 0: "not requested"
            case 3: "granted"
            default: "denied or restricted"
            }
        }
        return """
        Accessibility: \(AXIsProcessTrusted() ? "granted" : "missing")
        Screen & System Audio Recording: \(CGPreflightScreenCaptureAccess() ? "granted" : "missing")
        Microphone: \(label(AVCaptureDevice.authorizationStatus(for: .audio).rawValue))
        Speech Recognition: \(label(SFSpeechRecognizer.authorizationStatus().rawValue))
        """
    }

    @MainActor static func request() async {
        if !AXIsProcessTrusted() {
            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        }
        if !CGPreflightScreenCaptureAccess() { _ = CGRequestScreenCaptureAccess() }
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            _ = await AVCaptureDevice.requestAccess(for: .audio)
        }
        if SFSpeechRecognizer.authorizationStatus() == .notDetermined {
            await withCheckedContinuation { done in
                SFSpeechRecognizer.requestAuthorization { @Sendable _ in done.resume() }
            }
        }
    }
}

@MainActor final class Delegate: NSObject, NSApplicationDelegate {
    let coordinator = Coordinator()
    private var setup: SetupController?
    private var timing: SetupTiming?
    private var preparing = false
    private var installed = false
    private let demo = CommandLine.arguments.contains("--demo")
    func applicationDidFinishLaunching(_ notification: Notification) {
        if !demo && (!UserDefaults.standard.bool(forKey: "setupComplete") || CommandLine.arguments.contains("--setup")) {
            preparing = true
            setup = SetupController(MacSetup(coordinator)) { [weak self] in
                self?.setup = nil
                self?.preparing = false
                self?.refresh()
            }
            setup?.show(measuring: CommandLine.arguments.contains("--measure-setup"))
            if CommandLine.arguments.contains("--measure-setup") {
                print("setup ordered", CACurrentMediaTime())
                if CommandLine.arguments.contains("--pace") { timing = SetupTiming(setup!) }
                else { NSApp.terminate(nil) }
                return
            }
        }
        coordinator.mount()
        if demo {
            Task { await runDemo() }
            return
        }
        NotificationCenter.default.addObserver(self, selector: #selector(displaysChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(refresh),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        if setup != nil { return }
        preparing = true
        Task {
            await Permissions.request()
            preparing = false
            refresh()
        }
    }

    @objc private func displaysChanged() {
        coordinator.shortcut.interrupt()
        coordinator.indicator.mount()
        installed = false
        Task {
            while coordinator.phase.live || coordinator.phase == .finishing || preparing {
                try? await Task.sleep(for: .milliseconds(100))
            }
            refresh()
        }
    }

    @objc private func refresh() {
        guard !demo, !installed, !preparing, AXIsProcessTrusted(), CGPreflightScreenCaptureAccess(),
              AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else { return }
        preparing = true
        Task {
            defer { preparing = false }
            do {
                try await coordinator.prepare()
                installed = coordinator.shortcut.start()
                if !installed { coordinator.show(CocoaError(.fileReadNoPermission)) }
            } catch { coordinator.show(error) }
        }
    }

    private func runDemo() async {
        let ui = coordinator.indicator
        ui.demo = true
        print("accessory=\(NSApp.activationPolicy() == .accessory)")
        try? await Task.sleep(for: .milliseconds(400))
        let start = CACurrentMediaTime()
        ui.monitorPresentation { kind, time in
            guard time > start else { return }
            print(kind, String(format: "%.1f", (time - start) * 1000))
        }
        ui.show(.recording)
        try? await Task.sleep(for: .seconds(2))
        print("locked")
        ui.show(.locked)
        try? await Task.sleep(for: .seconds(1))
        print("copied")
        ui.show(.copied)
        try? await Task.sleep(for: .seconds(1.5))
        print("idle")
        ui.show(.idle)
        try? await Task.sleep(for: .milliseconds(500))
        NSApp.terminate(nil)
    }
}

if CommandLine.arguments.contains("--status") {
    print(Permissions.status())
    exit(0)
}
let app = NSApplication.shared
do {
    if try SetupView.gallery(CommandLine.arguments) { exit(0) }
} catch {
    FileHandle.standardError.write(Data("Could not render setup. Use --setup-states or --setup-state NAME --png PATH.\n".utf8))
    exit(1)
}
app.setActivationPolicy(.accessory)
let delegate = Delegate()
app.delegate = delegate
app.run()
