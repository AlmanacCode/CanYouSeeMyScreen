import CoreGraphics
import CoreMedia
import ScreenCaptureKit

@MainActor func snapshotProbe() async throws {
    let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
    guard let display = content.displays.first(where: { $0.displayID == CGMainDisplayID() }) else { return }
    let filter = SCContentFilter(display: display, excludingWindows: [])
    let config = SCStreamConfiguration()
    config.width = 1920
    config.height = 1080
    config.preservesAspectRatio = true
    config.showsCursor = true
    for _ in 0..<3 {
        let start = DispatchTime.now().uptimeNanoseconds
        let hasImage: Bool = try await withCheckedThrowingContinuation { continuation in
            SCScreenshotManager.captureSampleBuffer(contentFilter: filter, configuration: config) { sample, error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume(returning: sample?.imageBuffer != nil) }
            }
        }
        print("snapshotMs=\(Spike.elapsed(start)) hasImage=\(hasImage)")
    }
}
