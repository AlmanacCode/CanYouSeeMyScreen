import AppKit
import Recording
import Shortcut

@MainActor func integration(field: NSTextView) async throws {
    let coordinator = Coordinator()
    let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
    coordinator.root = root
    defer {
        do { try FileManager.default.removeItem(at: root) }
        catch { print("cleanup", error) }
    }
    coordinator.report = { print($0) }
    coordinator.mount()
    try await coordinator.prepare()
    coordinator.onTranscribing = { print("transcribing", $0) }
    coordinator.handle(.warm)
    Branch.post(63, .maskSecondaryFn)
    try await Branch.pause(170)
    Branch.post(59, [.maskSecondaryFn, .maskControl])
    coordinator.handle(.down)
    try await Task.sleep(for: .seconds(1))
    let say = Process()
    say.executableURL = URL(fileURLWithPath: "/usr/bin/say")
    say.arguments = ["Make the purple button bigger."]
    try say.run()
    while say.isRunning { try await Task.sleep(for: .milliseconds(50)) }
    try await Task.sleep(for: .milliseconds(400))
    let stop = ContinuousClock.now
    Branch.post(63, .maskControl)
    Branch.post(59, [])
    coordinator.handle(.up)
    while coordinator.phase == .finishing && stop.duration(to: .now) < .seconds(10) {
        try await Task.sleep(for: .milliseconds(10))
    }
    let elapsed = stop.duration(to: .now)
    try await Task.sleep(for: .seconds(3))
    guard let folder = try Reader().list(root: root).first else { print("no folder"); return }
    let take = try Reader().read(folder)
    let text = take.transcript.text
    print("integrated", take.transcript.engine ?? "none", text.lowercased().contains("purple"),
          "field", field.string.count, "clipboard", NSPasteboard.general.string(forType: .string)
            == Library.paste(text, folder: folder), "elapsed", elapsed)
}
