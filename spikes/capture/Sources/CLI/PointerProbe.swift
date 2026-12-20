import AppKit
import Capture
import CoreMedia
import Darwin

private struct PointerSample: Codable {
    let time: Double
    let x: Double
    let y: Double
    let cursor: Int?
}

private struct PointerEvent: Codable {
    let time: Double
    let kind: UInt32
    let x: Double
    let y: Double
    let scroll: Int64
}

@MainActor private final class PointerLog {
    var points: [PointerSample] = []
    var events: [PointerEvent] = []
    var cursorImages: [Data] = []
    var captureCosts: [Double] = []
    var cursorHotspots: [[Double]] = []
    var tap: CFMachPort?
    var tapSource: CFRunLoopSource?

    func beginEvents() {
        let types: [CGEventType] = [.leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
        let mask = types.reduce(UInt64(0)) { $0 | (1 << $1.rawValue) }
        tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap,
                                options: .listenOnly, eventsOfInterest: mask,
                                callback: { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let log = Unmanaged<PointerLog>.fromOpaque(context).takeUnretainedValue()
            let point = event.location
            let record = PointerEvent(time: Double(event.timestamp) / 1e9, kind: type.rawValue,
                                      x: point.x, y: point.y,
                                      scroll: event.getIntegerValueField(.scrollWheelEventDeltaAxis1))
            MainActor.assumeIsolated { log.events.append(record) }
            return Unmanaged.passUnretained(event)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque())
        if let tap, let source = CFMachPortCreateRunLoopSource(nil, tap, 0) {
            tapSource = source
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }
    }

    func endEvents() {
        if let tapSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), tapSource, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
    }

    func poll(shape: Bool) {
        let start = DispatchTime.now().uptimeNanoseconds
        let pts = CMClockGetTime(CMClockGetHostTimeClock()).seconds
        guard let point = CGEvent(source: nil)?.location else { return }
        var index: Int?
        if shape, let cursor = NSCursor.currentSystem, let bytes = cursor.image.tiffRepresentation {
            if let known = cursorImages.firstIndex(of: bytes) { index = known }
            else {
                index = cursorImages.count
                cursorImages.append(bytes)
                cursorHotspots.append([cursor.hotSpot.x, cursor.hotSpot.y])
            }
        }
        points.append(PointerSample(time: pts, x: point.x, y: point.y, cursor: index))
        captureCosts.append(Spike.elapsed(start))
    }
}

@MainActor func pointerProbe(root: URL, mode: String, hz: Int) async throws {
    guard [10, 30, 60].contains(hz), ["baseline", "baked", "clean", "shape"].contains(mode) else {
        throw CaptureError.unsupportedSettings
    }
    var settings = Settings()
    settings.hevc = true
    settings.color = "srgb"
    settings.showsCursor = mode == "baked" || mode == "baseline"
    settings.collectFrameTimes = true
    let recorder = Recorder(settings: settings)
    try await recorder.prepare()
    let state = PointerLog()
    if mode != "baseline" { state.beginEvents() }
    defer { state.endEvents() }
    let timer = DispatchSource.makeTimerSource(queue: .main)
    let cpuStart = clock()
    if mode != "baseline" {
        timer.schedule(deadline: .now(), repeating: .nanoseconds(1_000_000_000 / hz), leeway: .milliseconds(1))
        timer.setEventHandler { MainActor.assumeIsolated { state.poll(shape: mode == "shape") } }
    }
    timer.resume()
    defer { timer.cancel() }
    try await recorder.start(in: root)
    try await Task.sleep(for: .seconds(5))
    let stop = DispatchTime.now().uptimeNanoseconds
    timer.cancel()
    state.endEvents()
    let url = try await recorder.stop()
    let cpu = Double(clock() - cpuStart) / Double(CLOCKS_PER_SEC) * 1000

    let frames = recorder.frameTimes
    let start = frames.first ?? 0
    let end = frames.last ?? 0
    let points = state.points.filter { $0.time >= start && $0.time <= end }
    let times = points.map(\.time)
    var pointer = 0
    let offsets = frames.compactMap { frame -> Double? in
        guard !times.isEmpty else { return nil }
        while pointer + 1 < times.count,
              abs(times[pointer + 1] - frame) < abs(times[pointer] - frame) { pointer += 1 }
        return abs(times[pointer] - frame) * 1000
    }.sorted()
    func quantile(_ values: [Double], _ q: Double) -> Double {
        values.isEmpty ? -1 : values[Int(Double(values.count - 1) * q)]
    }

    let jsonStart = DispatchTime.now().uptimeNanoseconds
    let encoder = JSONEncoder()
    let bytes = try encoder.encode(points)
    let events = try encoder.encode(state.events)
    let dir = url.deletingLastPathComponent()
    try bytes.write(to: dir.appendingPathComponent("pointer.json"), options: .atomic)
    try events.write(to: dir.appendingPathComponent("pointer-events.json"), options: .atomic)
    for (index, image) in state.cursorImages.enumerated() {
        try image.write(to: dir.appendingPathComponent("cursor-\(index).tiff"))
    }
    if !state.cursorHotspots.isEmpty {
        try encoder.encode(state.cursorHotspots).write(to: dir.appendingPathComponent("cursor-hotspots.json"))
    }
    let sidecarMs = Spike.elapsed(jsonStart)
    let replayStart = DispatchTime.now().uptimeNanoseconds
    let longTrace = (0..<60).flatMap { period in points.map {
        PointerSample(time: $0.time + 5 * Double(period), x: $0.x, y: $0.y, cursor: $0.cursor)
    } }
    let longBytes = try encoder.encode(longTrace)
    try longBytes.write(to: dir.appendingPathComponent("pointer-replay.json"), options: .atomic)
    let replayMs = Spike.elapsed(replayStart)
    let windowTime = DispatchTime.now().uptimeNanoseconds
    let app = NSWorkspace.shared.frontmostApplication
    let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                    as? [[String: Any]] ?? []
    let title = windows.first {
        ($0[kCGWindowOwnerPID as String] as? Int32) == app?.processIdentifier &&
        ($0[kCGWindowLayer as String] as? Int) == 0
    }?[kCGWindowName as String] as? String
    let lookupMs = Spike.elapsed(windowTime)
    let shapeBytes = state.cursorImages.reduce(0) { $0 + $1.count }
    let result: [String: Any] = [
        "mode": mode, "hz": hz, "points": points.count, "frames": frames.count,
        "eventTapAvailable": state.tap != nil, "events": state.events.count,
        "appAvailable": app != nil, "titleAvailable": title?.isEmpty == false,
        "medianMs": quantile(offsets, 0.5), "p95Ms": quantile(offsets, 0.95),
        "worstMs": offsets.last ?? -1, "cpuMs": cpu, "stoppedMs": Spike.elapsed(stop),
        "pollP95Ms": quantile(state.captureCosts.sorted(), 0.95), "sidecarMs": sidecarMs,
        "fiveMinuteReplayMs": replayMs, "fiveMinuteReplayBytes": longBytes.count,
        "lookupMs": lookupMs, "sidecarBytes": bytes.count + events.count + shapeBytes,
        "cursorImageCount": state.cursorImages.count, "cursorBytes": shapeBytes,
        "videoBytes": try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
    ]
    print(String(decoding: try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]), as: UTF8.self))
}


@MainActor func cursorShapeProbe() async throws {
    NSApplication.shared.setActivationPolicy(.accessory)
    let original = NSCursor.currentSystem
    defer { original?.set() }
    for (name, cursor) in [("arrow", NSCursor.arrow), ("ibeam", NSCursor.iBeam), ("hand", NSCursor.pointingHand)] {
        cursor.set()
        try await Task.sleep(for: .milliseconds(60))
        let expected = cursor.image.tiffRepresentation
        let start = DispatchTime.now().uptimeNanoseconds
        let seen = NSCursor.currentSystem
        let bytes = seen?.image.tiffRepresentation
        print("\(name) exactImage=\(bytes != nil && bytes == expected) bytes=\(bytes?.count ?? 0) readMs=\(Spike.elapsed(start))")
    }
}
