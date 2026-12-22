import AgentSetup
import AVFoundation
import AppKit
import Coast
import Recording
import ServiceManagement
import Shortcut
import Speech
import Transcription

/// macOS wants the person to approve opening at login. System Settings is already opening.
struct LoginNeedsApproval: Error {}

@MainActor protocol SetupServices: AnyObject {
    var menuWindow: NSWindow? { get }
    var wispr: Bool { get }
    var microphone: AVAuthorizationStatus { get }
    var screen: Bool { get }
    /// Whether a new copy of the app would be allowed to record the screen.
    func screenAfterReopening() async -> Bool?
    var keys: Bool { get }
    func request(_ stage: Stage) async throws
    func choose(wispr: Bool) async
    func agents() async -> Set<Int>
    func connect(_ index: Int) async throws
    func login() async throws
    func opensAtLogin() async -> Bool
    func start(
        _ accepts: @escaping (ShortcutEvent) -> Bool,
        pointer: @escaping (CGPoint) -> Void, report: @escaping (TakeReport) -> Void) async throws
    func listen(_ active: Bool)
    func stop()
    func finishBeforeQuit() async
}

@MainActor final class MacSetup: SetupServices {
    let coordinator: Coordinator
    let original: ShortcutMonitor
    init(_ coordinator: Coordinator) {
        self.coordinator = coordinator
        original = coordinator.shortcut
    }
    var menuWindow: NSWindow? {
        coordinator.indicator.follow()
        return coordinator.indicator.menuWindow
    }
    var wispr: Bool { WisprFlow.installed }
    var microphone: AVAuthorizationStatus { AVCaptureDevice.authorizationStatus(for: .audio) }
    var screen: Bool { CGPreflightScreenCaptureAccess() }
    var keys: Bool { AXIsProcessTrusted() }
    func screenAfterReopening() async -> Bool? { await ScreenProbe.fresh() }
    func request(_ stage: Stage) async throws {
        guard let permission = stage.permission else { return }
        switch stage {
        case .mic:
            if microphone == .notDetermined {
                _ = await AVCaptureDevice.requestAccess(for: .audio)
                return
            }
            if microphone == .authorized { return }
        case .screen:
            if screen { return }
            // Open the pane directly. On a fresh install the guide's draggable
            // app icon lets the person add a missing row without a second prompt.
        case .keys:
            if keys { return }
            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        case .reopen:
            try SetupSettings.restart()
            return
        case .refused: if microphone == .authorized { return }
        default: return
        }
        try await SetupSettings.open(permission)
    }
    func choose(wispr: Bool) async {
        Dictation.Choice.selected = wispr ? .wispr : .apple
        if SFSpeechRecognizer.authorizationStatus() == .notDetermined {
            await withCheckedContinuation { done in
                SFSpeechRecognizer.requestAuthorization { @Sendable _ in done.resume() }
            }
        }
    }
    let connections = AgentConnections()
    func agents() async -> Set<Int> {
        await connections.state().installed
    }
    func connect(_ index: Int) async throws {
        try await connections.set(index, connected: true)
    }
    func opensAtLogin() async -> Bool {
        await Task.detached { SMAppService.mainApp.status == .enabled }.value
    }
    func login() async throws {
        try await Task.detached {
            if SMAppService.mainApp.status != .enabled {
                do { try SMAppService.mainApp.register() } catch {
                    // Registering again also fails when the person switched it off earlier.
                    guard SMAppService.mainApp.status == .requiresApproval else { throw error }
                }
            }
            if SMAppService.mainApp.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
                throw LoginNeedsApproval()
            }
            guard SMAppService.mainApp.status == .enabled else {
                throw CocoaError(.fileWriteNoPermission)
            }
        }.value
    }
    func start(
        _ accepts: @escaping (ShortcutEvent) -> Bool,
        pointer: @escaping (CGPoint) -> Void, report: @escaping (TakeReport) -> Void
    ) async throws {
        try await coordinator.prepare()
        let monitor = ShortcutMonitor { [weak coordinator] e, t in
            DispatchQueue.main.async {
                guard let coordinator, accepts(e) else { return }
                coordinator.handle(e, at: t)
            }
        }
        var lastLocation: CGPoint?
        monitor.onInput = { [original] input in
            original.onInput?(input)
            if input.type == .mouseMoved, input.location != lastLocation {
                lastLocation = input.location
                DispatchQueue.main.async {
                    pointer(Coast.screenPoint(input.location))
                }
            }
        }
        coordinator.shortcut = monitor
        coordinator.report = report
        guard monitor.start() else {
            stop()
            throw CocoaError(.fileReadNoPermission)
        }
    }
    func listen(_ active: Bool) {
        guard coordinator.shortcut !== original else { return }
        if active { coordinator.shortcut.resume() } else { coordinator.shortcut.suspend() }
    }
    func finishBeforeQuit() async {
        coordinator.interrupt("The app quit during recording.")
        coordinator.shortcut.suspend()
        let deadline = ContinuousClock.now + .seconds(5)
        while coordinator.phase == .finishing && ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(40))
        }
        stop()
    }
    func stop() {
        if coordinator.shortcut !== original {
            coordinator.interrupt("Setup closed during recording.")
            coordinator.shortcut.stop()
            coordinator.shortcut = original
        }
        coordinator.report = nil
    }
}

// Serialize edits because agents can share the same CLI and skill directory.
actor AgentConnections {
    func state() -> (installed: Set<Int>, connected: Set<Int>) {
        (Set(AgentSetup.present().map(\.rawValue)), Set(AgentSetup.connected().map(\.rawValue)))
    }

    func set(_ index: Int, connected: Bool) throws {
        guard let agent = Agent(rawValue: index) else { throw CocoaError(.fileNoSuchFile) }
        if connected {
            let cli = Bundle.main.bundleURL.appending(path: "Contents/Helpers/see")
            try AgentSetup.connect([agent], cli: cli)
        } else {
            try AgentSetup.disconnect([agent])
        }
    }
}
