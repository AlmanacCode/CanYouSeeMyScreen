import AVFoundation
import AppKit
import Capture
import Coast
import Motion
import Recording
import ServiceManagement
import Shortcut
import Transcription

@MainActor final class AppWindows: NSObject, NSWindowDelegate {
    let coordinator: Coordinator
    let prefs: Preferences
    let archive = Archive()
    let retention = Retention()
    lazy var services = MacSetup(coordinator)
    lazy var view = Desk(frame: CGRect(x: 0, y: 0, width: 876, height: 518))
    lazy var window = NSWindow(
        contentRect: view.bounds, styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
        backing: .buffered, defer: false)
    lazy var tray = Tray(owner: self)
    var readTask: Task<Void, Never>?
    var captureTask: Task<Void, Never>?
    var clips = [Clip]()
    var devices = [(String, String)]()
    var installed = Set<Int>()
    var connected = Set<Int>()
    var changing = Set<Int>()
    var connectionErrors = [Int: String]()

    func refreshAgents() async {
        (installed, connected) = await services.connections.state()
        view.needsDisplay = true
    }

    func toggleAgent(_ index: Int) {
        guard !fixture, changing.insert(index).inserted else { return }
        let enable = !connected.contains(index)
        connectionErrors[index] = nil
        view.notice = ""
        Task {
            do {
                try await services.connections.set(index, connected: enable)
            } catch {
                connectionErrors[index] = error.localizedDescription
                if view.page == .connections { view.notice = error.localizedDescription }
            }
            await refreshAgents()
            changing.remove(index)
            view.needsDisplay = true
        }
    }
    var login = false, wispr = false
    var permission: Stage?
    var global: Any?, local: Any?
    var logo: NSImage?
    var fixture = false
    init(_ coordinator: Coordinator, prefs: Preferences = Preferences()) {
        self.prefs = prefs
        self.coordinator = coordinator
        super.init()
        view.owner = self
        retention.onChange = { [weak self] moved in self?.updateReservations(moved) }
    }
    func install() {
        let ui = coordinator.indicator
        ui.onMenu = { [weak self] in self?.tray.toggle() }
        ui.onMode = { [weak self] mode in
            guard let self else { return }
            if mode != .idle { tray.hide() }
            if mode == .copied { refresh() }
        }
        NSApp.setActivationPolicy(prefs.dock ? .regular : .accessory)
        replaceShortcut(prefs.shortcut, start: false)
        global = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.outside()
        }
        local = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .keyDown, .keyUp, .flagsChanged]) {
            [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown && event.modifierFlags.contains(.command)
                && event.charactersIgnoringModifiers == "q" && !view.binding
            {
                NSApp.terminate(nil)
                return nil
            }
            if event.window === tray.panel {
                if event.type == .keyDown && event.keyCode == 53 {
                    tray.close()
                    return nil
                }
                if tray.content.handleKey(event) { return nil }
            } else if event.window === window && !view.binding && view.handleKey(event) {
                return nil
            }
            if event.type == .leftMouseDown {
                if event.window !== tray.panel && event.window !== ui.menuWindow { outside() }
            } else if view.binding {
                if event.type == .keyDown
                    && event.modifierFlags.intersection([.command, .control, .option]).isEmpty
                {
                    if event.keyCode == 48, let cancel = view.targets.firstIndex(where: { $0.label == "Cancel" }) {
                        view.focus(cancel)
                        return nil
                    }
                    if [36, 49, 76].contains(event.keyCode), let index = view.focused,
                        view.targets.indices.contains(index), view.targets[index].label == "Cancel"
                    {
                        view.cancelBinding()
                        return nil
                    }
                }
                view.capture(event)
                return nil
            } else if event.type == .keyDown && event.keyCode == 53 {
                view.dismiss()
                return nil
            } else if event.type == .keyDown && event.modifierFlags.contains(.command)
                && event.charactersIgnoringModifiers == "w"
            {
                window.close()
                return nil
            }
            return event
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(activated), name: NSApplication.didBecomeActiveNotification, object: nil)
        for name in [AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(activated), name: name, object: nil)
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(recheck), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        Task { await Canvas.preload((0..<8).map { "agents" + String($0) }) }
        permission = checkPermission()
        if let issue = permission {
            if services.keys { coordinator.shortcut.start() }
            tray.repair(issue)
        }
        activated()
    }
    func outside() {
        let screen = NSScreen.pointer
        if NotchGeometry(screen).cutout?.contains(NSEvent.mouseLocation) == true {
            tray.toggle()
        } else {
            tray.close()
        }
    }
    @objc func recheck() {
        let previous = permission
        permission = checkPermission()
        if previous != nil, permission == nil, tray.content.issue != nil { tray.close() }
        view.needsDisplay = true
    }
    @objc func activated() {
        view.checkShortcut()
        permission = checkPermission()
        refresh()
        Task {
            await refreshAgents()
            let result = await Task.detached {
                let devices = AVCaptureDevice.DiscoverySession(
                    deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified
                ).devices
                return (
                    devices.map { ($0.uniqueID, $0.localizedName) }, SMAppService.mainApp.status == .enabled,
                    WisprFlow.installed
                )
            }.value
            (devices, login, wispr) = result
            applyCapture()
            view.needsDisplay = true
        }
    }
    func replaceShortcut(_ chord: Shortcut, start: Bool) {
        let old = coordinator.shortcut
        let next = ShortcutMonitor(shortcut: chord) { [weak self] event, time in
            DispatchQueue.main.async {
                guard let self else { return }
                if event == .down || event == .warm, let issue = self.permission {
                    if event == .down { self.tray.repair(issue) }
                    return
                }
                self.coordinator.handle(event, at: time)
            }
        }
        next.onInput = old.onInput
        if start && services.keys && !next.start() {
            view.notice = "Couldn’t change the shortcut. Allow Accessibility in System Settings."
            old.resume()
            return
        }
        old.stop()
        coordinator.shortcut = next
        if start {
            prefs.shortcut = chord
            if !services.keys { view.notice = "Shortcut saved. Allow Accessibility in System Settings to use it." }
            view.checkShortcut()
        }
    }
    func checkPermission() -> Stage? {
        if !services.screen { return .screen }
        if services.microphone != .authorized { return .refused }
        if !services.keys { return .keys }
        return nil
    }
    func applyCapture() {
        captureTask?.cancel()
        var settings = prefs.capture
        if let id = prefs.microphone, !devices.contains(where: { $0.0 == id }) {
            settings = .init(resolution: settings.resolution, rate: settings.rate)
        }
        captureTask = Task {
            do {
                try await Self.update(settings, recorder: coordinator.recorder) { self.coordinator.phase }
            } catch is CancellationError { return } catch {
                view.notice = "Couldn’t change recording settings. Reconnect your microphone and try again."
            }
        }
    }
    // Publication reads recorder.settings after stop. Hold edits through that read.
    static func update(_ value: Capture.Settings, recorder: Recorder, phase: () -> Phase) async throws {
        while phase().live || phase() == .finishing { try await Task.sleep(for: .milliseconds(25)) }
        try Task.checkCancellation()
        try await recorder.apply(value)
    }
    func refresh() {
        guard !fixture else { return }
        readTask?.cancel()
        readTask = Task {
            do {
                let result = try await archive.list()
                try Task.checkCancellation()
                let changed = clips.isEmpty != result.clips.isEmpty
                clips = result.clips
                if changed && tray.target == 1 { tray.position() }
                view.failed.removeAll()
                if result.failed > 0 {
                    view.notice = "Some recordings couldn’t be read. Check their folders in Finder."
                }
                view.reload()
                tray.content.needsDisplay = true
                _ = try await retention.expire(clips, days: prefs.days, in: archive) {
                    var protected = self.view.chosen
                    if let detail = self.view.detail { protected.insert(detail.url) }
                    protected.formUnion(self.view.confirmation.map(\.url))
                    return protected
                }
            } catch is CancellationError {
                return
            } catch let failure as Retention.Failure {
                view.notice = failure.localizedDescription
            } catch {
                view.notice = "Couldn’t update Recordings. Check the folder in Finder."
            }
        }
    }
    func available(_ clip: Clip) -> Bool {
        !retention.moving.contains(clip.url) && clips.contains {
            $0.url == clip.url && $0.date == clip.date && $0.identity == clip.identity
        }
    }
    private func updateReservations(_ moved: [Clip]) {
        if !moved.isEmpty {
            let removed = Dictionary(uniqueKeysWithValues: moved.map { ($0.url, $0) })
            clips.removeAll { clip in
                guard let original = removed[clip.url] else { return false }
                return original.identity == clip.identity
            }
            if clips.isEmpty && tray.target == 1 { tray.position() }
            view.reload()
        }
        view.focused = nil
        tray.content.focused = nil
        view.needsDisplay = true
        tray.content.needsDisplay = true
    }
    func remove(_ items: [Clip]) {
        let batch = retention.reserve(items)
        guard !batch.isEmpty else { return }
        Task {
            do {
                _ = try await retention.moveReserved(batch, in: archive)
            } catch {
                view.notice = error.localizedDescription
            }
        }
    }
    func open(_ page: Desk.Page) {
        tray.close()
        if window.contentView !== view {
            window.isReleasedWhenClosed = false
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            window.appearance = NSAppearance(named: .darkAqua)
            window.contentView = view
            window.delegate = self
            window.center()
        }
        view.navigate(page)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        refresh()
    }
    func windowWillClose(_ notification: Notification) {
        view.dismiss()
        view.stopMotion()
    }
    func windowDidResignKey(_ notification: Notification) { view.cancelBinding() }
    func copy(_ clip: Clip) {
        guard available(clip) else { return }
        do {
            try RecordingPaste(.general).publish(Library.paste(clip.text, folder: clip.url), wispr: false)
            if tray.panel.isVisible {
                tray.close()
                coordinator.indicator.show(.copied)
                Task {
                    try await Task.sleep(for: .seconds(1))
                    if coordinator.indicator.showingCopy { coordinator.indicator.show(.idle) }
                }
            } else {
                view.notice = "Copied"
            }
        } catch {
            open(.library)
            view.notice = "Couldn’t copy. Try Copy again."
        }
    }
}
