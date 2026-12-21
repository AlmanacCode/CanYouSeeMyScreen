import AppKit
import Transcription

@MainActor func pair(field: NSTextView) async throws {
    let engine = WisprFlow()
    func speak(_ color: String) async throws {
        try await Task.sleep(for: .milliseconds(600))
        let say = Process()
        say.executableURL = URL(fileURLWithPath: "/usr/bin/say")
        say.arguments = ["Move the \(color) button below the form."]
        try say.run()
        while say.isRunning { try await Task.sleep(for: .milliseconds(50)) }
        try await Task.sleep(for: .milliseconds(400))
    }
    let first = try await engine.start()
    try await speak("purple")
    let stop = ContinuousClock.now
    async let result = first.finish()
    try await Task.sleep(until: stop + .seconds(1), clock: .continuous)
    guard NSApp.isActive else { return }
    print("gap", stop.duration(to: .now))
    let second = try await engine.start()
    try await speak("orange")
    let b = try await second.finish().text.lowercased()
    let a = try await result.text.lowercased()
    print("pair", a.contains("purple"), !a.contains("orange"), b.contains("orange"),
          !b.contains("purple"), "field", field.string.count)
}
