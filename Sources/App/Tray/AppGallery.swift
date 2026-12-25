import AppKit
import Coast
import Motion
import Recording

extension AppWindows {
    /// Draws every state with invented recordings. The folder holds clip0.png to clip7.png.
    /// With `--state NAME` only the images whose names start with it are written.
    static func gallery(_ args: [String]) throws -> Bool {
        guard let i = args.firstIndex(of: "--app-gallery"), args.indices.contains(i + 1) else { return false }
        let dir = URL(fileURLWithPath: args[i + 1])
        let wanted = args.firstIndex(of: "--state").flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil }
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let windows = AppWindows(Coordinator(), prefs: Preferences(defaults))
        windows.fixture = true
        windows.login = true
        windows.installed = Set(0..<4)
        windows.connected = windows.installed
        let view = windows.view
        let day = Calendar.current.startOfDay(for: .now)
        // Ages in minutes, so the time left reads the same whatever the hour. The days are fixed.
        let samples: [(minutes: Int, day: Int, seconds: Double, megabytes: Int, words: String)] = [
            (992, 0, 12, 13, "Make this button bigger."),
            (850, 0, 67, 38, "Why does save still run after I press cancel?"),
            (701, 0, 9, 10, "Move the Friday review into the yellow slot."),
            (1308, -1, 47, 31, "This dip looks wrong. Check the numbers behind it."),
            (1085, -1, 26, 22, ""),
            (1015, -1, 134, 62, "The progress bar jumps back when I drag it."),
            (902, -3, 14, 14, "Rename this file, and update every place that uses it."),
            (620, -3, 33, 24, "Use this green for the whole spring page."),
        ]
        let clips = samples.enumerated().map { index, sample in
            let url = Library.root.appending(path: "sample-\(index)")
            if let image = NSImage(contentsOf: dir.appending(path: "clip\(index).png")) {
                view.store(image, url.path)
            }
            return Clip(
                url: url, date: day.addingTimeInterval(Double((sample.day * 1440 + sample.minutes) * 60)),
                duration: sample.seconds, text: sample.words, bytes: sample.megabytes * 1_000_000, kept: index > 5,
                ratio: 640.0 / 384)
        }
        windows.pictured = day.addingTimeInterval(1000 * 60)
        windows.clips = clips
        func shot(_ name: String, _ surface: NSView) throws {
            guard wanted.map(name.hasPrefix) ?? true else { return }
            let image = Canvas.snapshot(surface.bounds, scale: 2) {
                surface.draw(surface.bounds)
                guard surface === view else { return }
                for (i, color) in [NSColor.systemRed, .systemYellow, .systemGreen].enumerated() {
                    Canvas.box(.init(x: 16 + Double(i) * 20, y: 18, width: 12, height: 12), 6, color)
                }
            }
            try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
                .write(to: dir.appending(path: name + "-native.png"))
        }
        /// Start from one state, change something, and look at moments of the movement between them.
        func motion(_ name: String, _ moments: [Double], from start: () -> Void, _ change: () -> Void) throws {
            view.clock = nil
            start()
            view.reload()
            _ = Canvas.snapshot(view.bounds, scale: 1) { view.draw(view.bounds) }
            view.clock = 100
            change()
            for (i, moment) in moments.enumerated() {
                view.clock = 100 + moment
                try shot("\(name)-\(i)", view)
            }
            view.clock = nil
        }
        func reset(_ page: Desk.Page = .library) {
            windows.clips = clips
            windows.prefs.hours = 24
            view.closeOffer()
            view.clash = nil
            view.pointer = nil
            view.largest = false
            view.navigate(page)
        }

        // Recordings
        reset()
        try shot("library", view)
        view.pointer = .init(x: 640, y: 130)
        try shot("hover", view)
        reset()
        view.offset = 430
        try shot("scrolled", view)
        reset()
        view.largest = true
        view.reload()
        try shot("largest", view)
        reset()
        view.choosing(true)
        try shot("selecting", view)
        view.chosen = [clips[1].url, clips[2].url]
        try shot("selection", view)
        reset()
        windows.clips = Array(clips.dropFirst())
        view.reload()
        try shot("two", view)
        windows.clips = [clips[1]] + clips.dropFirst(3)
        view.reload()
        view.present("2 recordings deleted", "Undo") {}
        try shot("deleted", view)
        reset()
        windows.clips = [clips[0]]
        view.reload()
        try shot("alone", view)
        windows.pictured = day.addingTimeInterval(Double(992 + 1440 - 14) * 60)
        try shot("soon", view)
        windows.pictured = day.addingTimeInterval(1000 * 60)
        reset()
        view.notice = "Couldn’t update Recordings. Check the folder in Finder."
        try shot("notice", view)
        reset()
        view.detail = clips[0]
        view.shown = clips[0]
        try shot("player", view)
        var interrupted = clips[1]
        interrupted.note =
            "Your Mac went to sleep. Transcript incomplete. Apple Speech transcribed this recording because Wispr Flow wasn’t running."
        view.detail = interrupted
        view.shown = interrupted
        try shot("interrupted", view)
        view.detail = clips[4]
        view.shown = clips[4]
        try shot("silent", view)
        view.endPlayer()
        windows.clips = []
        view.navigate(.library)
        try shot("empty", view)

        // Settings
        for page in Desk.Page.allCases where page != .library {
            reset(page)
            if page == .drawing {
                for index in 0..<8 {
                    view.color = index
                    try shot("drawing\(index)", view)
                }
                view.color = 0
            } else {
                try shot(String(describing: page), view)
            }
        }
        reset(.recording)
        view.openMenu = "Microphone"
        try shot("menu", view)
        view.openMenu = nil
        reset(.general)
        windows.prefs.autoPaste = false
        try shot("manual", view)
        windows.prefs.autoPaste = true
        windows.permission = .screen
        try shot("permission", view)
        windows.permission = nil
        let keys = windows.prefs.shortcut.codes
        view.clash = Clash(app: .wispr, keys: keys, action: "lens")
        try shot("conflict", view)
        view.navigate(.storage)
        try shot("waiting", view)
        reset(.general)
        view.clash = Clash(app: .clicky, keys: keys)
        try shot("clicky", view)
        windows.accept(view.clash!)
        try shot("accepted", view)
        windows.prefs.acceptedClashes = []
        reset(.general)
        view.binding = true
        try shot("rebind", view)
        let before = windows.prefs.shortcut
        try view.exerciseRejection()
        try shot("rejected", view)
        try view.exerciseEscape()
        guard before.codes == windows.prefs.shortcut.codes else { throw CocoaError(.featureUnsupported) }
        reset(.storage)
        view.custom?.open = true
        try shot("custom", view)
        view.custom?.type("6")
        view.asking = (6, Array(clips[3...5]))
        try shot("asking", view)
        reset(.storage)
        view.pointer = .init(x: 400, y: 160)
        try shot("film", view)

        // Movement
        let steps = [0, 0.04, 0.09, 0.16, 0.25, 0.36]
        try motion("select", steps, from: { reset() }) { view.selecting = true }
        try motion("pick", steps, from: { reset(); view.choosing(true) }) { view.chosen = [clips[1].url] }
        try motion("play", steps, from: { reset() }) {
            view.detail = clips[1]
            view.shown = clips[1]
        }
        try motion("close", steps, from: { reset(); view.detail = clips[1]; view.shown = clips[1] }) { view.detail = nil }
        view.endPlayer()
        try motion("delete", steps, from: { reset() }) {
            windows.clips = Array(clips.dropFirst())
            view.reload()
        }
        try motion("ask", steps, from: { reset(.storage); view.custom?.open = true }) {
            view.asking = (6, Array(clips[3...5]))
        }
        try motion("bar", steps, from: { reset() }) { view.present("Recording deleted", "Undo") {} }
        try motion("ink", [0, 0.36, 0.77, 1.1, 1.26, 1.45], from: { reset(.drawing) }) {
            view.color = 1
            view.glide.place("ink", at: 0)
        }
        view.color = 0

        reset()
        try notch(windows, clips, shot)
        return true
    }

    /// The notch with and without a camera: every face at rest, then the frames between them.
    private static func notch(_ windows: AppWindows, _ clips: [Clip], _ shot: (String, NSView) throws -> Void) throws {
        let tray = windows.tray, content = tray.content
        content.clock = 10
        for (kind, camera) in [("notch", CGSize(width: 185, height: 32)), ("flat", .zero)] {
            func still(_ name: String, _ from: Face, _ to: Face, _ p: Double = 1, hovered: Bool = false) throws {
                var notch = Notch()
                notch.camera = camera
                notch.from = from
                notch.to = to
                notch.p = p
                notch.levels = [0.7, 0.93, 1, 0.82, 0.55]
                notch.time = 330 + p * 280
                notch.hovered = hovered
                notch.menuHeight = tray.height
                try shot("\(kind)-\(name)", NotchFixture(notch, tray))
            }
            func open(_ change: () -> Void = {}) {
                content.issue = nil
                content.reset()
                content.top = camera == .zero ? 7 : camera.height
                windows.prefs.hasRecorded = true
                windows.clips = clips
                change()
                content.layOut()
            }
            let faces: [(String, Face)] = [
                ("idle", .idle), ("listening", .listening), ("handsfree", .handsFree), ("transcribing", .transcribing),
                ("done", .done(nil)), ("copied", .copied(nil)), ("quiet", .quiet(nil)),
                ("saved", .saved("Recovered 2 recordings.")),
                ("copied-note", .copied("Wispr Flow took too long, so Apple Speech transcribed this recording.")),
                ("update", .update("Click to get version 0.8.0.")),
                ("problem", .problem("Wait for the previous recording to finish.")),
            ]
            for (name, face) in faces { try still(name, face, face) }
            try still("idle-hover", .idle, .idle, hovered: true)
            try still("handsfree-hover", .handsFree, .handsFree, hovered: true)
            open()
            try still("open", .menu, .menu)
            content.pointer = .init(x: 100, y: content.top + 105)
            try still("open-hover", .menu, .menu)
            open { content.confirmCopy(clips[0]) }
            for (i, age) in [0, 0.05, 0.1, 0.21, 1.6].enumerated() {
                content.clock = 10 + age
                try still("tap-\(i)", .menu, .menu)
            }
            content.clock = 10
            open { windows.clips = [clips[4]] }
            try still("open-one", .menu, .menu)
            open { windows.clips = []; windows.prefs.hasRecorded = false }
            try still("open-first", .menu, .menu)
            open { windows.clips = [] }
            try still("open-empty", .menu, .menu)
            open { windows.updates.found("0.8.0") }
            try still("open-update", .menu, .menu)
            windows.updates.answered()
            open { content.issue = .screen }
            try still("open-issue", .menu, .menu)
            open()
            let moves: [(String, Face, Face)] = [
                ("start", .idle, .listening), ("lock", .listening, .handsFree), ("end", .listening, .transcribing),
                ("stop", .handsFree, .transcribing), ("again", .transcribing, .listening), ("finish", .transcribing, .done(nil)),
                ("copy", .transcribing, .copied(nil)), ("after", .copied(nil), .listening), ("rest", .done(nil), .idle),
                ("rest-copied", .copied(nil), .idle),
                ("note", .transcribing, .copied("Apple Speech transcribed this recording.")),
                ("clear", .copied("Apple Speech transcribed this recording."), .listening),
                ("grow", .idle, .menu), ("shrink", .menu, .idle), ("cut", .menu, .listening),
            ]
            for (name, from, to) in moves {
                for i in 0...8 {
                    try still("\(name)-\(i)", from, to, Notch.spring(Double(i) / 8))
                }
            }
        }
        content.clock = nil
    }
}

private final class NotchFixture: NSView {
    private let notch: Notch, tray: Tray
    override var isFlipped: Bool { true }
    init(_ notch: Notch, _ tray: Tray) {
        self.notch = notch
        self.tray = tray
        super.init(frame: .init(x: 0, y: 0, width: 560, height: notch.menuTop + 244))
    }
    required init?(coder: NSCoder) { nil }
    override func draw(_ dirtyRect: NSRect) {
        Canvas.context.translateBy(x: bounds.midX, y: 0)
        notch.draw { tray.paint(bottom: notch.menuTop + notch.menuHeight) }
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
