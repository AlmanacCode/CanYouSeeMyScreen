import AppKit
import Capture
import Coast
import Recording
import Shortcut

extension AppWindows {
    // Exercise the actual windows without installing a global shortcut or asking for capture.
    func checkWindows(_ movie: URL) async throws {
        fixture = true
        defer {
            window.close()
            tray.panel.orderOut(nil)
        }
        func key(_ code: UInt16, in canvas: ActionCanvas) throws {
            guard
                let event = NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                    windowNumber: canvas.window?.windowNumber ?? 0, context: nil, characters: "",
                    charactersIgnoringModifiers: "", isARepeat: false, keyCode: code), canvas.handleKey(event)
            else { throw CocoaError(.featureUnsupported) }
        }
        func traverse(_ canvas: ActionCanvas) throws {
            canvas.displayIfNeeded()
            canvas.focused = nil
            let controls = canvas.targets.indices.filter { !canvas.targets[$0].label.isEmpty }
            let spoken = canvas.accessibilityChildren()?.compactMap { ($0 as? CanvasAction)?.accessibilityLabel() }
            guard !controls.isEmpty,
                spoken == controls.filter({ !canvas.targets[$0].keyboardOnly }).map({ canvas.targets[$0].label })
            else { throw CocoaError(.featureUnsupported) }
            for i in controls {
                try key(48, in: canvas)
                guard canvas.focused == i else { throw CocoaError(.featureUnsupported) }
            }
            canvas.focused = nil
            print("Traversed", controls.count, "controls")
        }
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer {
            do { try FileManager.default.removeItem(at: root) } catch {
                NSLog("Temporary recording cleanup failed.")
            }
        }
        let archive = Archive(root: root)
        let writer = try Writer(root: root)
        try FileManager.default.copyItem(at: movie, to: writer.movie)
        _ = try writer.publish(
            .init(
                manifest: .init(date: .now, duration: 12, width: 1920, height: 1080),
                transcript: .init(text: "Window check", words: []),
                events: .init(pointer: [], clicks: [], keys: [], strokes: [])))
        clips = try await archive.list().clips
        guard let clip = clips.first else { throw CocoaError(.fileReadUnknown) }
        view.reload()
        for _ in 0..<4 {
            let t = CACurrentMediaTime()
            tray.toggle()
            tray.panel.displayIfNeeded()
            CATransaction.flush()
            print("tray submit ms", (CACurrentMediaTime() - t) * 1000)
            try await Task.sleep(for: .milliseconds(350))
            guard tray.panel.isVisible, tray.content.progress == 1 else { throw CocoaError(.featureUnsupported) }
            try traverse(tray.content)
            tray.close()
            try await Task.sleep(for: .milliseconds(350))
            guard !tray.panel.isVisible, tray.link == nil else { throw CocoaError(.featureUnsupported) }
        }
        tray.repair(.screen)
        try await Task.sleep(for: .milliseconds(320))
        try traverse(tray.content)
        tray.hide()
        installed = Set(Layout.agents.indices)
        let readBack = prefs.defaults.bool(forKey: "written")
        if readBack {
            guard prefs.days == 7, prefs.fps == 60, prefs.height == 720, prefs.dock,
                prefs.microphone == "fixture", prefs.labels == ["control", "option"]
            else { throw CocoaError(.fileReadCorruptFile) }
            print("fresh launch read shortcut, retention, Dock, microphone, resolution and frame rate")
        }
        for page in Desk.Page.allCases {
            open(page)
            window.displayIfNeeded()
            try await Task.sleep(for: .milliseconds(200))
            guard window.isVisible, !view.targets.isEmpty else { throw CocoaError(.featureUnsupported) }
            print("opened", page)
            try traverse(view)
            if readBack { continue }
            func click(_ x: Double, _ y: Double) throws {
                guard let button = view.targets.lastIndex(where: { $0.0.contains(CGPoint(x: x, y: y)) }) else {
                    throw CocoaError(.featureUnsupported)
                }
                view.focus(button)
                try key(x == 792 ? 49 : 36, in: view)
                view.needsDisplay = true
                window.displayIfNeeded()
            }
            switch page {
            case .general:
                try click(792, 415)
                guard NSApp.activationPolicy() == .regular else { throw CocoaError(.featureUnsupported) }
                NSApp.setActivationPolicy(.accessory)
                prefs.shortcut = Shortcut(flags: [.maskControl, .maskAlternate])!
            case .recording:
                prefs.microphone = "fixture"
                try click(715, 370)
                try click(784, 430)
                await captureTask?.value
                guard coordinator.recorder.settings.height == 720, coordinator.recorder.settings.fps == 60,
                    coordinator.recorder.settings.microphone == nil
                else { throw CocoaError(.featureUnsupported) }
            case .storage: try click(697, 265)
            case .library:
                try click(618, 24)
                guard view.largest else { throw CocoaError(.featureUnsupported) }
            default: break
            }
        }
        // Exercise both directions across the scroll boundary with unique, in-memory tiles.
        let original = clips
        view.largest = false
        clips = (0..<15).map { i in
            Clip(url: root.appending(path: "tile-\(i)"), date: clip.date, duration: 12, text: "Tile", bytes: i)
        }
        view.reload()
        view.displayIfNeeded()
        guard let first = view.targets.firstIndex(where: { $0.clip != nil }) else {
            throw CocoaError(.featureUnsupported)
        }
        view.focus(first)
        for item in clips.dropFirst() {
            try key(48, in: view)
            guard let i = view.focused, view.targets[i].clip == item.url else {
                throw CocoaError(.featureUnsupported)
            }
        }
        for item in clips.dropLast().reversed() {
            view.advance(backward: true)
            guard let i = view.focused, view.targets[i].clip == item.url else {
                throw CocoaError(.featureUnsupported)
            }
        }
        print("Traversed 15 tiles in both directions")
        clips = original
        view.choosing(true)
        try traverse(view)
        view.ask([clip])
        try traverse(view)
        view.dismiss()
        view.choosing(false)
        view.play(clip)
        await view.playback?.value
        guard view.player?.superview === view, view.notice.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        try await Task.sleep(for: .milliseconds(250))
        try traverse(view)
        guard view.player?.accessibilityChildren()?.count == 2 else { throw CocoaError(.featureUnsupported) }
        view.dismiss()
        print("opened and stopped shared player")
        if !readBack { prefs.defaults.set(true, forKey: "written") }
        print("drawing choice", prefs.ink, "voice", prefs.voice.rawValue)
    }
}
extension AppWindows {
    func runCheck(_ url: URL) async {
        do {
            let suite = "dev.almanac.cysms.window-check"
            guard let defaults = UserDefaults(suiteName: suite) else { throw CocoaError(.featureUnsupported) }
            let cleanup = defaults.bool(forKey: "written")
            let check = AppWindows(coordinator, prefs: Preferences(defaults))
            try await check.checkWindows(url)
            if cleanup { defaults.removePersistentDomain(forName: suite) }
            print("Window check passed")
            NSApp.terminate(nil)
        } catch {
            print("Window check failed", error)
            exit(1)
        }
    }
}
