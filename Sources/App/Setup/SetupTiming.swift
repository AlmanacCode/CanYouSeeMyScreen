import AppKit
import Coast
import Motion
import Synchronization

/// The trip to System Settings and back, in seconds unless noted.
enum HandoffTiming {
    /// One set of words leaving or arriving.
    static let fade = 0.13
    /// The shape between the window and the card.
    static let travel = 0.58
    /// How close, in points, the shape must be before the next words arrive.
    static let near = 6.0
    /// From the moment we see the switch go on until the card starts to grow back.
    static let settle = 0.7
    /// Time to read the confirmation once the full window is back.
    static let confirmation = 1.5
    /// How long Settings must be gone before the card grows back without a grant.
    static let gone = 0.3
    /// After a launch, when to check that Settings has not taken the front back.
    static let arrive = 0.6
}

/// A real window with deterministic lesson inputs. No event tap or capture session.
@MainActor final class SetupTiming: NSObject {
    let view: SetupView
    let flight: Flight
    let flightLevel: NSWindow.Level
    let services: any SetupServices
    var link: CADisplayLink?
    var start = 0.0
    let samples = Mutex<[String: [Double]]>([:])
    let players = [
        Stage.tryReplay: RecordingPlayer(frame: .zero), .drawReplay: RecordingPlayer(frame: .zero),
    ]
    var fixturePlayer: RecordingPlayer?

    let sequence: [Stage] = [
        .welcome, .mic, .screen, .keys, .voice, .agents, .tryHold, .trySay, .tryReplay,
        .drawAsk, .drawHeld, .drawReplay, .bridge, .juniperHold, .juniperHeld,
        .receiving, .manual, .pasted, .done, .handsHold, .handsHeld, .handsLocked,
        .handsStop, .handsStopped, .login, .ready,
    ]
    var index = 0
    init(_ setup: SetupController) {
        services = setup.services
        self.view = setup.view
        self.flight = setup.flight
        flightLevel = setup.flightLevel
        super.init()
        if CommandLine.arguments.contains("--exercise-setup") {
            Task { await exercise(setup) }
            return
        }
        if CommandLine.arguments.contains("--idle-cost") {
            Task { await idle(setup) }
            return
        }
        Task {
            do {
                for (stage, player) in players {
                    let folder = URL(fileURLWithPath: "design/native/setup/takes/" + stage.rawValue)
                    try await player.open(folder: folder, autoplay: false)
                    player.muteForTest()
                }
            } catch {
                print("No test media")
                NSApp.terminate(nil)
                return
            }
            link = view.displayLink(target: self, selector: #selector(sample))
            link?.add(to: .main, forMode: .common)
        }
    }
    func idle(_ setup: SetupController) async {
        func cpu() -> Double {
            var usage = rusage()
            getrusage(RUSAGE_SELF, &usage)
            return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) + Double(
                usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1e6
        }
        for mode in ["visible", "hidden"] {
            if mode == "hidden" { flight.window.orderOut(nil) }
            try? await Task.sleep(for: .seconds(1))
            let t = CACurrentMediaTime()
            let used = cpu()
            try? await Task.sleep(for: .seconds(8))
            var load = [Double](repeating: 0, count: 3)
            getloadavg(&load, 3)
            print(
                mode, 100 * (cpu() - used) / (CACurrentMediaTime() - t), load,
                setup.link?.isPaused ?? false)
        }
        NSApp.terminate(nil)
    }

    func collect(_ label: String) -> @Sendable (Double) -> Void {
        { [weak self] t in
            guard t > 0 else { return }
            self?.samples.withLock { $0[label, default: []].append(t) }
        }
    }
    @objc func sample() {
        let now = CACurrentMediaTime()
        if start == 0 { start = now }
        let dt = now - start
        let next = sequence[index]
        let previous = sequence[max(0, index - 1)]
        let duration: Double =
            switch next {
            case .ready: 2.1
            case .trySay: 1.45
            case .done, .tryReplay, .drawReplay: 0.65
            case .drawHeld: 0.48
            default: 0.36
            }
        view.clock = now
        view.trace = next == .drawHeld ? min(40, Int(dt / duration * 40)) : nil
        view.stageFixture(next, time: dt)
        if previous.index != next.index || next.replay || previous == .bridge {
            if dt < Layout.swap { view.stageFixture(previous, time: 10) }
            view.transition(from: previous, to: next, time: dt)
        } else {
            view.lastSky = nil
            view.opacity = 1
        }
        if fixturePlayer !== players[view.stage] {
            fixturePlayer?.stop()
            fixturePlayer?.removeFromSuperview()
            fixturePlayer = players[view.stage]
            fixturePlayer?.toggle()
        }
        fixturePlayer?.update(view)
        view.needsDisplay = true
        view.firstLight.present(
            view.sky, scale: flight.window.backingScaleFactor, report: collect(next.rawValue))
        guard dt >= duration else { return }
        index += 1
        start = now
        guard index == sequence.count else { return }
        let period = link!.duration
        link?.invalidate()
        flight.presented = collect("flight")
        flight.window.level = flightLevel
        flight.fly(view.snapshot(), menu: services.menuWindow) { [self] in
            Task {
                try? await Task.sleep(for: .seconds(0.2))
                print("prepare", flight.preparation * 1000)
                var load = [Double](repeating: 0, count: 3)
                getloadavg(&load, 3)
                let results = samples.withLock { $0 }
                for label in sequence.map(\.rawValue) + ["flight"] {
                    let times = (results[label] ?? []).sorted()
                    let gaps = zip(times, times.dropFirst()).map { $1 - $0 }
                    let misses = gaps.reduce(0) { $0 + max(0, Int(($1 / period).rounded()) - 1) }
                    print(
                        "present", label, times.count, period * 1000, (gaps.max() ?? 0) * 1000,
                        misses,
                        load[0], load[1], load[2])
                }
                NSApp.terminate(nil)
            }
        }
    }
}
