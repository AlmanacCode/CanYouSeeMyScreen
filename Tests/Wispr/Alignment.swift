import AppKit
import Transcription

// Replay the same ten fixtures as the original on-device recognizer benchmark.
@MainActor func alignment(field: NSTextView) async throws {
    let root = URL(fileURLWithPath: "spikes/foundations/speech", isDirectory: true)
    let log = try String(contentsOf: root.appending(path: "results/run1-full.txt"), encoding: .utf8)
    let clips = log.components(separatedBy: "\n== ").dropFirst()
    let engine = WisprFlow()
    for (index, clip) in clips.enumerated() {
        guard NSApp.isActive, let filename = clip.split(separator: " ").first,
              let apple = clip.components(separatedBy: "\nFINAL: ").last?.split(separator: "\n").first
        else { return }
        let take = try await engine.start()
        try await Task.sleep(for: .milliseconds(600))
        let player = Process()
        player.executableURL = URL(fileURLWithPath: "/usr/bin/afplay")
        player.arguments = [root.appending(path: "audio").appending(path: String(filename)).path]
        try player.run()
        while player.isRunning { try await Task.sleep(for: .milliseconds(50)) }
        try await Task.sleep(for: .milliseconds(450))
        let wispr = try await take.finish().text
        let start = ContinuousClock.now
        let source = apple.lowercased().split { !$0.isLetter && !$0.isNumber }
        let target = wispr.lowercased().split { !$0.isLetter && !$0.isNumber }
        let missing = target.difference(from: source).insertions.count
        print(index+1, missing, target.count, start.duration(to: .now), field.string.count)
    }
}
