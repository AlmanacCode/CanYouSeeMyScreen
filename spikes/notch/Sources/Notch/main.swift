import AppKit
import Coast

let args = CommandLine.arguments
func gpuTime() -> UInt64 {
  var data = task_power_info_v2()
  var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: data) / 4)
  let result = withUnsafeMutablePointer(to: &data) { ptr in
    ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
      task_info(mach_task_self_, task_flavor_t(TASK_POWER_INFO_V2), $0, &count)
    }
  }
  precondition(result == KERN_SUCCESS)
  return data.gpu_energy.task_gpu_utilisation
}

final class Surface {
  let panel: Overlay, ink: Overlay, pill: Pill, screen: NSScreen
  let stroke = CAShapeLayer()
  let hud: Overlay
  let edge = CALayer(), ring = CALayer()
  func apply(_ paint: Paint) {
    pill.paint = paint
    stroke.strokeColor = paint.stroke.cgColor
    for (_, layer) in segments { layer.strokeColor = paint.stroke.cgColor }
    edge.borderColor = paint.edge.cgColor
    ring.borderColor = paint.ring.cgColor
    ring.backgroundColor = paint.ringFill.cgColor
  }
  private var previous: (Double, CGPoint)?
  private var segments: [(Double, CAShapeLayer)] = []
  var hasInk: Bool { previous != nil || !segments.isEmpty }
  func clearInk() {
    previous = nil
    for (_, layer) in segments { layer.removeFromSuperlayer() }
    segments.removeAll()
  }
  init(_ screen: NSScreen, flat: Bool) {
    self.screen = screen
    let geometry = NotchGeometry(screen, flat: flat)
    let anchor = geometry.anchor
    let width = max(400, (geometry.cutout?.width ?? 0) + 220)
    panel = Overlay(CGRect(x: anchor.x - width / 2, y: anchor.y - 260, width: width, height: 260))
    pill = Pill(frame: CGRect(x: 0, y: 0, width: width, height: 260))
    panel.contentView = pill
    pill.mount(geometry)
    ink = Overlay(screen.frame, above: 0)
    ink.contentView!.wantsLayer = true
    hud = Overlay(screen.frame, above: 0)
    hud.contentView!.wantsLayer = true
    edge.frame = hud.contentView!.bounds
    edge.cornerRadius = 12
    edge.borderWidth = Coast.unit * 0.2
    ring.bounds = CGRect(x: 0, y: 0, width: 43.2, height: 43.2)
    ring.borderWidth = Coast.unit * 0.17
    ring.cornerRadius = 21.6
    ring.isHidden = true
    edge.isHidden = true
    hud.contentView!.layer!.addSublayer(edge)
    hud.contentView!.layer!.addSublayer(ring)
    stroke.fillColor = nil
    stroke.lineWidth = max(3, screen.frame.width * 0.007)
    stroke.lineCap = .round
    stroke.lineJoin = .round
    ink.contentView!.layer!.addSublayer(stroke)
    hud.orderFrontRegardless()
    ink.orderFrontRegardless()
    panel.orderFrontRegardless()
  }
  func draw(_ now: Double, _ point: CGPoint?) {
    while let oldest = segments.first, now - oldest.0 > 0.96 {
      segments.removeFirst().1.removeFromSuperlayer()
    }
    if let last = previous, now - last.0 > 0.15 { previous = nil }
    guard let point else { return }
    let p = ink.convertPoint(fromScreen: point)
    defer { previous = (now, p) }
    guard let (_, a) = previous, a != p else { return }
    let segment = CAShapeLayer()
    segment.lineWidth = stroke.lineWidth
    segment.lineCap = stroke.lineCap
    segment.fillColor = nil
    segment.strokeColor = stroke.strokeColor
    let path = CGMutablePath()
    path.move(to: a)
    path.addLine(to: p)
    segment.path = path
    stroke.addSublayer(segment)
    if !reduced {
      let fade = CABasicAnimation(keyPath: "opacity")
      fade.fromValue = 1
      fade.toValue = 0
      fade.beginTime = now + 0.28
      fade.duration = 0.66
      fade.timingFunction = CAMediaTimingFunction(controlPoints: 1 / 3, 0, 2 / 3, 1)
      fade.fillMode = .forwards
      fade.isRemovedOnCompletion = false
      segment.add(fade, forKey: "fade")
    }
    segments.append((now, segment))
  }
}

final class App: NSObject, NSApplicationDelegate {
  var choice = 0
  var replay = args.contains("--lesson")
  func applyPaint() {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    let paint = Paint(choice: choice, replay: replay)
    surfaces.forEach { $0.apply(paint) }
    setup?.card.subviews.compactMap { $0 as? Keycap }.forEach { $0.paint = paint }
    CATransaction.commit()
  }
  @objc func pick(_ sender: NSMenuItem) {
    if sender.tag < 0 { replay.toggle() } else { choice = sender.tag }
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
    let item = menu.addItem(
      withTitle: "Lesson replay", action: #selector(pick(_:)), keyEquivalent: "")
    item.target = self
    item.tag = -1
    item.state = replay ? .on : .off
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
    let top = frame.maxY - (active.pill.flat ? 6 : active.pill.cut.height)
    let area = Overlay(CGRect(x: frame.midX - 165, y: top - 199, width: 330, height: 199), above: 2)
    area.ignoresMouseEvents = false
    area.backgroundColor = Paint.hit
    area.orderFrontRegardless()
    hit = area
  }
  var forced: Surface?
  var last = 0.0, intervals = [Double]()
  var drawCost: [Double] = []
  var simulated: ((Double) -> CGPoint?)?
  var drawing = false
  var busy: Bool { mode == .recording || mode == .locked }
  let demo = args.contains("--demo") || args.contains("--bench") || args.contains("--colors")
  func applicationDidFinishLaunching(_ notification: Notification) {
    NSApp.appearance = NSAppearance(named: .darkAqua)
    rebuild()
    NotificationCenter.default.addObserver(
      self, selector: #selector(rebuild), name: NSApplication.didChangeScreenParametersNotification,
      object: nil)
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
          self.set(.idle)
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
    surfaces = NSScreen.screens.map { Surface($0, flat: args.contains("--flat")) }
    for surface in surfaces { surface.pill.level = meter.value(at:) }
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
        set(mode == .locked ? .copied : .locked)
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
    } else if mode == .panel {
      set(.idle)
    }
  }
  func switchTo(_ dest: Surface) {
    guard active !== dest else { return }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    active?.edge.isHidden = true
    active?.ring.isHidden = true
    active?.pill.change(.idle, immediate: true)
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
    status?.button?.contentTintColor = busy ? Paint.menuRecording : nil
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
    if demo && last > 0 { intervals.append(now - last) }
    last = now
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    if busy, let dest = forced ?? hovered { switchTo(dest) }
    if mode == .copied && now - copiedAt > 3.2 { set(.idle) }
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
    if !demo && mode == .panel && !active.pill.moving && hit == nil { showHitArea() }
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
  func bench() {
    forced = active
    set(args.contains("--idle") ? .idle : .recording)
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
      self.intervals = []
      let before = clock()
      let gpu = gpuTime()
      let begin = CACurrentMediaTime()
      DispatchQueue.main.asyncAfter(deadline: .now() + 60) {
        let elapsed = CACurrentMediaTime() - begin
        print(
          "seconds", elapsed, "cpu%",
          Double(clock() - before) / Double(CLOCKS_PER_SEC) / elapsed * 100, "GPU counter", gpu,
          gpuTime(), "fps", Double(self.intervals.count) / elapsed, "p99 ms",
          (self.intervals.isEmpty ? 0 : self.intervals.sorted()[self.intervals.count * 99 / 100])
            * 1000)
        NSApp.terminate(nil)
      }
    }
  }
}
let app = NSApplication.shared
let delegate = App()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
