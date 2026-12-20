import AppKit
import Coast
import Motion

final class App: NSObject, NSApplicationDelegate {
  var choice = 0
  func applyPaint() {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    let paint = Paint(choice: choice)
    surfaces.forEach { $0.apply(paint) }
    status?.button?.contentTintColor = busy ? paint.drawing : nil
    setup?.card.subviews.compactMap { $0 as? Keycap }.forEach { $0.paint = paint }
    CATransaction.commit()
  }
  @objc func pick(_ sender: NSMenuItem) {
    choice = sender.tag
    applyPaint()
  }
  func settings() -> NSMenu {
    let menu = NSMenu()
    for (i, option) in Paint.choices.enumerated() {
      let item = menu.addItem(withTitle: option.0, action: #selector(pick(_:)), keyEquivalent: "")
      item.target = self
      item.tag = i
      item.state = i == choice ? .on : .off
    }
    return menu
  }
  let meter = Meter()
  var setup: Flight?
  var surfaces: [Surface] = []
  var active: Surface!
  var mode = Mode.idle, start = 0.0, copiedAt = 0.0
  var link: CADisplayLink!
  var status: NSStatusItem?
  var panelAction: (String) -> Void = { print("Selected", $0) }
  var hit: Overlay?
  func showHitArea() {
    let frame = active.panel.frame
    let top = frame.maxY - (active.pill.flat ? (busy ? 44 : 6) : active.pill.cut.height)
    let area = Overlay(CGRect(x: frame.midX - 165, y: top - 199, width: 330, height: 199), above: 2)
    area.ignoresMouseEvents = false
    area.backgroundColor = Paint.hit
    area.orderFrontRegardless()
    hit = area
  }
  var captureTick: (() -> Void)?
  var forced: Surface?
  var retiredUntil: Double?
  var tray: Bool { mode == .panel || active.pill.liveTray }
  func toggleTray() {
    if busy { set(tray ? .idle : .panel) } else { set(mode == .panel ? .idle : .panel) }
  }
  var scratch: NSWindow?
  var linkTimes = [Double]()
  var callbackCosts = [Double]()
  var last = 0.0, intervals = [Double]()
  var drawCost: [Double] = []
  var simulated: ((Double) -> CGPoint?)?
  var drawing = false
  var busy: Bool { mode == .recording || mode == .locked }
  let demo =
    args.contains("--pace") || args.contains("--space") || args.contains("--demo")
    || args.contains("--bench") || args.contains("--colors")
  func applicationDidFinishLaunching(_ notification: Notification) {
    NSApp.appearance = NSAppearance(named: .darkAqua)
    rebuild()
    NotificationCenter.default.addObserver(
      self, selector: #selector(rebuild), name: NSApplication.didChangeScreenParametersNotification,
      object: nil)
    if args.contains("--pace") {
      pace()
      return
    }
    if args.contains("--space") {
      spaceTest()
      return
    }
    if args.contains("--meter") {
      meter.start()
      DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
        print("Live microphone samples received", self.meter.receiving)
        self.meter.stop()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { NSApp.terminate(nil) }
      }
      return
    }
    if args.contains("--colors") {
      colorProof()
      NSApp.terminate(nil)
      return
    }
    if args.contains("--bench") {
      bench()
      return
    }
    if args.contains("--demo") {
      demoRun()
      return
    }
    NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in self?.click() }
    NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
      self?.click()
      return event
    }
    NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] e in
      if e.keyCode == 49 {
        if !e.isARepeat {
          self?.drawing = e.type == .keyDown
          if self?.mode != .locked { self?.set(self?.drawing == true ? .recording : .copied) }
        }
        return nil
      }
      return e
    }
    showSetup()
    if args.contains("--check") {
      forced = active
      precondition(
        active.pill.flat == args.contains("--flat") || active.screen.safeAreaInsets.top == 0)
      precondition(!active.panel.canBecomeKey && active.ink.ignoresMouseEvents)
      set(.recording)
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
        self.set(.panel)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
          precondition(self.hit != nil && !self.hit!.canBecomeKey)
          precondition(self.busy && self.active.pill.liveTray)
          self.set(.idle)
          precondition(self.busy && !self.active.pill.liveTray)
          self.set(.copied)
          (self.setup?.card.subviews.last as? NSButton)?.performClick(nil)
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            precondition(self.setup?.window.isVisible == false)
            print("Controls passed", args)
            NSApp.terminate(nil)
          }
        }
      }
    }
  }
  @objc func rebuild() {
    // Screen recording may itself trigger a screen parameters notification.
    // Preserve live SCK window IDs when the display layout did not change.
    if !surfaces.isEmpty
      && (demo
        || (surfaces.map { $0.screen } == NSScreen.screens
          && surfaces.allSatisfy({ $0.ink.frame == $0.screen.frame })))
    {
      return
    }
    hit?.orderOut(nil)
    hit = nil
    surfaces.forEach {
      $0.panel.orderOut(nil)
      $0.ink.orderOut(nil)
      $0.hud.orderOut(nil)
    }
    surfaces = NSScreen.screens.map { Surface($0, flat: args.contains("--flat"), rows: sampleRows) }
    for surface in surfaces {
      surface.pill.level = meter.value(at:)
      if !args.contains("--cold") {
        surface.pill.warm()
        surface.clearInk()
      }
    }
    applyPaint()
    active = nil
    forced = nil
    switchTo(surfaces.first(where: { !$0.pill.flat }) ?? surfaces[0])
    if !demo && status == nil {
      let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
      let icon = NSImage(
        contentsOf: Bundle.module.url(forResource: "menubar", withExtension: "svg")!)!
      icon.size = CGSize(width: 18, height: 18)
      icon.isTemplate = true
      item.button?.image = icon
      item.button?.target = self
      item.button?.action = #selector(toggle)
      item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
      status = item
    }
  }
  @objc func toggle() {
    if NSApp.currentEvent?.type == .rightMouseDown {
      let menu = NSMenu()
      for (i, title) in ["Record", "Lock", "Copy", "Show setup", "Quit"].enumerated() {
        let item = menu.addItem(withTitle: title, action: #selector(command(_:)), keyEquivalent: "")
        item.target = self
        item.tag = i
      }
      let colors = menu.insertItem(
        withTitle: "Drawing colour", action: nil, keyEquivalent: "", at: 3)
      colors.submenu = settings()
      menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    } else {
      if busy {
        toggleTray()
        return
      }
      if let dest = hovered { switchTo(dest) }
      set(mode == .panel ? .idle : .panel)
    }
  }
  @objc func command(_ sender: NSMenuItem) {
    switch sender.tag {
    case 0:
      drawing = true
      set(.recording)
    case 1: set(.locked)
    case 2: set(.copied)
    case 3:
      showSetup()
      NSApp.activate()
      setup?.window.makeKeyAndOrderFront(nil)
    default: NSApp.terminate(nil)
    }
  }
  var hovered: Surface? {
    let p = NSEvent.mouseLocation
    return surfaces.first { $0.screen.frame.contains(p) }
  }
  func click() {
    guard let dest = hovered else { return }
    if let button = status?.button, let frame = button.window?.frame,
      frame.contains(NSEvent.mouseLocation)
    {
      return
    }
    let p = NSEvent.mouseLocation
    if let hit, hit.frame.contains(p) {
      let row = hit.frame.maxY - p.y
      if row >= 160 {
        if p.x >= hit.frame.midX {
          set(.idle)
          DispatchQueue.main.async { self.settings().popUp(positioning: nil, at: p, in: nil) }
          return
        }
        panelAction("Recordings")
      } else {
        panelAction("Recording " + String(Int(row / 51) + 1))
      }
      set(.idle)
      return
    }
    if !dest.pill.flat, NotchGeometry(dest.screen).cutout?.contains(p) == true {
      if busy {
        set(mode == .locked ? .copied : .locked)
      } else {
        switchTo(dest)
        set(mode == .panel ? .idle : .panel)
      }
    } else if tray {
      set(.idle)
    }
  }
  func switchTo(_ dest: Surface) {
    if let old = active, busy {
      if let until = retiredUntil {
        if CACurrentMediaTime() < until { return }
        retiredUntil = nil
      } else if old !== dest {
        old.pill.isHidden = true
        old.edge.isHidden = true
        old.ring.isHidden = true
        hit?.orderOut(nil)
        hit = nil
        retiredUntil = CACurrentMediaTime() + 0.90 / Double(old.screen.maximumFramesPerSecond)
        return
      } else {
        return
      }
    } else if active === dest {
      return
    }
    let carryTray = active?.pill.liveTray ?? false
    active?.pill.liveTray = false
    dest.pill.liveTray = carryTray
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    active?.edge.isHidden = true
    active?.ring.isHidden = true
    if active !== dest { active?.pill.change(.idle, immediate: true) }
    if let active { active.pill.isHidden = active.pill.flat }
    active?.pill.displayIfNeeded()
    active = dest
    dest.pill.isHidden = false
    dest.pill.recordStart = start
    dest.pill.change(mode, immediate: true)
    dest.pill.tick(CACurrentMediaTime())
    dest.pill.displayIfNeeded()
    CATransaction.commit()
    link?.invalidate()
    link = dest.screen.displayLink(target: self, selector: #selector(frame(_:)))
    let hz = Float(dest.screen.maximumFramesPerSecond)
    link.preferredFrameRateRange = .init(minimum: hz, maximum: hz, preferred: hz)
    link.add(to: .main, forMode: .common)
  }
  func set(_ next: Mode) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    defer { CATransaction.commit() }
    if busy && (next == .panel || (next == .idle && active.pill.liveTray)) {
      active.pill.liveTray = next == .panel
      active.pill.change(mode)
      hit?.orderOut(nil)
      hit = nil
      return
    }
    active.pill.liveTray = false
    retiredUntil = nil
    active.pill.isHidden = false
    setup?.card.subviews.compactMap { $0 as? Keycap }.forEach {
      $0.keyState = next == .recording && drawing ? .held : .resting
    }
    if !busy && (next == .recording || next == .locked) {
      start = CACurrentMediaTime()
      active.pill.recordStart = start
    }
    hit?.orderOut(nil)
    hit = nil
    let wasBusy = busy
    mode = next
    if !demo && !args.contains("--check") && wasBusy != busy {
      if busy { meter.start() } else { meter.stop() }
    }
    status?.button?.contentTintColor = busy ? Paint(choice: choice).drawing : nil
    active.edge.isHidden = !busy
    active.ring.isHidden = !busy
    if busy { active.ring.position = active.ink.convertPoint(fromScreen: NSEvent.mouseLocation) }
    active.pill.change(next)
    link.isPaused = false
    if next == .copied {
      drawing = false
      copiedAt = CACurrentMediaTime()
    }
  }
  @objc func frame(_ sender: CADisplayLink) {
    let now = CACurrentMediaTime()
    let profiling = args.contains("--pace")
    if profiling { linkTimes.append(sender.targetTimestamp) }
    defer { if profiling { callbackCosts.append(CACurrentMediaTime() - now) } }
    if demo && last > 0 { intervals.append(now - last) }
    last = now
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    if busy, let dest = forced ?? hovered { switchTo(dest) }
    if retiredUntil != nil {
      CATransaction.commit()
      return
    }
    if mode == .copied && now - copiedAt > 3.2 { set(.idle) }
    captureTick?()
    active.pill.tick(now)
    if active.pill.needsDisplay { active.pill.displayIfNeeded() }
    if busy {
      active.edge.isHidden = false
      active.ring.isHidden = false
      let point =
        simulated?(now)
        ?? (demo
          ? CGPoint(x: active.screen.frame.midX + 135, y: active.screen.frame.maxY - 320)
          : NSEvent.mouseLocation)
      active.ring.position = active.ink.convertPoint(fromScreen: point)
    }
    if (!demo || args.contains("--space")) && tray && !active.pill.moving && hit == nil {
      showHitArea()
    }
    for s in surfaces
    where s.hasInk || (s === active && busy && (drawing || simulated != nil)) {
      let sampleAt = CACurrentMediaTime()
      let point =
        s === active && busy ? (simulated?(now) ?? (drawing ? NSEvent.mouseLocation : nil)) : nil
      s.draw(now, point)
      if demo && point != nil { drawCost.append((CACurrentMediaTime() - sampleAt) * 1000) }
    }
    CATransaction.commit()
    if (!demo || args.contains("--idle")) && !busy && mode != .copied && !active.pill.moving
      && surfaces.allSatisfy({ !$0.hasInk })
    {
      link.isPaused = true
    }
  }
}
