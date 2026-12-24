import AppKit
import Capture
import Coast
import Recording
import Shortcut

extension AppWindows {
    // Exercise the actual windows without installing a global shortcut or asking for capture.
    func checkWindows(_ movie: URL) async throws {
        fixture = true
        let prior = coordinator.clipboard
        let board = NSPasteboard.withUniqueName()
        coordinator.clipboard = board
        defer {
            coordinator.clipboard = prior
            board.releaseGlobally()
        }
        coordinator.indicator.mount()
        defer {
            window.close()
            tray.close()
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
            let spoken = canvas.accessibilityChildren()?.compactMap { ($0 as? AccessibleControl)?.accessibilityLabel() }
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
                events: .init(pointer: [], clicks: [], strokes: [])))
        clips = try await archive.list().clips
        guard let clip = clips.first else { throw CocoaError(.fileReadUnknown) }
        view.reload()
        for iteration in 0..<4 {
            let t = CACurrentMediaTime()
            tray.toggle()
            tray.panel.displayIfNeeded()
            CATransaction.flush()
            print("tray submit ms", (CACurrentMediaTime() - t) * 1000)
            try await Task.sleep(for: .milliseconds(350))
            guard tray.isOpen, tray.panel.isVisible else { throw CocoaError(.featureUnsupported) }
            try traverse(tray.content)
            guard let button = tray.content.targets.first(where: { $0.label.hasPrefix("Copy recording:") }) else {
                throw CocoaError(.featureUnsupported)
            }
            if iteration == 0 {
                func buttonImage() throws -> Data {
                    let image = Canvas.snapshot(tray.content.bounds, scale: 1) {
                        tray.paint(bottom: tray.content.bounds.height)
                    }
                    guard let crop = image.cropping(to: button.frame),
                        let bytes = NSBitmapImageRep(cgImage: crop).representation(using: .png, properties: [:])
                    else { throw CocoaError(.featureUnsupported) }
                    return bytes
                }
                let before = try buttonImage()
                let point = tray.content.convert(CGPoint(x: button.frame.midX, y: button.frame.midY), to: nil)
                guard let click = NSEvent.mouseEvent(
                    with: .leftMouseDown, location: point, modifierFlags: [], timestamp: 0,
                    windowNumber: tray.panel.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)
                else { throw CocoaError(.featureUnsupported) }
                tray.content.mouseDown(with: click)
                await copyTask?.value
                try await Task.sleep(for: .milliseconds(350))
                let changed = try buttonImage() != before
                let announced = tray.content.targets.contains(where: { $0.label.hasPrefix("Copied:") })
                let copied = board.string(forType: .string) == Library.paste(clip.text, folder: clip.url)
                guard tray.isOpen, changed, announced, copied else {
                    print("Copy check failed: tray", tray.isOpen, "image", changed, "label", announced, "clipboard", copied)
                    throw CocoaError(.featureUnsupported)
                }
                print("Tray click copied the complete message and confirmed it after the animation")
            }
            if iteration == 1 {
                guard let share = tray.content.targets.firstIndex(where: { $0.label.hasPrefix("Share recording:") }),
                      !button.frame.intersects(tray.content.targets[share].frame) else {
                    throw CocoaError(.featureUnsupported)
                }
                tray.content.invoke(share)
                guard let preview = tray.sharing else { throw CocoaError(.featureUnsupported) }
                await preview.operation?.value
                guard preview.subtitles, !preview.cues.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
                try traverse(tray.content)
                guard preview.player.superview === tray.content, preview.player.media != nil else {
                    throw CocoaError(.featureUnsupported)
                }
                preview.player.seek(0.1)
                preview.toggle()
                guard !preview.subtitles else { throw CocoaError(.featureUnsupported) }
                preview.toggle()
                preview.deliver(copy: true)
                await preview.operation?.value
                guard preview.copied, board.string(forType: .string) == nil,
                      board.data(forType: VideoClipboard.type)?.isEmpty == false else {
                    print("Copy video failed", preview.status)
                    throw CocoaError(.fileWriteUnknown)
                }
                preview.deliver(copy: true)
                board.clearContents()
                board.setString("New copy", forType: .string)
                await preview.operation?.value
                guard !preview.copied, board.string(forType: .string) == "New copy" else {
                    throw CocoaError(.fileWriteUnknown)
                }
                tray.back()
                guard tray.sharing == nil, tray.panel.contentView === tray.content else {
                    throw CocoaError(.featureUnsupported)
                }
                try traverse(tray.content)
                print("Shared subtitled video to a private clipboard and returned to recent recordings")
            }
            tray.close()
            try await Task.sleep(for: .milliseconds(350))
            guard !tray.isOpen, !tray.panel.isVisible else { throw CocoaError(.featureUnsupported) }
        }
        let indicator = coordinator.indicator
        indicator.show(.recording)
        tray.toggle()
        guard tray.isOpen, indicator.mode == .recording else { throw CocoaError(.featureUnsupported) }
        tray.close()
        guard indicator.mode == .recording else { throw CocoaError(.featureUnsupported) }
        tray.toggle()
        indicator.show(.locked)
        tray.toggle()
        guard !tray.isOpen, indicator.stopRegion != nil else { throw CocoaError(.featureUnsupported) }
        indicator.show(.idle)
        print("Held recording kept the menu. Hands-free kept click-to-stop.")
        tray.repair(.screen)
        try await Task.sleep(for: .milliseconds(320))
        try traverse(tray.content)
        tray.close()
        installed = Set(Layout.agents.indices)
        let readBack = prefs.defaults.bool(forKey: "written")
        if readBack {
            guard prefs.hours == 168, prefs.fps == 60, prefs.height == 1080, prefs.dock,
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
            func press(_ label: String, _ code: UInt16 = 36) throws {
                guard let button = view.targets.lastIndex(where: { $0.label.hasPrefix(label) }) else {
                    throw CocoaError(.featureUnsupported)
                }
                view.focus(button)
                try key(code, in: view)
                view.needsDisplay = true
                window.displayIfNeeded()
            }
            switch page {
            case .general:
                try press("Show in Dock", 49)
                guard NSApp.activationPolicy() == .regular else { throw CocoaError(.featureUnsupported) }
                NSApp.setActivationPolicy(.accessory)
                prefs.shortcut = Shortcut(flags: [.maskControl, .maskAlternate])!
            case .recording:
                prefs.microphone = "fixture"
                try press("1080p")
                try press("60 fps")
                await captureTask?.value
                guard coordinator.recorder.settings.height == 1080, coordinator.recorder.settings.fps == 60,
                    coordinator.recorder.settings.microphone == nil
                else { throw CocoaError(.featureUnsupported) }
            case .storage:
                try press("7 days")
                guard prefs.hours == 168 else { throw CocoaError(.featureUnsupported) }
            case .library:
                try press("Largest")
                guard view.largest else { throw CocoaError(.featureUnsupported) }
            default: break
            }
        }
        // Use genuine folders and a hard link to the scratch movie. Mock tiles hid blank grids.
        let original = clips
        view.largest = false
        for i in 1..<15 {
            let next = try Writer(root: root)
            try FileManager.default.linkItem(at: clip.movie, to: next.movie)
            _ = try next.publish(.init(
                manifest: .init(date: clip.date.addingTimeInterval(-Double(i)), duration: 12, width: 1920, height: 1080),
                transcript: .init(text: "Tile", words: []),
                events: .init(pointer: [], clicks: [], strokes: [])))
        }
        clips = try await archive.list().clips
        guard clips.count == 15 else { throw CocoaError(.fileReadUnknown) }
        view.reload()
        view.displayIfNeeded()
        guard let first = view.targets.firstIndex(where: { $0.clip != nil }) else {
            throw CocoaError(.featureUnsupported)
        }
        let deadline = ContinuousClock.now + .seconds(12)
        for tile in view.arranged {
            view.reveal(tile)
            while view.pictures.object(forKey: tile.clip.pictureKey as NSString) == nil {
                guard ContinuousClock.now < deadline, !view.failed.contains(tile.clip.pictureKey)
                else { throw CocoaError(.fileReadCorruptFile) }
                try await Task.sleep(for: .milliseconds(25))
            }
        }
        print("Loaded 15 grid thumbnails")
        view.reveal(view.arranged[0])
        view.focus(first)
        // A tile can have more than one control, so walk until every tile has had its turn.
        for backward in [false, true] {
            var left = Set(clips.map(\.url))
            for _ in 0..<60 where !left.isEmpty {
                if let i = view.focused, let url = view.targets[i].clip { left.remove(url) }
                view.advance(backward: backward)
            }
            guard left.isEmpty else { throw CocoaError(.featureUnsupported) }
            if !backward, let last = view.targets.lastIndex(where: { $0.clip == clips.last?.url }) { view.focus(last) }
        }
        print("Traversed 15 tiles in both directions")
        clips = original
        view.choosing(true)
        try traverse(view)
        view.choosing(false)
        view.play(clip)
        await view.playback?.value
        guard view.player?.superview === view, view.notice.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        try await Task.sleep(for: .milliseconds(450))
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
