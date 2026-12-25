import AppKit
import AVFoundation
import OSLog
import Speech
import Shortcut
import Recording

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
    private lazy var windows = AppWindows(coordinator)
    private var setup: SetupController?
    private var timing: SetupTiming?
    private var preparing = false
    private var installed = false
    private let demo = CommandLine.arguments.contains("--demo")
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard coordinator.needsDrain else { return .terminateNow }
        Task {
            await coordinator.terminate()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let path = CommandLine.arguments.firstIndex(of: "--check-windows"), CommandLine.arguments.indices.contains(path + 1) {
            Task { await windows.runCheck(URL(fileURLWithPath: CommandLine.arguments[path + 1])) }
            return
        }
        if !demo {
            Task {
                do { try await windows.archive.eraseLeftovers() }
                catch { Logger(subsystem: "dev.almanac.cysms", category: "library").error("Erasing deleted recordings: \(error.localizedDescription, privacy: .public)") }
            }
            Task {
                do {
                    let recovered = try await Library.recover()
                    if !recovered.isEmpty {
                        coordinator.recovered(recovered.count)
                    }
                } catch { coordinator.show(error) }
            }
        }
        if !demo && (!UserDefaults.standard.bool(forKey: "setupComplete") || CommandLine.arguments.contains("--setup")) {
            preparing = true
            setup = SetupController(MacSetup(coordinator)) { [weak self] in
                self?.setup = nil
                self?.windows.install()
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
        windows.install()
        if windows.permission != nil { return }
        preparing = true
        Task {
            await Permissions.request()
            preparing = false
            refresh()
        }
    }

    /// The notification also fires when nothing about the displays changed, such as a window opening.
    private var displays = Delegate.arrangement()

    private static func arrangement() -> [CGDirectDisplayID: [CGFloat]] {
        Dictionary(uniqueKeysWithValues: NSScreen.screens.map { screen in
            (screen.id, [screen.frame.minX, screen.frame.minY, screen.frame.width, screen.frame.height,
                         screen.backingScaleFactor])
        })
    }

    @objc private func displaysChanged() {
        let current = Delegate.arrangement()
        guard current != displays else { return }
        displays = current
        coordinator.shortcut.interrupt("The display setup changed.")
        coordinator.indicator.mount()
        installed = false
        Task {
            while coordinator.phase.live || coordinator.phase == .finishing || preparing {
                do { try await Task.sleep(for: .milliseconds(100)) }
                catch { return }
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
    if try AppWindows.gallery(CommandLine.arguments) { exit(0) }
    if try SetupView.gallery(CommandLine.arguments) { exit(0) }
} catch {
    let message = CommandLine.arguments.contains("--app-gallery")
        ? "Could not render app windows. Check the gallery folder and try again."
        : "Could not render setup. Use --setup-states or --setup-state NAME --png PATH."
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}
app.setActivationPolicy(.accessory)
// Both builds receive the same global keys and share one Wispr session.
// Acquire before recovery, onboarding or any shortcut listener can start.
@MainActor func claimRecorder() throws {
    let directory = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                 appropriateFor: nil, create: true)
        .appending(path: "CanYouSeeMyScreen", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let fd = open(directory.appending(path: "recorder.lock").path, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, 0o600)
    guard fd >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
    // The process holds this descriptor until exit, including while saving its last recording.
    guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
        if errno == EWOULDBLOCK { exit(0) }
        throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
    }
    // An older build may have started without a lock.
    let release = "dev.almanac.cysms"
    let other = Bundle.main.bundleIdentifier == release ? release + ".dev" : release
    if let running = NSRunningApplication.runningApplications(withBundleIdentifier: other)
        .first(where: { !$0.isTerminated && $0.isFinishedLaunching }) {
        let alert = NSAlert()
        alert.messageText = "\(running.localizedName ?? "Another build") is already running."
        alert.informativeText = "Finish any recording and quit that app before starting this one."
        alert.runModal()
        exit(0)
    }
}
if CommandLine.arguments.allSatisfy({ !["--check-windows", "--demo", "--measure-setup"].contains($0) }) {
    do { try claimRecorder() } catch {
        let alert = NSAlert(error: error)
        alert.messageText = "Couldn’t reserve the recording shortcut."
        alert.runModal()
        exit(1)
    }
}
let delegate = Delegate()
app.delegate = delegate
app.run()
