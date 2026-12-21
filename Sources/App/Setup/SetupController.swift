import AppKit
import Coast
import Motion
import Shortcut

@MainActor final class SetupController: NSObject {
  let services: any SetupServices
  let flight: Flight
  let view = SetupView(frame: Canvas.bounds)
  let finished: () -> Void
  lazy var replay = Replay()
  var link: CADisplayLink?
  var lastCheck = 0.0
  var failedSpeech = false
  var entered = 0.0
  var swap: (Stage, Stage, Double)?
  var requesting = false
  var openedScreen = false
  var recording = false
  var stage: Stage { view.stage }
  init(_ services: any SetupServices, finished: @escaping () -> Void) {
    self.services = services
    self.finished = finished
    flight = Flight(screen: .pointer)
    super.init()
    flight.card.addSubview(view)
    view.action = { [weak self] action, value in self?.handle(action, value) }

  }
  func show(measuring: Bool = false) {
    let window = flight.window
    view.reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    if UserDefaults.standard.bool(forKey: "resumeScreenSetup") { view.flow.stage = .screen }
    entered = CACurrentMediaTime()
    NSApp.setActivationPolicy(.regular)
    window.makeKeyAndOrderFront(nil)
    window.makeFirstResponder(view)
    NSApp.activate()
    window.displayIfNeeded()
    flight.warm()
    Task {
      await Canvas.preload(
        Stage.allCases.map { "sky-" + $0.sky } + [
          "juniperHold0", "tryHold0", "drawHeld0", "frost-agents", "frost-voice",
        ])
    }
    if measuring { return }
    link = view.displayLink(target: self, selector: #selector(frame))
    link?.add(to: .main, forMode: .common)
    NotificationCenter.default.addObserver(
      self, selector: #selector(resigned), name: NSApplication.didResignActiveNotification,
      object: nil)
    NotificationCenter.default.addObserver(
      self, selector: #selector(returned), name: NSApplication.didBecomeActiveNotification,
      object: nil)
    view.hasChoice = services.wispr
    Task {
      let found = await services.agents()
      view.flow.available = found
      view.flow.selected = found.sorted()
      view.needsDisplay = true
    }
  }
  @objc func resigned() { services.listen(false) }
  @objc func returned() {
    if stage.waiting { services.listen(true) }
    guard openedScreen, stage == .screen, swap == nil else { return }
    openedScreen = false
    if !services.screen { move(.reopen) }
  }
  func move(_ next: Stage) {
    guard stage != next else { return }
    let from = stage
    if !recording { services.listen(view.reduced && next.waiting) }
    view.notice = nil
    view.focus = nil
    entered = CACurrentMediaTime()
    if !view.reduced && (from.index != next.index || next.replay || from == .bridge || from.replay)
    {
      swap = (from, next, entered)
    } else {
      view.flow.stage = next
      if from.replay { replay.update(view) }
      view.elapsed = 0
    }
    view.needsDisplay = true
  }
  func advance() {
    var flow = view.flow
    flow.next()
    if flow.stage == .voice && !view.hasChoice {
      services.choose(wispr: false)
      flow.next()
    }
    move(flow.stage)
  }
  func check() {
    switch stage {
    case .mic, .refused:
      if services.microphone == .authorized {
        advance()
      } else if services.microphone != .notDetermined {
        move(.refused)
      }
    case .screen, .reopen:
      if services.screen {
        openedScreen = false
        UserDefaults.standard.removeObject(forKey: "resumeScreenSetup")
        advance()
      }
    case .keys: if services.keys { advance() }
    case .handsLocked:
      if !CGEventSource.flagsState(.combinedSessionState).contains([.maskControl, .maskSecondaryFn])
      {
        move(.handsStop)
      }
    default: break
    }
  }
  @objc func frame() {
    let now = CACurrentMediaTime()
    if let (from, to, start) = swap {
      let t = now - start
      view.transition(from: from, to: to, time: t)
      if from.replay || (to.replay && stage == to) { replay.update(view) }
      view.needsDisplay = true
      if t >= Layout.swap + Layout.duration {
        swap = nil
        entered = start + Layout.swap
        services.listen(to.waiting && flight.window.isKeyWindow)
      }
      return
    }
    if view.rise < 1 {
      view.rise = 1 - (1 - view.rise) * Layout.skySettle
      if view.rise > 0.999 { view.rise = 1 }
      view.needsDisplay = true
    }
    if !requesting && (now - lastCheck > 0.3 || stage == .handsLocked) {
      lastCheck = now
      check()
    }
    if stage.replay { replay.update(view) }
    if recording {
      var flow = view.flow
      flow.tick(now)
      if flow.stage != stage { move(flow.stage) }
    }
    view.elapsed = now - entered
    if !view.reduced
      && ((view.elapsed < 2 && (stage.practice || stage == .ready || recording)) || stage == .copied
        || stage == .pasted || stage == .juniperHeld)
    {
      view.needsDisplay = true
    }
  }
  func handle(_ action: Action, _ progress: Double) {
    guard !requesting, swap == nil else { return }
    view.notice = nil
    switch action {
    case .close:
      services.stop()
      NSApp.terminate(nil)
    case .minimize: flight.window.miniaturize(nil)
    case .voice(let wispr): move(wispr ? .voice : .apple)
    case .agent(let i):
      view.flow.choose(i)
      view.needsDisplay = true
    case .skill:
      view.notice = "The skill isn’t included in this build. Deselect the agents to continue."
      view.needsDisplay = true
    case .seek: replay.seek(progress)
    case .play:
      if view.paused {
        if view.playback >= 0.999 { replay.seek(0) }
        replay.player.play()
      } else {
        replay.player.pause()
      }
      view.needsDisplay = true
    case .skip: if stage == .login { advance() }
    case .advance:
      requesting = true
      Task {
        defer {
          requesting = false
          view.needsDisplay = true
        }
        do {
          switch stage {
          case .mic, .refused, .keys, .screen, .reopen:
            openedScreen = stage == .screen
            try await services.request(stage)
            check()
            return
          case .voice, .apple: services.choose(wispr: stage == .voice)
          case .agents:
            try await services.connect(view.flow.selected)
            try await services.start(
              { [weak self] e, t in self?.shortcut(e, t) },
              pointer: { [weak self] p in
                guard let self else { return }
                point(view.convert(flight.window.convertPoint(fromScreen: p), from: nil))
              }, report: { [weak self] s in self?.report(s) })
          case .tryReplay, .drawReplay: replay.player.pause()
          case .login: try await services.login()
          case .ready:
            link?.invalidate()
            link = nil
            services.stop()
            UserDefaults.standard.set(true, forKey: "setupComplete")
            flight.fly(view.snapshot())
            NSApp.setActivationPolicy(.accessory)
            Task {
              try? await Task.sleep(for: .seconds(Coast.flight + 0.1))
              Canvas.releaseArtwork()
              finished()
            }
            return
          default: break
          }
          advance()
        } catch {
          if stage == .agents && !view.flow.selected.isEmpty {
            view.notice = "The installer isn’t in this build. Deselect the agents to continue."
          } else if stage == .login {
            view.notice = "Allow the app in Login Items, then try again."
          } else {
            view.notice =
              "Check screen, microphone and shortcut access in System Settings. Try again."
          }
        }
      }
    }
  }
}
