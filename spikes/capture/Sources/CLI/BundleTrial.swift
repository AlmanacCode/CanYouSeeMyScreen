import AppKit
import AVFoundation
import Capture
import CoreGraphics

@MainActor func bundleTrial(root: URL) async throws {
    NSApplication.shared.setActivationPolicy(.accessory)
    let report = root.appendingPathComponent("bundle-results.jsonl")
    try Data().write(to: report)
    let handle = try FileHandle(forWritingTo: report)
    defer { try? handle.close() }
    func log(_ row: [String: Any]) throws {
        try handle.write(contentsOf: JSONSerialization.data(withJSONObject: row, options: [.sortedKeys]))
        try handle.write(contentsOf: Data([10]))
    }
    let screen = CGPreflightScreenCaptureAccess()
    let microphone = AVCaptureDevice.authorizationStatus(for: .audio)
    try log(["phase": "preflight", "bundle": Bundle.main.bundleIdentifier ?? "", "screen": screen,
             "microphone": microphone.rawValue, "pid": ProcessInfo.processInfo.processIdentifier])
    guard screen, microphone == .authorized else {
        try log(["phase": "blocked", "screenGrantNeeded": !screen, "microphoneGrantNeeded": microphone != .authorized])
        return
    }

    let payloads = root.appendingPathComponent("bundle-media")
    var settings = Settings()
    settings.microphone = true
    var failures = 0
    for index in 1...55 {
        let seconds = index <= 50 ? 2 : 60
        let recorder = Recorder(settings: settings)
        do {
            try await recorder.prepare()
            try await recorder.start(in: payloads)
            try await Task.sleep(for: .seconds(seconds))
            let url = try await recorder.stop()
            let asset = AVURLAsset(url: url)
            let video = try await asset.loadTracks(withMediaType: .video)
            let audio = try await asset.loadTracks(withMediaType: .audio)
            let duration = try await asset.load(.duration)
            try FileManager.default.removeItem(at: url.deletingLastPathComponent())
            guard !video.isEmpty, !audio.isEmpty, duration.seconds >= Double(seconds) - 0.5 else {
                throw CaptureError.writerFailed
            }
            try log(["phase": "cycle", "cycle": index, "requestedSeconds": seconds,
                     "fileSeconds": duration.seconds, "firstVideoMs": recorder.stats.firstFrameMs ?? -1,
                     "firstMicMs": recorder.stats.firstMicrophoneMs ?? -1, "stopMs": recorder.stats.stopMs ?? -1])
        } catch {
            failures += 1
            let ns = error as NSError
            try log(["phase": "cycle", "cycle": index, "requestedSeconds": seconds,
                     "failureDomain": ns.domain, "failureCode": ns.code, "detail": String(describing: error)])
        }
    }
    try log(["phase": "complete", "cycles": 55, "failures": failures])
}
