import AVFoundation
import AppKit
import Capture
import Coast
import Motion
import Recording
import ServiceManagement
import Shortcut
import Wispr
import os

@MainActor final class AppWindows: NSObject, NSWindowDelegate {
    let coordinator: Coordinator
    let prefs: Preferences
    let archive: Archive
    let retention = Retention()
    let updates = Updates()
    lazy var services = MacSetup(coordinator)
    lazy var view = Desk(frame: CGRect(origin: .zero, size: Desk.size))
    lazy var window = NSWindow(
        contentRect: view.bounds, styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
        backing: .buffered, defer: false)
    lazy var tray = Tray(owner: self)
    var readTask: Task<Void, Never>?
    var captureTask: Task<Void, Never>?
    /// Keep is being written to disk, so what the last listing said about these is out of date.
    private var marking = Set<URL>()
    /// Back from an Undo and about to grow into place.
    private var returning = Set<URL>()
    /// Deletes the next recording to run out of time, even if nobody opens the window.
    private var dueTask: Task<Void, Never>?
    /// Moves the time left along while someone is looking at it.
    private var minute: Timer?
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
    var fixture = false
    /// The gallery holds the clock still.
    var pictured: Date?
    var now: Date { pictured ?? .now }
    init(_ coordinator: Coordinator, prefs: Preferences = Preferences(), archive: Archive = Archive()) {
        self.prefs = prefs
        self.archive = archive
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
            if mode == .copied { refresh() }
            // The notch is still changing when it reports this.
            if mode == .idle { Task { self.announceUpdate() } }
        }
        NSApp.setActivationPolicy(prefs.dock ? .regular : .accessory)
        replaceShortcut(prefs.shortcut, start: false)
        global = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.tray.close()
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
                    if tray.sharing != nil { tray.back() } else { tray.close() }
                    return nil
                }
                if tray.content.handleKey(event) { return nil }
            } else if event.window === window && !view.binding && view.handleKey(event) {
                return nil
            }
            if event.type == .leftMouseDown {
                if event.window !== tray.panel { tray.close() }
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
                view.escape()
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
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(woke), name: NSWorkspace.didWakeNotification, object: nil)
        Task { await Canvas.preload((0..<8).map { "agents" + String($0) }) }
        permission = checkPermission()
        if let issue = permission {
            if services.keys { coordinator.shortcut.start() }
            tray.repair(issue)
        }
        activated()
        updates.onChange = { [weak self] in
            guard let self else { return }
            tray.content.needsDisplay = true
            view.needsDisplay = true
            announceUpdate()
        }
        updates.start()
    }
    private func announceUpdate() {
        // The open menu already shows the button, and a message would close it.
        updates.announce { tray.isOpen || coordinator.announce(update: $0) }
    }
    func update() {
        tray.close()
        updates.check()
    }
    @objc func recheck() {
        let previous = permission
        permission = checkPermission()
        if previous != nil, permission == nil, tray.content.issue != nil { tray.close() }
        view.needsDisplay = true
    }
    @objc func woke() { refresh() }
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
        // Reset can replace the monitor directly, without entering shortcut capture.
        guard !start || coordinator.phase.acceptsRecording else {
            view.notice = "Wait until the recording finishes before changing the shortcut."
            return
        }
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
                clips = result.clips
                if !clips.isEmpty || result.failed > 0 { prefs.hasRecorded = true }
                for url in returning { view.glide.place("gone." + url.path, at: 1) }
                returning = []
                view.failed.removeAll()
                if result.failed > 0 {
                    view.notice = "Some recordings couldn’t be read. Check their folders in Finder."
                }
                view.reload()
                tray.content.needsDisplay = true
                defer { if !Task.isCancelled { waitForNext() } }
                _ = try await retention.expire(clips, hours: prefs.hours, in: archive) {
                    self.view.inUse.union(self.marking)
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
    private func waitForNext() {
        dueTask?.cancel()
        guard let next = clips.compactMap({ $0.due(after: prefs.hours) }).filter({ $0 > .now }).min() else { return }
        dueTask = Task {
            do { try await Task.sleep(for: .seconds(next.timeIntervalSinceNow + 1)) } catch { return }
            refresh()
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
            view.reload()
        }
        view.focused = nil
        tray.content.focused = nil
        view.needsDisplay = true
        tray.content.needsDisplay = true
    }
    private(set) var eraseTask: Task<Void, Never>?
    /// Every deletion someone asks for goes through here, so every one can be undone.
    @discardableResult func remove(_ items: [Clip], undoing earlier: (() -> Void)? = nil) -> Task<Void, Never> {
        let batch = retention.reserve(items)
        return Task {
            guard !batch.isEmpty else { return }
            // Let the tiles shrink away before the others close the gap.
            if view.moves { try? await Task.sleep(for: .milliseconds(180)) }
            let result = await retention.moveReserved(batch, in: archive)
            if let failure = result.failure { view.notice = failure.localizedDescription }
            guard !result.deleted.isEmpty else { return }
            let n = result.deleted.count
            view.present("\(n == 1 ? "Recording" : quantity(n, "recording")) deleted", "Undo", ended: { [weak self] in
                self?.erase(result.deleted)
            }) { [weak self] in
                earlier?()
                self?.undo(result.deleted)
            }
        }
    }
    private func erase(_ items: [Deleted]) {
        eraseTask = Task {
            do { try await archive.erase(items) }
            catch { view.notice = "Couldn’t free the space yet. Reopen the app to finish deleting." }
        }
    }
    @discardableResult func undo(_ deleted: [Deleted]) -> Task<Void, Never> {
        Task {
            do {
                for item in deleted {
                    returning.insert(try await archive.restore(item))
                }
            } catch {
                view.notice = "Couldn’t undo. Check the recordings folder in Finder."
            }
            refresh()
            await readTask?.value
        }
    }
    /// With `thenAfter`, the new time applies once the recordings are safely marked.
    @discardableResult func keep(_ items: [Clip], _ on: Bool, thenAfter hours: Int? = nil) -> Task<Void, Never> {
        let urls = Set(items.map(\.url))
        marking.formUnion(urls)
        for i in clips.indices where urls.contains(clips[i].url) { clips[i].kept = on }
        view.reload()
        let late = clips.filter { urls.contains($0.url) && $0.overdue(after: prefs.hours) }
        if !late.isEmpty {
            let one = late.count == 1
            view.present(
                "\(one ? "This recording is" : "These recordings are") past \(span(prefs.hours)), so "
                    + "\(one ? "it" : "they") will be deleted.", "Keep", holding: Set(late.map(\.url))
            ) { [weak self] in self?.keep(late, true) }
        }
        return Task {
            guard !fixture else { return }
            do {
                for item in items { try await archive.keep(item.url, on) }
                if let hours { prefs.hours = hours }
                marking.subtract(urls)
            } catch {
                // They stay in `marking`, so what someone wanted to keep is not deleted.
                view.notice = "Couldn’t save Keep. Check the folder in Finder."
            }
            refresh()
            await readTask?.value
        }
    }
    /// Changes how long recordings stay, unless that would delete some now. Then it returns those
    /// and changes nothing.
    func changeRetention(to hours: Int) -> [Clip]? {
        let late = clips.filter { $0.overdue(after: hours) }
        guard late.isEmpty else { return late }
        prefs.hours = hours
        refresh()
        return nil
    }
    @discardableResult func deleteOverdue(_ late: [Clip], changingTo hours: Int) -> Task<Void, Never> {
        let before = prefs.hours
        // Reserve them before the new time applies, or automatic deletion would take them without an undo.
        let removal = remove(late) { [weak self] in
            self?.prefs.hours = before
            self?.view.custom = CustomTime(before)
        }
        prefs.hours = hours
        refresh()
        return removal
    }
    func open(_ page: Desk.Page) {
        tray.close()
        let firstOpen = window.contentView !== view
        if firstOpen {
            window.isReleasedWhenClosed = false
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            window.appearance = NSAppearance(named: .darkAqua)
            window.contentView = view
            window.delegate = self
            window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        }
        // A single window follows the notch that opened it. Keep the person's
        // placement when reopening on the same display.
        let screen = NSScreen.pointer
        if firstOpen || window.screen != screen {
            let area = screen.visibleFrame
            let origin = CGPoint(x: area.midX - window.frame.width / 2, y: area.midY - window.frame.height / 2)
            window.setFrame(window.constrainFrameRect(CGRect(origin: origin, size: window.frame.size), to: screen),
                            display: false)
        }
        view.navigate(page)
        minute?.invalidate()
        minute = .scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.view.needsDisplay = true }
        }
        if window.isMiniaturized { window.deminiaturize(nil) }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        refresh()
    }
    func windowWillClose(_ notification: Notification) {
        minute?.invalidate()
        view.navigate(view.page)
        view.closeOffer()
        view.stopMotion()
    }
    func windowDidResignKey(_ notification: Notification) { view.cancelBinding() }
    private(set) var copyTask: Task<Void, Never>?
    private(set) var copying: URL? {
        didSet {
            tray.content.needsDisplay = true
            view.needsDisplay = true
        }
    }
    func copy(_ clip: Clip) {
        guard copying != clip.url else { return }
        copyTask?.cancel()
        copying = clip.url
        let delivery = coordinator.outbox.open()
        copyTask = Task { [weak self] in
            guard let self, !Task.isCancelled else { return }
            defer { if !Task.isCancelled { copying = nil } }
            await copyPrepared(clip, delivery: delivery)
        }
    }

    private func copyPrepared(_ clip: Clip, delivery: Delivery) async {
        let log = Logger(subsystem: "dev.almanac.cysms", category: "library")
        guard available(clip) else {
            log.notice("Copy skipped because the recording changed")
            open(.library)
            view.notice = "That recording is no longer available. Choose another recording."
            return
        }
        do {
            let url = try await SharedVideo.prepare(folder: clip.url, subtitles: prefs.shareSubtitles)
            guard !Task.isCancelled, available(clip) else { return }
            try delivery.copy(Library.paste(clip.text, folder: clip.url), movie: url)
            coordinator.copied(true)
            if tray.isOpen { tray.content.confirmCopy(clip) } else { view.confirmCopy(clip) }
            log.notice("Manual copy succeeded tray=\(self.tray.isOpen, privacy: .public)")
        } catch {
            guard !Task.isCancelled, error as? TakeFailure != .changed else { return }
            coordinator.copied(false)
            log.error("Manual copy failed code=\((error as NSError).code, privacy: .public)")
            open(.library)
            view.notice = "Couldn’t copy. Try Copy again."
        }
    }
}
