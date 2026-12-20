import AppKit
import Capture
import CoreGraphics

@MainActor func windowProbe(in root: URL, dual: Bool = false) async throws {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let screens = NSScreen.screens
    guard let first = screens.first else { throw CaptureError.displayMissing }
    let next = screens.first(where: { $0.frame.width / $0.frame.height > 1.7 }) ?? first
    func id(_ screen: NSScreen) -> UInt32 {
        screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as! UInt32
    }
    func window(_ color: NSColor, screen: NSScreen, x: CGFloat, y: CGFloat, level: NSWindow.Level) -> NSWindow {
        let origin = screen.frame.origin
        let rect = CGRect(x: origin.x + x, y: origin.y + y, width: 144, height: 144)
        let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        window.backgroundColor = color
        window.level = level
        window.orderFrontRegardless()
        return window
    }
    let base = window(.red, screen: first, x: 80, y: 80, level: .floating)
    let pill = window(.green, screen: first, x: 80, y: 80, level: .statusBar)
    let drawing = window(.blue, screen: first, x: 300, y: 80, level: .statusBar)
    let target = window(.magenta, screen: next, x: 80, y: 80, level: .statusBar)
    let motion1 = window(.cyan, screen: first, x: 22, y: 300, level: .floating)
    let motion2 = window(.yellow, screen: next, x: 22, y: 300, level: .floating)
    let firstFrame = first.frame
    let nextFrame = next.frame
    let timer = Timer.scheduledTimer(withTimeInterval: 1 / 60.0, repeats: true) { _ in
        MainActor.assumeIsolated {
            let tick = CGFloat(Int(ProcessInfo.processInfo.systemUptime * 60) % 80)
            motion1.setFrameOrigin(CGPoint(x: firstFrame.minX + 22 + tick, y: firstFrame.minY + 300))
            motion2.setFrameOrigin(CGPoint(x: nextFrame.minX + 22 + tick, y: nextFrame.minY + 300))
        }
    }
    defer {
        timer.invalidate()
        [base, pill, drawing, target, motion1, motion2].forEach { $0.orderOut(nil) }
    }
    try await Task.sleep(for: .milliseconds(200))
    var settings = Settings()
    if dual { settings.comparisonDisplay = id(next) }
    let recorder = Recorder(settings: settings)
    try await recorder.prepare(displayID: id(first), excluding: [UInt32(pill.windowNumber)])
    let cpuStart = clock()
    try await recorder.start(in: root)
    try await Task.sleep(for: .seconds(1))
    if id(first) != id(next) {
        let result = try await recorder.switchDisplay(to: id(next))
        print("filterAckMs=\(result.updateMs) postAckFrameGapMs=\(result.frameGapMs.map(String.init(describing:)) ?? "none")")
    }
    try await Task.sleep(for: .seconds(1))
    let url = try await recorder.stop()
    let cpuMs = Double(clock() - cpuStart) / Double(CLOCKS_PER_SEC) * 1_000
    print("dual=\(dual) cpuMs=\(cpuMs) frames=\(recorder.stats.videoFrames) stopMs=\(recorder.stats.stopMs ?? -1)")
    let points: [[Double]] = [[152, 152], [372, 152]]
    let scale = min(1920 / first.frame.width, 1080 / first.frame.height)
    let ns = min(1920 / next.frame.width, 1080 / next.frame.height)
    for (index, point) in points.enumerated() {
        let x = Int((1920 - first.frame.width * scale) / 2 + point[0] * scale)
        let y = Int(1080 - ((1080 - first.frame.height * scale) / 2 + point[1] * scale))
        print("before[\(index)] x=\(x) y=\(y)")
    }
    let targetX: CGFloat = (1920 - next.frame.width * ns) / 2 + 152 * ns
    let targetY: CGFloat = 1080 - (1080 - next.frame.height * ns) / 2 - 152 * ns
    print("after x=\(Int(targetX)) y=\(Int(targetY))")
    print(url.path)
}
