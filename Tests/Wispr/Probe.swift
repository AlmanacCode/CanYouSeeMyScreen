import AppKit

@main @MainActor struct Probe {
    static let board = NSPasteboard.general
    static let field = NSTextView(frame: NSRect(x: 0, y: 0, width: 720, height: 400))
    static let source = CGEventSource(stateID: .privateState)
    static let flow = "com.electron.wispr-flow"
    static let dev = "dev.almanac.cysms.dev"
    static let mode = CommandLine.arguments[1]
    static var retryGap: Int? {
        guard mode.hasPrefix("slip"), mode != "slipOnly" else { return nil }
        return Int(mode.dropFirst(4)) ?? 300
    }

    enum Failure: Error { case focus, clipboard, busy, missingResult }

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let window = NSWindow(contentRect: field.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = field
        window.level = .floating
        window.title = "Scratch paste target"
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
                print("FAILED", error)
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
        let down = type == .flagsChanged ? flags.contains(key == 63 ? .maskSecondaryFn : .maskControl) : type == .keyDown
        let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down)!
        event.flags = flags
        event.type = type
        event.post(tap: .cghidEventTap)
    }

    static func say() async throws {
        try check()
        let say = Process()
        say.executableURL = URL(filePath: "/usr/bin/say")
        say.arguments = ["-r", "220", "Make the purple button bigger."]
        try say.run()
        while say.isRunning { try await pause(40) }
        try await pause(260)
    }

    static func running(_ id: String) -> NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: id).first
    }

    static func quit(_ id: String) async throws {
        guard let app = running(id) else { return }
        app.terminate()
        for _ in 0..<80 {
            if app.isTerminated { return }
            try await pause(50)
        }
        throw Failure.busy
    }

    static func idle() throws -> Bool {
        let config = URL.homeDirectory.appending(path: "Library/Application Support/Wispr Flow/config.json")
        let data = try Data(contentsOf: config)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let prefs = json?["prefs"] as? [String: Any]
        return prefs?["activeDictationSession"] is NSNull
    }

    static func run(_ window: NSWindow) async throws {
        guard try idle() else { throw Failure.busy }
        let saved = try (board.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                guard let data = item.data(forType: type), copy.setData(data, forType: type)
                else { throw Failure.clipboard }
            }
            return copy
        }
        defer {
            board.clearContents()
            if !saved.isEmpty { board.writeObjects(saved) }
        }
        try await quit(dev)
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        let defaults = UserDefaults(suiteName: dev)!
        let original = defaults.object(forKey: "autoPaste")
        defaults.set(mode != "off", forKey: "autoPaste")
        defaults.synchronize()
        defer {
            defaults.set(original, forKey: "autoPaste")
            defaults.synchronize()
        }
        config.arguments = ["-transcriptionEngine", mode == "local" ? "apple-local" : "wispr-flow"]
        _ = try await NSWorkspace.shared.openApplication(
            at: URL.homeDirectory.appending(path: "Applications/Can You See My Screen Dev.app"), configuration: config)
        try await pause(1200)
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(field)
        NSApp.activate(ignoringOtherApps: true)
        try await pause(500)
        try check()
        guard let flowURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: flow) else { throw Failure.busy }
        if mode == "apple" {
            try await quit(flow)
            try await pause(1800)
        }
        defer {
            if running(flow) == nil { NSWorkspace.shared.open(flowURL) }
        }
        board.clearContents()
        board.setString("scratch sentinel", forType: .string)
        field.string = ""
        let sequence = mode == "silentFirst" || mode == "spokenFirst"
        if sequence || mode == "pair" {
            try await take(early: mode == "pair", silent: mode == "silentFirst", controlFirst: false)
        }
        try await take(early: false, silent: mode == "silent", controlFirst: mode == "control" || sequence)
        if sequence {
            let content = board.string(forType: .string) ?? ""
            guard content.lowercased().components(separatedBy: "purple").count == 2,
                  let folder = content.split(separator: "/").last,
                  field.string.hasSuffix("/" + folder + "/") else { throw Failure.missingResult }
        }
        if mode == "apple" {
            let launch = NSWorkspace.OpenConfiguration()
            launch.activates = false
            _ = try await NSWorkspace.shared.openApplication(at: flowURL, configuration: launch)
            try await pause(3500)
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(field)
            NSApp.activate(ignoringOtherApps: true)
            try await pause(500)
        }
        try check()
        field.string = ""
        try post(63, .maskSecondaryFn)
        try await pause(600)
        try await say()
        try post(63, [])
        for _ in 0..<60 {
            if !field.string.isEmpty { break }
            try await pause(50)
        }
        try await pause(1200)
        try check()
        print("fn-alone", field.string.debugDescription, "idle", try idle())
        guard try idle(), field.string.lowercased().contains("purple") else { throw Failure.busy }
    }

    static func take(early: Bool, silent: Bool, controlFirst: Bool) async throws {
        if retryGap != nil || mode == "slipOnly" {
            try post(63, .maskSecondaryFn)
            try await pause(100)
            try post(59, [.maskControl, .maskSecondaryFn])
            try await pause(40)
            try post(63, .maskControl)
            try post(59, [])
            guard let retryGap else {
                try await pause(3000)
                try check()
                let untouched = board.string(forType: .string) == "scratch sentinel"
                print("slipOnly fieldChars", field.string.count, "clipboard unchanged", untouched, "idle", try idle())
                guard try idle(), untouched, field.string.isEmpty else { throw Failure.missingResult }
                return
            }
            try await pause(retryGap - 40)
        }
        let prefix = field.string
        try post(controlFirst ? 59 : 63, controlFirst ? .maskControl : .maskSecondaryFn)
        try await pause(retryGap != nil ? 40 : 170)
        try post(controlFirst ? 63 : 59, [.maskControl, .maskSecondaryFn])
        try await pause(650)
        if mode == "locked" {
            try post(49, [.maskControl, .maskSecondaryFn], .keyDown)
            try post(49, [.maskControl, .maskSecondaryFn], .keyUp)
            try await pause(200)
            try post(63, .maskControl)
            try post(59, [])
            try await say()
            try await pause(31000)
        }
        if !silent { try await say() }
        if mode == "locked" {
            try post(59, .maskControl)
            try await pause(100)
            try post(63, [.maskControl, .maskSecondaryFn])
        }
        if mode == "cancel" {
            try post(53, [.maskControl, .maskSecondaryFn], .keyDown)
            try post(53, [.maskControl, .maskSecondaryFn], .keyUp)
        }
        let start = Date()
        try post(63, .maskControl)
        try post(59, [])
        var words: Int?
        var line: Int?
        let sequence = mode == "silentFirst" || mode == "spokenFirst"
        while Date().timeIntervalSince(start) < 3 + (sequence ? Double(line ?? 0) / 1000 : 0) {
            try check()
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            let added = String(field.string.dropFirst(prefix.count))
            if words == nil && added.lowercased().contains("purple") { words = ms }
            if line == nil && added.contains("Here's my screen recording:") { line = ms }
            if early, line != nil, board.string(forType: .string)?.contains("purple") == true {
                Task {
                    try await pause(3000 - ms)
                    print("pair first board at 3s", (board.string(forType: .string) ?? "").debugDescription)
                }
                break
            }
            try await pause(8)
        }
        print(mode, "wordsMs", words ?? -1, "lineMs", line ?? -1, "field", field.string.debugDescription,
              "board", (board.string(forType: .string) ?? "").debugDescription)
        if retryGap != nil {
            guard line != nil, field.string.lowercased().components(separatedBy: "purple").count == 2,
                  board.string(forType: .string)?.contains("Here's my screen recording:") == true
            else { throw Failure.missingResult }
        }
    }
}
