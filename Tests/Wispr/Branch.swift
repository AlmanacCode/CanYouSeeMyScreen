import AppKit
@testable import Transcription
import Recording

@MainActor enum Branch {
    static func post(_ key: CGKeyCode, _ flags: CGEventFlags, _ type: CGEventType = .flagsChanged) {
        let e = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: type != .keyUp)!
        e.type = type
        e.flags = flags
        e.post(tap: .cghidEventTap)
    }
    static func pause(_ ms: Int) async throws { try await Task.sleep(for: .milliseconds(ms)) }
    static func active() throws -> String? { try FlowPreferences.read().activeDictationSession?.uuid }
    static func speak(_ text: String) async throws {
        let say = Process()
        say.executableURL = URL(fileURLWithPath: "/usr/bin/say")
        say.arguments = ["-r","200",text]
        try say.run()
        while say.isRunning { try await pause(35) }
    }

    static func probe(_ field: NSTextView) async throws {
        let board = NSPasteboard.general
        let mode = CommandLine.arguments[2]
        for i in 0..<Int(CommandLine.arguments[3])! {
            guard NSApp.isActive, try active() == nil else { print("busy or focus lost"); return }
            field.string = ""
            let seed = UUID().uuidString
            board.clearContents()
            board.setString(seed, forType: .string)
            let start = Date()
            let control = mode == "control"
            post(control ? 59 : 63, control ? .maskControl : .maskSecondaryFn)
            try await pause(CommandLine.arguments.count > 4 ? Int(CommandLine.arguments[4])! : 550)
            let id = try active()
            if mode == "solo" || mode == "busy" {
                if mode == "busy" {
                    do {
                        let take = try await WisprFlow().start()
                        await take.cancel()
                        print("unexpected acquisition")
                    } catch { print("busy check", error) }
                }
                try await speak("Make the purple button bigger.")
                try await pause(250)
                post(63,[])
                try await pause(2000)
                print(mode,i,id != nil,field.string.lowercased().contains("purple"),
                      board.string(forType:.string)==seed,try active()==nil)
                continue
            }
            post(control ? 63 : 59, [.maskSecondaryFn,.maskControl])
            let engine = WisprFlow(firstFn: control ? nil : start)
            let take = try await engine.start()
            let owned = try active()
            try await pause(350)
            let paste = RecordingPaste(board)
            if mode == "locked" {
                async let phrase: Void = speak("Purple button orange menu")
                try await pause(625)
                engine.lock()
                try await pause(100)
                post(59,.maskSecondaryFn)
                post(63,[])
                try await phrase
                print("same", try active()==owned)
            } else {
                try await speak("Purple button")
            }
            try await pause(220)
            let stop = ContinuousClock.now
            if mode == "cancel" {
                post(123,[.maskSecondaryFn,.maskControl],.keyDown)
                post(123,[.maskSecondaryFn,.maskControl],.keyUp)
            }
            if mode != "locked" {
                if mode == "fnUp" { post(63,.maskControl); post(59,[]) }
                else { post(59,.maskSecondaryFn); post(63,[]) }
            }
            if mode == "cancel" {
                await take.cancel()
                try await pause(1800)
                print(mode,i,field.string.count,board.string(forType:.string)==seed,try active()==nil)
                continue
            }
            let history = try await Task.detached { try WisprHistory() }.value
            var arrival: ContinuousClock.Instant?
            let timing = Task {
                while !Task.isCancelled, let owned {
                    if try await history.text(for: owned) != nil {
                        arrival = .now
                        return
                    }
                    try await pause(2)
                }
            }
            defer { timing.cancel() }
            do {
                let result = try await take.finish()
                let text = result.text.lowercased()
                let value = Library.paste(result.text,folder: URL(fileURLWithPath:"/test-\(i)"))
                try paste.publish(value,dictation: result.text, attemptedAt: engine.attemptedAt, flow: engine)
                let elapsed = stop.duration(to:.now)
                let count = board.changeCount
                var gap: Duration = .zero
                var restored: ContinuousClock.Instant?
                let end = ContinuousClock.now + .seconds(3)
                while .now < end {
                    if board.changeCount != count {
                        if board.string(forType:.string) != value && restored == nil { restored = .now }
                        if let restored, board.string(forType:.string)==value { gap = restored.duration(to:.now); break }
                    }
                    try await pause(2)
                }
                try await Task.sleep(until:end,clock:.continuous)
                print(mode,i, text.contains("purple") && (mode != "locked" || text.contains("orange")),
                      field.string.count,board.string(forType:.string)==value,try active()==nil,
                      elapsed,gap,board.changeCount-count,arrival.map { stop.duration(to:$0) } ?? .zero)
            } catch { print(mode,i,error,field.string.count,try active()==nil) }
        }
    }
}
