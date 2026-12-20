import AppKit
import Coast
import Motion
import os

extension App {
  func pace() {
    let home = active!
    let away = surfaces.first { $0 !== home }!
    forced = home
    let presented = OSAllocatedUnfairLock(initialState: [Double]())
    let samples: (Double) -> Void = { stamp in presented.withLock { $0.append(stamp) } }
    for s in surfaces { s.pill.presented = samples }
    Task { @MainActor in
      func pause(_ t: Double) async { try? await Task.sleep(nanoseconds: UInt64(t * 1e9)) }
      var output = ""
      @MainActor func run(_ name: String, _ duration: Double = 0.28, _ action: () -> Void) async {
        presented.withLock { $0.removeAll() }
        linkTimes.removeAll()
        intervals.removeAll()
        callbackCosts.removeAll()
        let start = CACurrentMediaTime()
        action()
        let cost = CACurrentMediaTime() - start
        await pause(duration + 0.08)
        let times = presented.withLock { $0 }
        let rate = active.screen.maximumFramesPerSecond
        let links = linkTimes.filter { $0 > start && $0 < start + duration }
        func list(_ values: [Double]) -> String {
          values.map { String(format: "%.3f", $0 * 1000) }.joined(separator: ",")
        }
        print(name, "callback ms", list(callbackCosts))
        output +=
          "\(name) \(rate) \(cost*1000) \(list(links.map{$0-start})) \(list(times.map{$0 == 0 ? -1 : $0-start}))\n"
      }
      await pause(0.32)
      for round in 0..<(args.contains("--cold") ? 1 : 20) {
        await run("record") { set(.recording) }
        await run("lock") { set(.locked) }
        await run("copy") { set(.copied) }
        set(.idle)
        await pause(0.34)
        await run("open") { set(.panel) }
        await run("close") { set(.idle) }
        forced = away
        switchTo(away)
        await pause(0.12)
        await run("drop") { set(.recording) }
        forced = home
        await pause(0.15)
        home.pill.presented = nil
        home.trail.presented = samples
        await run("ink", 0.32) {
          let t = CACurrentMediaTime()
          simulated = { now in
            CGPoint(
              x: home.screen.frame.midX + 180 * sin((now - t) * 14), y: home.screen.frame.maxY - 320
            )
          }
        }
        simulated = nil
        home.trail.presented = nil
        home.clearInk()
        home.pill.presented = samples
        set(.idle)
        if setup == nil {
          showSetup()
          setup!.presented = samples
        }
        setup!.window.orderFrontRegardless()
        await pause(0.35)
        await run("warp", 0.32) { setup!.fly() }
        print("round", round + 1)
        try! output.write(
          toFile: args.contains("--cold") ? "frames/cold.txt" : "frames/pace.txt", atomically: true,
          encoding: .utf8)
      }
      NSApp.terminate(nil)
    }
  }
}
