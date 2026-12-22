import AppKit
import AVFoundation

@main @MainActor struct Probe {
    static let board = NSPasteboard.general
    static let field = Target(frame: NSRect(x: 0, y: 0, width: 720, height: 400))
    static let source = CGEventSource(stateID: .privateState)
    static let flow = "com.electron.wispr-flow"
    static let dev = "dev.almanac.cysms.dev"
    static let mode = CommandLine.arguments.dropFirst().first ?? ""
    static let root = URL.homeDirectory.appending(path: "Movies/CanYouSeeMyScreen")
    static let sentinel = UUID().uuidString
    static let chord: CGEventFlags = [.maskSecondaryFn, .maskControl]
    static let heading = "@~/Movies/CanYouSeeMyScreen/"
    static var ownedClipboard = Set<String>()
    final class Target: NSTextView {
        var pastes = 0
        override func paste(_ sender: Any?) {
            pastes += 1
            super.paste(sender)
        }
    }
    static let pad = Pad(frame: NSRect(x: 40, y: 60, width: 620, height: 180))
    final class Pad: NSView {
        var left = 0, right = 0, up = 0, drags = 0
        var modified = false
        var position = CGFloat(50)
        override func draw(_ dirtyRect: NSRect) {
            NSColor.windowBackgroundColor.setFill()
            bounds.fill()
            NSColor.systemPurple.setFill()
            NSBezierPath(ovalIn: CGRect(x: position - 24, y: 66, width: 48, height: 48)).fill()
        }
        func move(_ event: NSEvent) {
            modified = modified || event.modifierFlags.contains(.control)
            position = convert(event.locationInWindow, from: nil).x
            needsDisplay = true
        }
        override func mouseDown(with event: NSEvent) { left += 1; move(event) }
        override func mouseDragged(with event: NSEvent) { drags += 1; move(event) }
        override func mouseUp(with event: NSEvent) { up += 1; move(event) }
        override func rightMouseDown(with event: NSEvent) { right += 1 }
    }

    static func mouse(_ type: CGEventType, x: CGFloat, flags: CGEventFlags) async throws {
        try check()
        guard let window = pad.window else { throw Failure.focus }
        let point = window.convertPoint(toScreen: pad.convert(CGPoint(x: x, y: 90), to: nil))
        let location = CGPoint(x: point.x, y: CGDisplayBounds(CGMainDisplayID()).height - point.y)
        guard NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0) == window.windowNumber,
              let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: location,
                                  mouseButton: type == .rightMouseDown || type == .rightMouseUp ? .right : .left)
        else { throw Failure.focus }
        event.flags = flags
        event.setIntegerValueField(.mouseEventClickState, value: 1)
        event.post(tap: .cghidEventTap)
        try await pause(30)
    }

    static func drag() async throws {
        try await mouse(.mouseMoved, x: 50, flags: chord)
        try await mouse(.leftMouseDown, x: 50, flags: chord)
        try await mouse(.leftMouseUp, x: 50, flags: chord)
        try await mouse(.rightMouseDown, x: 50, flags: chord)
        try await mouse(.rightMouseUp, x: 50, flags: chord)
        try await mouse(.leftMouseDown, x: 50, flags: chord)
        for step in 1...20 {
            try await mouse(.leftMouseDragged, x: CGFloat(50 + step * 12), flags: chord)
        }
    }

    // Only click a visible touch panel owned by the signed dev app.
    static func clickStop() async throws {
        try check()
        let screen = NSScreen.screens.last!
        let top = CGDisplayBounds(CGMainDisplayID()).height - screen.frame.maxY
        let point = CGPoint(x: screen.frame.midX + 64, y: top + 12)
        func send(_ type: CGEventType) throws {
            try check()
            let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left)!
            event.flags = []
            event.setIntegerValueField(.mouseEventClickState, value: 1)
            event.post(tap: .cghidEventTap)
        }
        try send(.mouseMoved)
        try await pause(500)
        let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]]
        guard let pid = running(dev)?.processIdentifier, windows?.contains(where: { window in
            guard window[kCGWindowOwnerPID as String] as? pid_t == pid,
                  window[kCGWindowLayer as String] as? Int == NSWindow.Level.statusBar.rawValue + 2,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds) else { return false }
            return frame.contains(point)
        }) == true else {
            try post(63, .maskSecondaryFn)
            try post(63, [])
            throw Failure.pointer
        }
        try send(.leftMouseDown)
        try send(.leftMouseUp)
    }

    static var retryGap: Int? {
        guard mode.hasPrefix("slip"), mode != "slipOnly" else { return nil }
        return Int(mode.dropFirst(4)) ?? 300
    }

    enum Failure: Error {
        case pointer, focus, clipboard, busy, missingResult, preflight, wrongEngine, badMedia, duplicate, cancelledTake
    }

    static func main() {
        guard CommandLine.arguments.count == 2, source != nil, CGPreflightPostEventAccess() else { exit(64) }
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let window = NSWindow(contentRect: field.frame, styleMask: [.titled], backing: .buffered, defer: false)
        field.isRichText = false
        window.contentView = field
        if mode == "mouse" || mode == "typing" { field.addSubview(pad) }
        window.level = .floating
        window.title = "Scratch paste target"
        if mode == "receiver" {
            // A second process, so this checks real changes of frontmost app.
            let screen = NSScreen.screens[0].visibleFrame
            window.setFrame(CGRect(x: screen.minX + 12, y: screen.minY + 12, width: 220, height: 160), display: true)
            window.orderFrontRegardless()
            DispatchQueue.main.asyncAfter(deadline: .now() + 30) { exit(1) }
            app.run()
            return
        }
        let menu = NSMenu()
        let edit = menu.addItem(withTitle: "Edit", action: nil, keyEquivalent: "")
        edit.submenu = NSMenu(title: "Edit")
        edit.submenu?.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        app.mainMenu = menu
        Task {
            do {
                try await run(window)
                exit(0)
            } catch {
                print(mode, "FAILED", (error as? Failure).map { String(describing: $0) } ?? "system error")
                exit(1)
            }
        }
        app.run()
    }

    static func pause(_ ms: Int) async throws { try await Task.sleep(for: .milliseconds(ms)) }

    static func check() throws {
        guard NSApp.isActive, NSApp.keyWindow?.firstResponder === field,
              NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid() else { throw Failure.focus }
    }

    static func post(_ key: CGKeyCode, _ flags: CGEventFlags, _ type: CGEventType = .flagsChanged) throws {
        try check()
        let down = type == .flagsChanged ? flags.contains(key == 63 ? .maskSecondaryFn : key == 56 ? .maskShift : .maskControl) : type == .keyDown
        let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down)!
        event.flags = flags
        event.type = type
        event.post(tap: .cghidEventTap)
    }

    static func visitOtherApp(_ other: Process) async throws {
        try check()
        guard let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]],
              let target = windows.first(where: { $0[kCGWindowOwnerPID as String] as? pid_t == other.processIdentifier }),
              let bounds = target[kCGWindowBounds as String] as? NSDictionary,
              let frame = CGRect(dictionaryRepresentation: bounds) else { throw Failure.focus }
        let point = CGPoint(x: frame.midX, y: CGDisplayBounds(CGMainDisplayID()).height - frame.midY)
        func ownsPoint() -> Bool {
            let number = NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0)
            guard number > 0, let info = CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(number))
                as? [[String: Any]] else { return false }
            return other.isRunning && info.first?[kCGWindowOwnerPID as String] as? pid_t == other.processIdentifier
        }
        for _ in 0..<100 where !ownsPoint() { try await pause(20) }
        try check()
        let location = CGPoint(x: point.x, y: CGDisplayBounds(CGMainDisplayID()).height - point.y)
        for type: CGEventType in [.leftMouseDown, .leftMouseUp] {
            guard ownsPoint(), let event = CGEvent(mouseEventSource: source, mouseType: type,
                                                    mouseCursorPosition: location, mouseButton: .left)
            else { throw Failure.focus }
            event.flags = []
            event.setIntegerValueField(.mouseEventClickState, value: 1)
            event.post(tap: .cghidEventTap)
        }
        try await pause(500)
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == other.processIdentifier
        else { throw Failure.focus }
        NSApp.activate(ignoringOtherApps: true)
        try await pause(400)
        try check()
    }

    static func say(_ phrase: String = "Make the purple button bigger.") async throws {
        try check()
        let say = Process()
        say.executableURL = URL(filePath: "/usr/bin/say")
        say.arguments = ["-r", "220", phrase]
        try say.run()
        defer { if say.isRunning { say.terminate() } }
        while say.isRunning { try await pause(40); try check() }
        guard say.terminationStatus == 0 else { throw Failure.preflight }
        try await pause(260)
    }

    static func running(_ id: String) -> NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: id).first
    }

    static func idle() throws -> Bool {
        let config = URL.homeDirectory.appending(path: "Library/Application Support/Wispr Flow/config.json")
        let data = try Data(contentsOf: config)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let prefs = json?["prefs"] as? [String: Any]
        return prefs?["activeDictationSession"] is NSNull
    }

    static func folders() throws -> Set<String> {
        Set(try FileManager.default.contentsOfDirectory(atPath: root.path).filter { !$0.hasPrefix(".") })
    }

    static func run(_ window: NSWindow) async throws {
        let settings = UserDefaults.standard.persistentDomain(forName: dev) ?? [:]
        let shortcut = settings["chord"] as? [String: Any]
        guard running(dev) != nil, (running(flow) != nil) == (mode != "apple"),
              (settings["autoPaste"] as? Bool ?? true) == (mode != "off"),
              (settings["transcriptionEngine"] as? String ?? "wispr-flow") == (mode == "local" ? "apple-local" : "wispr-flow"),
              shortcut == nil || (shortcut?["flags"] as? UInt64 == chord.rawValue && shortcut?["key"] == nil),
              try idle() else { throw Failure.preflight }
        let other = Process()
        defer { if other.isRunning { other.terminate() } }
        if mode == "switch" {
            other.executableURL = Bundle.main.executableURL
            other.arguments = ["receiver"]
            try other.run()
            try await pause(900)
        }
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.center()
        window.orderFrontRegardless()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(field)
        NSApp.activate(ignoringOtherApps: true)
        try await pause(900)
        try check()
        guard try idle() else { throw Failure.busy }

        let version = board.changeCount
        let saved = try (board.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                guard let data = item.data(forType: type), copy.setData(data, forType: type)
                else { throw Failure.clipboard }
            }
            return copy
        }
        guard version == board.changeCount else { throw Failure.clipboard }
        ownedClipboard.insert(sentinel)
        defer {
            // Never overwrite an unrelated copy, including an image or a file.
            let count = board.changeCount
            if let value = board.string(forType: .string), ownedClipboard.contains(value),
               board.changeCount == count {
                board.clearContents()
                if !saved.isEmpty && !board.writeObjects(saved) { print("Clipboard restore failed") }
            } else {
                print("Clipboard changed independently or could not be attributed. Left untouched.")
            }
        }
        board.clearContents()
        guard board.setString(sentinel, forType: .string) else { throw Failure.clipboard }
        let sequence = mode == "silentFirst" || mode == "spokenFirst"
        if sequence || mode == "pair" {
            try await take(early: mode == "pair", silent: mode == "silentFirst", controlFirst: false)
        }
        try await take(early: false, silent: mode == "silent" || mode == "spokenFirst",
                       controlFirst: mode == "control" || sequence, other: other)
        if mode != "apple" { try await independentDictation() }
        print(mode, "PASS")
    }

    static func independentDictation() async throws {
        try check()
        guard try idle() else { throw Failure.busy }
        let before = try folders()
        field.string = ""
        try post(63, .maskSecondaryFn)
        do {
            try await pause(600)
            try await say()
            try post(63, [])
        } catch {
            // The scratch field may lose focus during speech. Balance only
            // our private modifier. Never type a character into a new app.
            let up = CGEvent(keyboardEventSource: source, virtualKey: 63, keyDown: false)
            up?.type = .flagsChanged
            up?.flags = []
            up?.post(tap: .cghidEventTap)
            throw error
        }
        for _ in 0..<100 {
            try await pause(50)
            try check()
            if !field.string.isEmpty { break }
        }
        try await pause(1200)
        try check()
        guard try idle(), field.string.lowercased().components(separatedBy: "purple").count == 2,
              !field.string.contains(heading), try folders() == before else { throw Failure.missingResult }
        print("independent Fn passed")
    }

    static func releaseChord() throws {
        try post(63, .maskControl)
        try post(59, [])
    }

    static func verifyNoDelivery(since before: Set<String>) async throws {
        try await pause(3000)
        try check()
        guard try idle(), try folders() == before, field.string.isEmpty, field.pastes == 0,
              board.string(forType: .string) == sentinel else { throw Failure.cancelledTake }
    }

    static func take(early: Bool, silent: Bool, controlFirst: Bool, other: Process? = nil) async throws {
        let before = try folders()
        if retryGap != nil || mode == "slipOnly" {
            try post(63, .maskSecondaryFn)
            try await pause(100)
            try post(59, chord)
            try await pause(40)
            try releaseChord()
            guard let retryGap else { return try await verifyNoDelivery(since: before) }
            try await pause(retryGap - 40)
        }
        if ["selection", "draft", "edit"].contains(mode) {
            field.string = "I found the issue in the menu."
            field.setSelectedRange(NSRange(location: field.string.utf16.count, length: 0))
        }
        var prefix = field.string
        let priorPastes = field.pastes
        let replay = mode == "delayed"
        let quick = ["handsfree", "clickStop", "typing", "switch", "writing"].contains(mode)
        let handsFree = replay || quick || mode == "locked"
        try post(controlFirst ? 59 : 63, controlFirst ? .maskControl : .maskSecondaryFn)
        try await pause(replay ? 788 : retryGap != nil ? 40 : 170)
        let pressed = ContinuousClock.now
        try post(controlFirst ? 63 : 59, chord)
        if replay {
            try await say("Show me the blue sky.")
            try await Task.sleep(until: pressed + .milliseconds(8536), clock: .continuous)
        } else {
            try await pause(quick ? 90 : 650)
        }
        if handsFree {
            try post(49, chord, .keyDown)
            try post(49, chord, .keyUp)
            try await pause(replay ? 79 : quick ? 15 : 200)
            try releaseChord()
            if !quick {
                try await say("Look at the green grass.")
                if replay { try await Task.sleep(until: pressed + .seconds(17), clock: .continuous) }
                else { try await pause(31000) }
            }
        }
        if mode == "typing" {
            for index in 0..<24 {
                try await mouse(.mouseMoved, x: CGFloat(50 + index * 20), flags: [])
                let shift = index.isMultiple(of: 2)
                let flags: CGEventFlags = shift ? .maskShift : []
                if shift { try post(56, flags) }
                try post(0, flags, .keyDown)
                try post(0, flags, .keyUp)
                if shift { try post(56, []) }
                prefix += shift ? "A" : "a"
            }
            try await pause(150)
            guard field.string == prefix, try folders() == before else { throw Failure.cancelledTake }
        }
        var needsStop = ["switch", "writing", "typing"].contains(mode)
        defer {
            if needsStop, (try? check()) != nil, (try? folders()) == before {
                try? post(53, [], .keyDown)
                try? post(53, [], .keyUp)
            }
        }
        if mode == "switch", let other {
            do { try await visitOtherApp(other) }
            catch {
                if NSWorkspace.shared.frontmostApplication?.processIdentifier == other.processIdentifier {
                    NSApp.activate(ignoringOtherApps: true)
                    try await pause(400)
                }
                throw error
            }
        }
        if mode == "writing" {
            // Space, backspace, cursor movement, Shift-Return and Command-Right.
            for (key, flags): (CGKeyCode, CGEventFlags) in [
                (0, []), (49, []), (11, []), (51, []), (123, []), (8, []),
                (124, .maskCommand), (36, .maskShift), (2, [])
            ] {
                try post(key, flags, .keyDown)
                try post(key, flags, .keyUp)
                try await pause(60)
            }
            prefix += "ac \nd"
            guard field.string == prefix else { throw Failure.cancelledTake }
        }
        let request: (String, String) = switch mode {
        case "displays": ("Watch the pointer circle the middle of each screen.", "pointer")
        case "list": ("Make a numbered list. First, review the calendar. Second, fix the navigation. Third, send the report.", "navigation")
        case "switch": ("When I open the calendar, the sidebar disappears. Can you fix that?", "calendar")
        case "writing": ("Keep this paragraph, but move the last sentence to the top.", "paragraph")
        case "mouse": ("The orange circle jumps when I drag it to the right.", "circle")
        case "typing": ("Why does the search box lose focus when I type?", "search")
        case "selection": ("Replace the selected text with a shorter description.", "selected")
        case "edit": ("Please keep my changes to the headline.", "headline")
        default: ("Make the purple button bigger.", "purple")
        }
        if !silent { try await say(request.0) }
        if replay { try await Task.sleep(until: pressed + .milliseconds(20262), clock: .continuous) }
        if mode == "cancel" {
            try post(53, chord, .keyDown)
            try post(53, chord, .keyUp)
            try releaseChord()
            return try await verifyNoDelivery(since: before)
        }
        if mode == "locked" {
            try post(59, .maskControl)
            try await pause(100)
        }
        if mode == "displays" {
            guard NSScreen.screens.count > 1 else { throw Failure.preflight }
            let prior = NSEvent.mouseLocation
            func move(to point: CGPoint) throws {
                try check()
                let location = CGPoint(x: point.x, y: CGDisplayBounds(CGMainDisplayID()).height - point.y)
                guard let event = CGEvent(mouseEventSource: source, mouseType: .mouseMoved,
                                          mouseCursorPosition: location, mouseButton: .left) else { throw Failure.pointer }
                event.flags = chord
                event.post(tap: .cghidEventTap)
            }
            defer { try? move(to: prior) }
            for screen in NSScreen.screens {
                for step in 0...60 {
                    let a = Double(step) * .pi / 30
                    try move(to: CGPoint(x: screen.frame.midX + 120 * cos(a), y: screen.frame.midY + 120 * sin(a)))
                    try await pause(20)
                }
            }
        }
        if mode == "mouse" { try await drag() }
        let start = ContinuousClock.now
        if mode == "clickStop" { try await clickStop() }
        else if handsFree { try post(63, mode == "locked" ? chord : .maskSecondaryFn) }
        if mode == "mouse" {
            try post(63, .maskControl)
            for step in 1...20 {
                try await mouse(.leftMouseDragged, x: CGFloat(290 + step * 12), flags: .maskControl)
            }
            try await mouse(.leftMouseUp, x: 530, flags: .maskControl)
            try post(59, [])
            print("left", pad.left, "up", pad.up, "right", pad.right, "drag", pad.drags, "modified", pad.modified, "end", pad.position)
            guard pad.left == 2, pad.up == 2, pad.right == 1, pad.drags > 1, !pad.modified,
                  abs(pad.position - 530) < 2 else { throw Failure.pointer }
        } else if replay || (quick && mode != "clickStop") { try post(63, []) } else if mode != "clickStop" { try releaseChord() }

        needsStop = false
        if mode == "selection" {
            try await pause(120)
            try check()
            field.selectAll(nil)
        }
        if mode == "edit" {
            try await pause(100)
            try check()
            field.insertText(" Keep this edit.", replacementRange: field.selectedRange())
        }
        let copyOnly = ["off", "selection", "edit"].contains(mode)
        var delivered: Duration?
        while ContinuousClock.now < start + .seconds(10) {
            try check()
            let value = board.string(forType: .string) ?? ""
            let added = String(field.string.dropFirst(prefix.count))
            if value.contains(heading), (copyOnly || added == value), value != prefix {
                delivered = delivered ?? start.duration(to: .now)
                if early || start.duration(to: .now) >= .seconds(3) { break }
            }
            try await pause(15)
        }
        try check()
        guard let delivered, let value = board.string(forType: .string),
              let folder = value.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "/").last.map(String.init),
              try folders().subtracting(before) == [folder] else { throw Failure.missingResult }
        let url = root.appending(path: folder)
        if mode == "mouse" {
            struct Events: Decodable {
                struct Click: Decodable { let button: Int; let down: Bool }
                let clicks: [Click]
                let strokes: [Stroke]
                struct Stroke: Decodable { let points: [Sample] }
                struct Sample: Decodable { let x: Double }
            }
            let events = try JSONDecoder().decode(Events.self, from: Data(contentsOf: url.appending(path: "data/events.json")))
            guard events.clicks.map(\.button) == [0, 0, 1, 1, 0],
                  events.clicks.map(\.down) == [true, false, true, false, true],
                  events.strokes.contains(where: { $0.points.count > 3 }) else { throw Failure.pointer }
        }
        if mode == "displays" {
            struct Sample: Decodable { let display: UInt32; let x, y, width, height: Double }
            struct Ink: Decodable { let points: [Sample] }
            struct Motion: Decodable { let strokes: [Ink] }
            let strokes = try JSONDecoder().decode(Motion.self, from: Data(contentsOf: url.appending(path: "data/events.json"))).strokes
            let points = strokes.filter { $0.points.count > 3 }.flatMap(\.points)
            let displays = Set(points.map(\.display))
            print("drawn displays", displays.count, "points", points.count)
            guard displays.count == NSScreen.screens.count,
                  points.allSatisfy({ $0.x >= 0 && $0.y >= 0 && $0.x < $0.width && $0.y < $0.height })
            else { throw Failure.pointer }
        }
        struct Transcript: Decodable { let text: String; let engine: String? }
        let transcript = try JSONDecoder().decode(Transcript.self, from: Data(contentsOf: url.appending(path: "data/transcript.json")))
        let expected = (transcript.text.isEmpty ? "" : transcript.text + "\n") + heading + folder + " "
        guard value == expected else { throw Failure.clipboard }
        ownedClipboard.insert(expected)
        guard field.string == prefix + (mode == "edit" ? " Keep this edit." : copyOnly ? "" : expected),
              field.pastes == priorPastes + (copyOnly ? 0 : 1) else { throw Failure.duplicate }
        if !silent {
            let words = transcript.text.lowercased()
            guard words.contains(request.1), !replay || (words.contains("blue") && words.contains("green"))
            else { throw Failure.missingResult }
            guard transcript.engine == (["apple","local"].contains(mode) ? "apple-local" : "wispr-flow")
            else { throw Failure.wrongEngine }
        } else if !transcript.text.isEmpty { throw Failure.missingResult }
        let expectedLength = Double(pressed.duration(to: start).components.attoseconds) / 1e18
            + Double(pressed.duration(to: start).components.seconds)
        try await verifyMedia(url.appending(path: "recording.mp4"), expectedLength: expectedLength)
        guard try idle() else { throw Failure.busy }
        print(mode, "delivery", delivered, "media seconds", expectedLength, "engine", transcript.engine ?? "none")
    }

    nonisolated static func verifyMedia(_ url: URL, expectedLength: Double) async throws {
        let movie = AVURLAsset(url: url)
        for type in [AVMediaType.video, .audio] {
            guard let track = try await movie.loadTracks(withMediaType: type).first else { throw Failure.badMedia }
            let range = try await track.load(.timeRange)
            guard abs(range.duration.seconds - expectedLength) < 1 else { throw Failure.badMedia }
        }
    }
}
