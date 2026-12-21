import AppKit
import Coast
import Motion

/// A real window with deterministic lesson inputs. No event tap or capture session.
@MainActor final class SetupTiming: NSObject {
  let view: SetupView
  let flight: Flight
  var link: CADisplayLink?
  var start = 0.0, last = 0.0
  var gaps = [Double]()
  let sequence: [Stage] = [
    .welcome, .mic, .screen, .keys, .voice, .agents, .tryHold, .trySay, .tryStop, .tryReplay,
    .drawAsk, .drawHeld, .drawTracing, .drawStop, .drawReplay, .bridge, .juniperHold, .juniperHeld,
    .juniperCircle, .juniperCircled, .juniperStop, .copied, .pasted, .done, .handsHold, .handsHeld,
    .handsLocked, .handsStop, .handsStopped, .login, .ready,
  ]
  var index = 0
  init(_ setup: SetupController) {
    self.view = setup.view
    self.flight = setup.flight
    super.init()
    link = view.displayLink(target: self, selector: #selector(sample))
    link?.add(to: .main, forMode: .common)
  }
  @objc func sample() {
    let now = CACurrentMediaTime()
    if start == 0 {
      start = now
      last = now
    }
    let dt = now - start
    gaps.append(now - last)
    last = now
    let next = sequence[index]
    let previous = sequence[max(0, index - 1)]
    view.stageFixture(next, time: dt)
    if previous.index != next.index || next.replay || previous == .bridge {
      view.transition(from: previous, to: next, time: dt)
    } else {
      view.lastSky = nil
      view.opacity = 1
    }
    view.needsDisplay = true
    if dt > (next == .ready ? 2 : 0.55) {
      let period = link!.duration
      let misses = gaps.reduce(0) { $0 + max(0, Int(($1 / period).rounded()) - 1) }
      print(next.rawValue, gaps.count, period * 1000, (gaps.max() ?? 0) * 1000, misses)
      index += 1
      gaps = []
      start = now
      if index == sequence.count {
        link?.invalidate()
        let before = CACurrentMediaTime()
        flight.fly(view.snapshot())
        print("flight prepare ms", (CACurrentMediaTime() - before) * 1000)
        Task {
          try? await Task.sleep(for: .seconds(0.55))
          let times = flight.frameTimes
          let gaps = zip(times, times.dropFirst()).map { $1 - $0 }
          print(
            "flight", gaps.count, period * 1000, (gaps.max() ?? 0) * 1000,
            gaps.reduce(0) { $0 + max(0, Int(($1 / period).rounded()) - 1) })
          NSApp.terminate(nil)
        }
      }
    }
  }
}
