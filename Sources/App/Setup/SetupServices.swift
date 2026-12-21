import AgentSetup
import AVFoundation
import AppKit
import Coast
import Recording
import ServiceManagement
import Shortcut
import Speech
import Transcription

@MainActor protocol SetupServices: AnyObject {
    var menuWindow: NSWindow? { get }
    var wispr: Bool { get }
    var microphone: AVAuthorizationStatus { get }
    var screen: Bool { get }
    var keys: Bool { get }
    func request(_ stage: Stage) async throws
    func choose(wispr: Bool)
    func agents() async -> Set<Int>
    func connect(_ index: Int) async throws
    func login() async throws
    func recording() throws -> URL
    func start(
        _ event: @escaping (ShortcutEvent, UInt64) -> ShortcutEvent?,
        pointer: @escaping (CGPoint) -> Void, report: @escaping (String) -> Void) async throws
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
    func request(_ stage: Stage) async throws {
        let pane: String
        switch stage {
        case .mic:
            _ = await AVCaptureDevice.requestAccess(for: .audio)
            return
        case .refused: pane = "Microphone"
        case .screen:
            if await Task.detached(operation: { CGRequestScreenCaptureAccess() }).value { return }
            pane = "ScreenCapture"
        case .keys:
            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": false] as CFDictionary)
            pane = "Accessibility"
        case .reopen:
            let config = NSWorkspace.OpenConfiguration()
            config.createsNewApplicationInstance = true
            UserDefaults.standard.set(true, forKey: "resumeScreenSetup")
            _ = try await NSWorkspace.shared.openApplication(
                at: Bundle.main.bundleURL, configuration: config)
            NSApp.terminate(nil)
            return
        default: return
        }
        guard
            NSWorkspace.shared.open(
                URL(
                    string: "x-apple.systempreferences:com.apple.preference.security?Privacy_"
                        + pane)!)
        else { throw CocoaError(.fileNoSuchFile) }
    }
    func choose(wispr: Bool) { Dictation.Choice.selected = wispr ? .wispr : .apple }
    let connections = AgentConnections()
    func agents() async -> Set<Int> {
        await connections.state().installed
    }
    func connect(_ index: Int) async throws {
        try await connections.set(index, connected: true)
    }
    func login() async throws {
        try await Task.detached {
            if SMAppService.mainApp.status != .enabled { try SMAppService.mainApp.register() }
            if SMAppService.mainApp.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
            }
            guard SMAppService.mainApp.status == .enabled else {
                throw CocoaError(.fileWriteNoPermission)
            }
        }.value
    }
    func start(
        _ event: @escaping (ShortcutEvent, UInt64) -> ShortcutEvent?,
        pointer: @escaping (CGPoint) -> Void, report: @escaping (String) -> Void
    ) async throws {
        if Dictation.Choice.selected == .apple
            && SFSpeechRecognizer.authorizationStatus() == .notDetermined
        {
            await withCheckedContinuation { done in
                SFSpeechRecognizer.requestAuthorization { @Sendable _ in done.resume() }
            }
        }
        try await coordinator.prepare()
        let monitor = ShortcutMonitor { [weak coordinator] e, t in
            DispatchQueue.main.async {
                guard let coordinator else { return }
                if e == .down && coordinator.phase == .finishing {
                    coordinator.shortcut.interrupt()
                    return
                }
                guard let routed = event(e, t) else { return }
                coordinator.handle(routed, at: t)
                if routed == .cancel && e != .cancel { coordinator.shortcut.interrupt() }
            }
        }
        monitor.onInput = { [original] input in
            original.onInput?(input)
            if input.type == .leftMouseDragged || input.type == .mouseMoved {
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
        if coordinator.phase.live { coordinator.handle(.cancel) }
        coordinator.shortcut.suspend()
        let deadline = ContinuousClock.now + .seconds(5)
        while coordinator.phase == .finishing && ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(40))
        }
        stop()
    }
    func stop() {
        if coordinator.shortcut !== original {
            if coordinator.phase.live { coordinator.handle(.cancel) }
            coordinator.shortcut.stop()
            coordinator.shortcut = original
        }
        coordinator.report = nil
    }
    func recording() throws -> URL {
        guard
            let line = coordinator.clipboard.string(forType: .string)?.split(separator: "\n").last,
            line.hasPrefix("~/Movies/CanYouSeeMyScreen/"),
            let name = line.split(separator: "/").last,
            name != ".."
        else { throw CocoaError(.fileReadUnknown) }
        return coordinator.root.appending(path: String(name))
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
            let cli = Bundle.main.bundleURL.appending(path: "Contents/Helpers/cysms")
            try AgentSetup.connect([agent], cli: cli)
        } else {
            try AgentSetup.disconnect([agent])
        }
    }
}
