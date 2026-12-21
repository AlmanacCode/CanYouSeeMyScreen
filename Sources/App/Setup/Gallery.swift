import AppKit
import Coast
import Motion

extension SetupView {
  func snapshot() -> CGImage {
    let c = CGContext(
      data: nil, width: Int(bounds.width) * 2, height: Int(bounds.height) * 2, bitsPerComponent: 8,
      bytesPerRow: 0, space: Paint.space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.translateBy(x: 0, y: bounds.height * 2)
    c.scaleBy(x: 2, y: -2)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
    draw(bounds)
    NSGraphicsContext.restoreGraphicsState()
    return c.makeImage()!
  }
  func stageFixture(_ state: Stage, time: Double) {
    fixture = true
    paint = Paint(choice: 0)
    elapsed = time
    flow = SetupFlow()
    flow.stage = state
    flow.available = Set(0..<4)
    flow.selected = Array(0..<4)
    if [.drawTracing, .drawStop, .drawReplay].contains(state) {
      flow.stage = .drawHeld
      for i in 0...(state == .drawTracing ? 19 : 40) {
        let u = Double(i) / 40
        let v = 1 - u
        let x = 48 * v * v * v + 432 * u * v * v + 810 * u * u * v + 392 * u * u * u
        let y = 99 * v * v * v - 219 * u * v * v + 666 * u * u * v + 47 * u * u * u
        flow.point(.init(x: x / 440, y: y / 148), at: 0)
      }
      flow.stage = state
    }
    if state == .juniperCircle { flow.sectors = Set(0..<20) }
    paused = false
    playback = state == .drawReplay ? 0.85 : 0.5
  }
  static func gallery(_ args: [String]) throws -> Bool {
    if args.contains("--setup-states") {
      print(Stage.allCases.map(\.rawValue).joined(separator: "\n"))
      return true
    }
    guard let i = args.firstIndex(of: "--setup-state") else { return false }
    guard args.indices.contains(i + 1), let path = args.firstIndex(of: "--png"),
      args.indices.contains(path + 1)
    else { throw CocoaError(.fileWriteInvalidFileName) }
    let view = SetupView(frame: Canvas.bounds)
    let all = args[i + 1] == "all"
    let states = all ? Stage.allCases : [Stage(rawValue: args[i + 1])].compactMap { $0 }
    guard !states.isEmpty else { throw CocoaError(.fileReadUnknown) }
    for state in states {
      try autoreleasepool {
        let destination = URL(fileURLWithPath: args[path + 1])
        let time =
          args.firstIndex(of: "--at").flatMap {
            args.indices.contains($0 + 1) ? Double(args[$0 + 1]) : nil
          } ?? ([Stage.trySay, .juniperCircled, .copied, .pasted].contains(state) ? 0.4 : 10)
        view.stageFixture(state, time: time)
        if let i = args.firstIndex(of: "--from"), args.indices.contains(i + 1),
          let from = Stage(rawValue: args[i + 1])
        {
          if time < Layout.swap { view.stageFixture(from, time: 10) }
          view.transition(from: from, to: state, time: time)
        }
        if state == .ready && args.contains("--flight") {
          for (i, image) in try Flight.frames(view.snapshot(), count: 9).enumerated() {
            try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
              .write(to: destination.appendingPathComponent("flight-\(i).png"))
          }
          return
        }
        let rep = NSBitmapImageRep(cgImage: view.snapshot())
        try rep.representation(using: .png, properties: [:])!.write(
          to: all ? destination.appendingPathComponent(state.rawValue + "-native.png") : destination
        )
      }
    }
    return true
  }
  func transition(from: Stage, to: Stage, time: Double) {
    lastSky = from.sky
    targetSky = to.sky
    rise = 1 - pow(Layout.skySettle, time * 60)
    flow.stage = time < Layout.swap ? from : to
    opacity =
      time < Layout.swap
      ? 1 - Layout.ease(time / Layout.duration)
      : Layout.ease((time - Layout.swap) / Layout.duration)
    elapsed = time < Layout.swap ? 10 : time - Layout.swap
  }
}
