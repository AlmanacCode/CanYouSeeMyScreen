import Capture
import Foundation

@MainActor func lifecycle(in root: URL) async throws {
    let recorder = Recorder(settings: Settings())
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let original = try FileManager.default.contentsOfDirectory(atPath: root.path).count
    for seconds in [0.0, 0.1] {
        try await recorder.prepare()
        try await recorder.start(in: root)
        try await Task.sleep(for: .seconds(seconds))
        do {
            _ = try await recorder.stop(minimumDuration: 0.4)
            throw CaptureError.writerFailed
        } catch CaptureError.empty {
            let current = try FileManager.default.contentsOfDirectory(atPath: root.path).count
            guard original == current else { throw CaptureError.writerFailed }
            print("stop immediately or after \(Int(seconds * 1000)) ms: empty, no folder left")
        }
    }
    for _ in 0..<2 {
        try await recorder.prepare()
        try await recorder.start(in: root)
        do {
            try await recorder.start(in: root)
            throw CaptureError.writerFailed
        } catch CaptureError.busy {
            print("duplicate start: busy")
        }
        try await Task.sleep(for: .milliseconds(700))
        let url = try await recorder.stop()
        let bytes = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard bytes > 0 else { throw CaptureError.writerFailed }
        print("sequential recording: \(bytes) bytes")
    }
}
