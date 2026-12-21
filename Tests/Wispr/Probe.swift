import Shortcut
import AppKit
import Transcription
import Recording
import Speech

@main @MainActor struct Probe {
    static func main() {
        let app = NSApplication.shared
        Task { @MainActor in
            do { try await run() } catch { print(error) }
            NSApp.terminate(nil)
        }
        app.run()
    }

    static func run() async throws {
        let app = NSApplication.shared
        let guardMonitor = ShortcutMonitor { _, _ in }
        guardMonitor.canStart = { false }
        guardMonitor.filterPaste = WisprFlow.filterPaste
        guardMonitor.onFunctionDown = WisprFlow.nextGesture
        guard guardMonitor.start() else { throw FlowFailure.noPasteGuard }
        defer { guardMonitor.stop() }
        if CommandLine.arguments.contains("timing") { try await timing(); return }
        app.setActivationPolicy(.regular)
        let window = NSWindow(contentRect: NSRect(x: 0,y: 0,width: 480,height: 180),styleMask: [.titled],backing: .buffered,defer: false)
        let field = NSTextView(frame: window.contentView!.bounds)
        window.contentView = field
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(field)
        app.activate(ignoringOtherApps: true)
        let menu = NSMenu()
        let edit = menu.addItem(withTitle: "Edit", action: nil, keyEquivalent: "")
        edit.submenu = NSMenu(title: "Edit")
        edit.submenu?.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        app.mainMenu = menu
        let board = NSPasteboard.general
        let saved = (board.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types { if let data = item.data(forType: type) { copy.setData(data, forType: type) } }
            return copy
        }
        defer { board.clearContents(); if !saved.isEmpty { board.writeObjects(saved) } }
        print("Speech",SFSpeechRecognizer.authorizationStatus().rawValue)
        try await Task.sleep(for:.seconds(2))
        guard app.isActive else { print("focus missing"); return }
        if CommandLine.arguments.contains("adjacent") { try await Branch.adjacent(field); return }
        if CommandLine.arguments.contains("branch") { try await Branch.probe(field); return }
        #if INTEGRATION
        if CommandLine.arguments.contains("integration") {
            try await integration(field: field)
            return
        }
        #endif
        if CommandLine.arguments.contains("pair") {
            try await pair(field: field)
            return
        }
        if CommandLine.arguments.contains("alignment") {
            try await alignment(field: field)
            return
        }
        if CommandLine.arguments.contains("gesture") {
            try await Gesture().run(seconds: Int(CommandLine.arguments.last!)!, field: field)
            return
        }
        let phrases = [
            "Move the purple button below the login form.",
            "Cache the orange icon in the React component.",
            "Use a blue border on the Swift view.",
            "Rename the green variable in TypeScript.",
            "Check the yellow warning in the console.",
            "Remove the silver shadow from the toolbar.",
            "Add a pink background to the modal.",
            "Sort the red labels by timestamp.",
            "Delete the black circle from the canvas.",
            "Make the white navigation bar sticky.",
            "Show the copper badge in the sidebar.",
            "Put the golden button above the search field.",
            "Change the violet link to a button.",
            "Make the brown footer a little taller.",
            "Show the teal logo on the home page.",
            "Hide the gray spinner after loading.",
            "Use a coral background for this card.",
            "Align the navy header with the table.",
            "Center the ruby icon in the menu.",
            "Open the amber tab in the browser.",
            "", "Cancel the lavender edit halfway through."
        ]
        let engine = WisprFlow()
        let count = Int(CommandLine.arguments.last ?? "") ?? 1
        for (index, phrase) in phrases.prefix(count).enumerated() {
            guard app.isActive else { print("focus lost"); return }
            let take = try await engine.start()
            try await Task.sleep(for:.milliseconds(600))
            if !phrase.isEmpty {
                let say = Process()
                say.executableURL = URL(fileURLWithPath:"/usr/bin/say")
                say.arguments = ["-r","174",phrase]
                try say.run()
                if index == 21 {
                    try await Task.sleep(for:.seconds(2))
                    if say.isRunning { say.terminate() }
                }
                while say.isRunning { try await Task.sleep(for:.milliseconds(50)) }
            } else { try await Task.sleep(for:.seconds(2)) }
            try await Task.sleep(for:.milliseconds(400))
            let publication = RecordingPaste(board)
            let before = board.changeCount
            let stop = Date()
            var changes = [Double]()
            let monitor = Task {
                var previous = before
                while !Task.isCancelled {
                    if board.changeCount != previous {
                        changes.append(-stop.timeIntervalSinceNow)
                        previous = board.changeCount
                    }
                    do { try await Task.sleep(for:.milliseconds(4)) } catch { return }
                }
            }
            var text = ""
            if index == 21 { await take.cancel() }
            else {
                do { text = try await take.finish().text }
                catch { print("failure",error) }
            }

            let delay = -stop.timeIntervalSinceNow
            let paste = Library.paste(text,folder:URL.homeDirectory.appending(path:"Movies/CanYouSeeMyScreen/test-\(index)"))
            if index != 21 {
                try publication.publish(paste, dictation: text, attemptedAt: engine.attemptedAt, flow: engine)
            }
            try await Task.sleep(for:.seconds(3))
            monitor.cancel()
            let expected = Set(phrase.lowercased().split(whereSeparator:{!$0.isLetter}))
            let actual = Set(text.lowercased().split(whereSeparator:{!$0.isLetter}))
            print(index+1, expected.subtracting(actual).count, actual.subtracting(expected).count,
                  text.count, delay, changes, field.string.count, board.string(forType:.string)==paste)
        }
    }
}
