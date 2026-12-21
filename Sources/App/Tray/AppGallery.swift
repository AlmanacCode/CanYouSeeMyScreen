import AppKit
import Coast
import Recording

extension AppWindows {
    static func gallery(_ args: [String]) throws -> Bool {
        guard let i = args.firstIndex(of: "--app-gallery"), args.indices.contains(i + 1) else { return false }
        let dir = URL(fileURLWithPath: args[i + 1])
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let windows = AppWindows(Coordinator(), prefs: Preferences(defaults))
        windows.fixture = true
        windows.logo = NSImage(
            contentsOf: dir.deletingLastPathComponent().deletingLastPathComponent().appending(
                path: "logo/app-icon-128.png"))
        windows.login = true
        windows.installed = Set(0..<4)
        windows.connected = windows.installed
        let view = windows.view
        let tray = windows.tray.content
        let times = [992, 850, 701, -356, -436, -822, -4840, -5215]
        let start = Calendar.current.startOfDay(for: .now)
        let clips = times.enumerated().map { index, minute in
            let url = Library.root.appending(path: index == 0 ? "2026-12-20-1632" : "sample-\(index)")
            if let image = NSImage(contentsOf: dir.appending(path: "clip\(index).png")) {
                view.thumbnails.setObject(image, forKey: url as NSURL)
            }
            return Clip(
                url: url, date: start.addingTimeInterval(Double(minute * 60)),
                duration: Double([12, 67, 9, 47, 26, 134, 31, 18][index]), text: "Make this button bigger.",
                bytes: [13, 38, 10, 31, 22, 62, 24, 14][index] * 1_000_000)
        }
        windows.clips = clips
        func shot(_ name: String, _ surface: NSView) throws {
            let data = NSBitmapImageRep(cgImage: Canvas.snapshot(surface)).representation(using: .png, properties: [:])!
            try data.write(to: dir.appending(path: name + "-native.png"))
        }
        if let index = args.firstIndex(of: "--state"), args.indices.contains(index + 1) {
            let state = args[index + 1]
            switch state {
            case "conflict":
                view.navigate(.general)
                view.shortcutNote = "Wispr Flow uses these keys for opening Lens. Choose another shortcut."
            case "interrupted":
                view.navigate(.library)
                var clip = clips[0]
                clip.note = "Your Mac went to sleep. Transcript incomplete. Apple Speech transcribed this recording because Wispr Flow wasn’t running."
                view.detail = clip
            default: throw CocoaError(.featureUnsupported)
            }
            try shot(state, view)
            return true
        }
        for page in Desk.Page.allCases {
            view.navigate(page)
            if page == .drawing {
                for index in 0..<8 {
                    view.color = index
                    try shot("drawing\(index)", view)
                }
            } else {
                try shot(String(describing: page), view)
            }
        }
        view.navigate(.general)
        windows.prefs.autoPaste = false
        try shot("manual", view)
        windows.prefs.autoPaste = true
        view.navigate(.library)
        view.largest = true
        view.reload()
        try shot("largest", view)
        view.largest = false
        view.choosing(true)
        view.chosen = [clips[0].url]
        try shot("selection", view)
        view.navigate(.general)
        view.shortcutNote = "Wispr Flow uses these keys for opening Lens. Choose another shortcut."
        try shot("conflict", view)
        view.navigate(.storage)
        view.confirmation = clips
        try shot("delete", view)
        view.color = 0
        view.navigate(.general)
        view.binding = true
        try shot("rebind", view)
        let before = windows.prefs.shortcut
        try view.exerciseRejection()
        try shot("rejected", view)
        try view.exerciseEscape()
        guard before.flags == windows.prefs.shortcut.flags, before.key == windows.prefs.shortcut.key else {
            throw CocoaError(.featureUnsupported)
        }
        view.navigate(.library)
        view.detail = clips[0]
        try shot("player", view)
        tray.cut.width = 184
        tray.progress = 1
        tray.visibility = 1
        tray.frame.size = tray.size
        try shot("tray", tray)
        for i in 0...4 {
            let t = Double(i) / 4
            tray.progress = Coast.ease(t)
            tray.slide = Layout.traySlide(t * Coast.expand)
            tray.visibility = TrayView.reveal(t)
            try shot("open-\(i)", tray)
            tray.progress = 1 - Coast.ease(t)
            tray.visibility = 0
            try shot("close-\(i)", tray)
            view.navigate(.library)
            view.detail = clips[0]
            view.progress = t
            try shot("play-\(i)", view)
            view.navigate(.storage)
            view.confirmation = clips
            view.progress = t
            try shot("delete-\(i)", view)
            view.color = 0
            view.navigate(.drawing)
            view.duration = 0.16
            view.progress = t
            try shot("section-\(i)", view)
            view.duration = 1.45
            view.color = 1
            try shot("ink-\(i)", view)
        }
        tray.progress = 1
        tray.visibility = 1
        tray.slide = 1
        tray.issue = .screen
        tray.frame.size = tray.size
        try shot("lost", tray)
        windows.clips = []
        tray.issue = nil
        tray.frame.size = tray.size
        try shot("few", tray)
        view.navigate(.library)
        try shot("empty", view)
        let icon = MenuFixture(frame: .init(x: 0, y: 0, width: 22, height: 20))
        try shot("nonotch", icon)
        icon.active = true
        try shot("active", icon)
        return true
    }
}

private final class MenuFixture: NSView {
    var active = false
    override func draw(_ dirtyRect: NSRect) {
        let image = Coast.menuIcon()
        let display = active ? Coast.recordingIcon(image, paint: Paint(choice: 0)) : image
        display.draw(
            in: .init(
                x: bounds.midX - display.size.width / 2, y: bounds.midY - display.size.height / 2,
                width: display.size.width, height: display.size.height))
    }
}

extension Desk {
    private func shortcutEvent(_ type: NSEvent.EventType, _ code: UInt16, _ flags: NSEvent.ModifierFlags) throws {
        guard
            let event = NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                characters: "s", charactersIgnoringModifiers: "s", isARepeat: false, keyCode: code)
        else { throw CocoaError(.featureUnsupported) }
        capture(event)
    }
    func exerciseRejection() throws {
        try shortcutEvent(.keyDown, 1, .option)
        try shortcutEvent(.keyUp, 1, .option)
        guard binding, bindingHint != nil else { throw CocoaError(.featureUnsupported) }
    }
    func exerciseEscape() throws {
        try shortcutEvent(.keyDown, 53, [])
        guard !binding, bindingHint == nil else { throw CocoaError(.featureUnsupported) }
    }
}
