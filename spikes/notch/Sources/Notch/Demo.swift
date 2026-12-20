import AppKit
import Coast
import Motion
import ScreenCaptureKit

final class Recorder: NSObject, SCStreamOutput {
  let stream: SCStream
  let queue = DispatchQueue(label: "frames")
  let output: FileHandle
  var stamps: [Double] = []
  let name: String
  init(_ surface: Surface, _ content: SCShareableContent, _ name: String, inkOnly: Bool = false)
    throws
  {
    self.name = name
    let screen = surface.screen
    let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as! UInt32
    let display = content.displays.first { $0.displayID == id }!
    let windows = content.windows.filter {
      $0.owningApplication?.processID == getpid()
        && (!inkOnly || $0.windowID == surface.ink.windowNumber)
    }
    print(name, windows.map { $0.windowID }, display.width, display.height)
    guard !windows.isEmpty else { throw CocoaError(.fileNoSuchFile) }
    let filter = SCContentFilter(display: display, including: windows)
    let config = SCStreamConfiguration()
    config.width = inkOnly ? 800 : name == "external" ? 400 : 800
    config.height = name == "external" ? 260 : 740
    config.sourceRect = CGRect(
      x: (Int(screen.frame.width) - config.width) / 2, y: 0, width: config.width,
      height: config.height)
    config.colorSpaceName = CGColorSpace.sRGB
    config.showsCursor = false
    config.pixelFormat = kCVPixelFormatType_32BGRA
    config.minimumFrameInterval = .zero
    config.queueDepth = 8
    stream = SCStream(filter: filter, configuration: config, delegate: nil)
    let path = ".build/" + name + ".bgra"
    FileManager.default.createFile(atPath: path, contents: nil)
    output = try FileHandle(forWritingTo: URL(fileURLWithPath: path))
    super.init()
    try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
  }
  func stream(
    _ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType
  ) {
    guard
      let info =
        (CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false)
        as? [[SCStreamFrameInfo: Any]])?.first,
      let status = info[.status] as? Int, status == SCFrameStatus.complete.rawValue,
      let buffer = sample.imageBuffer
    else { return }
    if stamps.isEmpty { print(name, "profile", CVImageBufferGetColorSpace(buffer) as Any) }
    let time = sample.presentationTimeStamp.seconds
    CVPixelBufferLockBaseAddress(buffer, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
    let w = CVPixelBufferGetWidth(buffer) * 4
    let h = CVPixelBufferGetHeight(buffer)
    let stride = CVPixelBufferGetBytesPerRow(buffer)
    let ptr = CVPixelBufferGetBaseAddress(buffer)!
    if w == stride {
      output.write(Data(bytesNoCopy: ptr, count: w * h, deallocator: .none))
    } else {
      for row in 0..<h {
        output.write(Data(bytesNoCopy: ptr + row * stride, count: w, deallocator: .none))
      }
    }
    stamps.append(time)
  }
  func finish() async throws {
    try await stream.stopCapture()
    try queue.sync {
      try output.close()
      print(name, stamps.count)
      try stamps.map { String($0) }.joined(separator: "\n").write(
        toFile: ".build/" + name + ".times", atomically: true, encoding: .utf8)
    }
  }
}

extension App {
  func showSetup() {
    setup?.window.orderOut(nil)
    setup?.link?.invalidate()
    setup = Flight(screen: active.screen)
    populate(setup!)
    setup?.useMetal = !args.contains("--transform")
    setup?.window.ignoresMouseEvents = demo
    applyPaint()
    setup?.prepare()
    if !demo { setup?.window.makeKeyAndOrderFront(nil) }
  }
  func demoRun() {
    let home = active!
    let away = surfaces.first { $0 !== home }
    forced = home
    showSetup()
    setup?.window.orderFrontRegardless()
    Task { @MainActor in
      do {
        let content = try await SCShareableContent.excludingDesktopWindows(
          true, onScreenWindowsOnly: false)
        var streams = [try Recorder(home, content, "native")]
        if let away { streams.append(try Recorder(away, content, "external")) }
        streams.append(try Recorder(home, content, "ink", inkOnly: true))
        for rec in streams { try await rec.stream.startCapture() }
        let flight = setup!
        flight.window.orderOut(nil)
        var events: [String] = []
        func mark(_ name: String) { events.append("\(name) \(CACurrentMediaTime())") }
        func pause(_ seconds: Double) async throws {
          try await Task.sleep(nanoseconds: UInt64(seconds * 1e9))
        }
        try await pause(0.4)
        mark("record")
        intervals.removeAll()
        set(.recording)
        try await pause(0.66)
        print("opening callback max ms", (intervals.dropFirst().max() ?? 0) * 1000)
        mark("lock")
        set(.locked)
        try await pause(0.47)
        // Keep the capture stream delivering samples when only Metal changes.
        // This one-point marker sits outside every pill crop, in the HUD only.
        let marker = CALayer()
        marker.frame = CGRect(
          x: home.screen.frame.width / 2 - 390, y: home.screen.frame.height - 270, width: 1,
          height: 1)
        marker.backgroundColor = Paint.foreground.withAlphaComponent(0.04).cgColor
        home.hud.contentView!.layer!.addSublayer(marker)
        captureTick = { marker.isHidden.toggle() }
        mark("copy")
        set(.copied)
        try await pause(0.5)
        set(.idle)
        try await pause(0.38)
        mark("open")
        set(.panel)
        try await pause(0.52)
        mark("close")
        set(.idle)
        try await pause(0.42)
        captureTick = nil
        marker.removeFromSuperlayer()
        if let away {
          forced = away
          switchTo(away)
          mark("drop")
          set(.recording)
          try await pause(0.6)
          mark("cross")
          forced = home
          try await pause(0.54)
        } else {
          set(.recording)
        }
        let drawStart = CACurrentMediaTime()
        mark("ink")
        simulated = { now in
          let t = (now - drawStart) / 0.64
          guard t < 1 else { return nil }
          return CGPoint(
            x: home.screen.frame.midX - 210 + t * 420,
            y: home.screen.frame.maxY - 320 + 56 * sin(t * 6.28))
        }
        try await pause(2.1)
        simulated = nil
        for i in Paint.choices.indices {
          CATransaction.begin()
          CATransaction.setDisableActions(true)
          home.clearInk()
          choice = i
          applyPaint()
          let t = CACurrentMediaTime()
          home.draw(t, CGPoint(x: home.screen.frame.midX - 44, y: home.screen.frame.maxY - 320))
          home.draw(
            t + 0.001, CGPoint(x: home.screen.frame.midX + 44, y: home.screen.frame.maxY - 320))
          CATransaction.commit()
          mark("color" + String(i))
          try await pause(0.18)
        }
        home.clearInk()
        choice = 0
        applyPaint()
        set(.idle)
        for metal in [false, true] {
          flight.useMetal = metal
          flight.window.orderFrontRegardless()
          try await pause(0.42)
          mark(metal ? "warp" : "transform")
          flight.fly()
          try await pause(0.56)
          let gaps = zip(flight.frameTimes.dropFirst(), flight.frameTimes).map { ($0 - $1) * 1000 }
          print("metal", metal, "frames", gaps.count, "max interval", gaps.max() ?? 0)
        }
        flight.window.orderFrontRegardless()
        try await pause(0.35)
        mark("minimize")
        flight.window.miniaturize(nil)
        try await pause(0.7)
        print("miniaturized", flight.window.isMiniaturized)
        try events.joined(separator: "\n").write(
          toFile: ".build/events", atomically: true, encoding: .utf8)
        for rec in streams { try await rec.finish() }
        print(events)
        let costs = drawCost.sorted()
        if !costs.isEmpty {
          print("path ms", costs.count, costs[costs.count / 2], costs[costs.count * 95 / 100])
        }
      } catch { print("capture failed", error) }
      NSApp.terminate(nil)
    }
  }
}
