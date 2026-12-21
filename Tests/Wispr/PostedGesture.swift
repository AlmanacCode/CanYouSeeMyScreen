import AppKit
import Shortcut
import Transcription

@MainActor final class Gesture {
    private let source = CGEventSource(stateID: .privateState)
    private var events = [ShortcutEvent]()
    private lazy var monitor = ShortcutMonitor { [weak self] event, _ in self?.events.append(event) }

    private func post(_ key: CGKeyCode, _ flags: CGEventFlags, type: CGEventType = .flagsChanged) {
        let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: type != .keyUp)!
        event.type = type
        event.flags = flags
        event.post(tap: .cghidEventTap)
    }

    private func chord() async throws {
        post(59, .maskControl)
        try await Task.sleep(for: .milliseconds(170))
        post(63, [.maskSecondaryFn, .maskControl])
        try await Task.sleep(for: .milliseconds(20))
    }

    private func release() {
        post(63, .maskControl)
        post(59, [])
    }

    func run(seconds: Int, field: NSTextView) async throws {
        monitor.onInput = { input in
            if [.flagsChanged, .keyDown, .keyUp].contains(input.type) {
                print("input", input.type.rawValue, [49,59,63].contains(input.key) ? Int(input.key) : -1, input.flags.rawValue)
            }
        }
        guard monitor.start() else { print("no tap"); return }
        defer { release(); monitor.stop() }
        release()
        try await Task.sleep(for: .milliseconds(250))
        try await chord()
        guard events.last == .down else { print(events); return }
        let engine = WisprFlow()
        async let pending = engine.start()
        let start = ContinuousClock.now
        let locked = seconds > 5
        if locked {
            post(49, [.maskSecondaryFn, .maskControl], type: .keyDown)
            post(49, [.maskSecondaryFn, .maskControl], type: .keyUp)
            release()
        }
        let take = try await pending
        print("initial", events, "flags", CGEventSource.flagsState(.combinedSessionState).rawValue)
        let markers = ["purple", "orange", "blue", "green", "silver", "pink", "yellow"]
        let words = locked ? markers : [markers[0]]
        for (i, word) in words.enumerated() {
            try await Task.sleep(until: start + .seconds(1 + (seconds - 5) * i / 6), clock: .continuous)
            guard NSApp.isActive else { await take.cancel(); print("focus lost"); return }
            let say = Process()
            say.executableURL = URL(fileURLWithPath: "/usr/bin/say")
            say.arguments = ["Move the \(word) button below the form."]
            try say.run()
            while say.isRunning { try await Task.sleep(for: .milliseconds(50)) }
        }
        try await Task.sleep(until: start + .seconds(seconds), clock: .continuous)
        if locked { try await chord() }
        release()
        try await Task.sleep(for: .milliseconds(50))
        print(events, start.duration(to: .now))
        let text = try await take.finish().text.lowercased()
        print("markers", words.map { text.contains($0) }, "field", field.string.count)
    }
}
