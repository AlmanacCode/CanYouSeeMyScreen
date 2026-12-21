import AppKit
import Coast

enum Action: Equatable {
  case advance, skip
  case voice(Bool)
  case agent(Int)
  case skill, play, seek, close, minimize
}

@MainActor final class SetupView: NSView {
  override var isFlipped: Bool { true }
  override var acceptsFirstResponder: Bool { true }
  var flow = SetupFlow()
  var stage: Stage { flow.stage }
  var reduced = false
  var elapsed = 10.0
  var opacity = 1.0
  var lastSky: String?
  var targetSky: String?
  var rise = 1.0
  var paint = Paint()
  var targets: [(Action, CGRect)] = []
  var pressed: Action?
  var focus: Action?
  var action: ((Action, CGFloat) -> Void)?
  var playback = 0.0, duration = 2.0
  var paused = true
  var fixture = false
  var hasChoice = true
  var notice: String?
  var agentName: String { Layout.agents[flow.agent] }
  override func draw(_ dirtyRect: NSRect) {
    targets = []
    Canvas.group {
      NSBezierPath(roundedRect: bounds, xRadius: Coast.unit, yRadius: Coast.unit).addClip()
      if let lastSky, rise < 1 {
        Canvas.backdrop(lastSky)
        Canvas.group(rise) { Canvas.backdrop(targetSky ?? stage.sky) }
      } else {
        Canvas.backdrop(stage.sky)
      }
      if stage == .ready && !reduced { Canvas.celebration(elapsed) }
      Canvas.lights()
      if stage != .ready {
        Canvas.progress(
          stage.index - (!hasChoice && stage.index > 4 ? 1 : 0), total: hasChoice ? 10 : 9)
      }
      Canvas.group(opacity) { content() }
      if let notice {
        Canvas.box(Layout.notice, Coast.corner, Paint.guide)
        Canvas.text(notice, Layout.label, 400, 465)
      }
    }
  }
  func button(
    _ title: String, _ y: CGFloat, width: CGFloat = Layout.actionWidth, x: CGFloat = Layout.center,
    height: CGFloat = Layout.actionHeight, arrow: Bool = false, action: Action = .advance
  ) {
    let r = CGRect(x: x - width / 2, y: y, width: width, height: height)
    Canvas.button(
      title, in: r, style: action == .skip ? .secondary : stage.index >= 9 ? .dark : .primary,
      pressed: pressed == action, focused: focus == action, arrow: arrow)
    targets.append((action, r))
  }
  func content() {
    switch stage {
    case .welcome:
      Canvas.text("Can you see my screen?", Layout.welcome, 400, 163.3)
      Canvas.text("Walk your agent through what’s on your screen.", Layout.lede, 400, 213.1)
      button("Start", 253.6)
      Canvas.privacy()
    case .mic:
      prompt(
        "Allow microphone", ["This records what you say."], "Allow microphone", Layout.micWidth)
    case .refused:
      prompt("Microphone is off", ["Turn it on in System Settings to record what you say."])
    case .screen:
      prompt(
        "Allow screen recording",
        ["This records your screen while you", "hold the shortcut and at no other time."])
    case .reopen:
      prompt(
        "Reopen the app",
        ["Screen recording turns on when the app", "reopens. Setup carries on at the next step."],
        "Reopen", Layout.actionWidth)
    case .keys: prompt("Allow the keyboard shortcut", ["This lets the shortcut work in any app."])
    case .voice, .apple:
      Canvas.text("Choose transcription", .title, 400, 116.5)
      Canvas.text("Choose how to turn your voice into text.", .body, 400, 157.3)
      Canvas.row(
        Layout.wispr, icon: "voice0", name: "Wispr Flow",
        detail: ["Sends audio to Wispr for transcription. Your", "screen stays on this Mac."],
        selected: stage == .voice, radio: true)
      Canvas.row(
        Layout.apple, icon: "voice1", name: "Apple Speech", detail: ["Works offline on this Mac."],
        selected: stage == .apple, radio: true)
      targets = [(.voice(true), Layout.wispr), (.voice(false), Layout.apple)]
      button("Continue", 362.6)
    case .agents:
      Canvas.text("Connect your agents", .title, 400, 72.3)
      Canvas.agentExplanation()
      targets.append((.skill, Layout.skill))
      for (i, name) in Layout.agents.enumerated() {
        let r = Layout.agent(i)
        let found = flow.available.contains(i)
        Canvas.row(
          r, icon: "agents\(i)", name: name, detail: [found ? "Found" : "Not installed"],
          selected: flow.selected.contains(i), available: found)
        if found { targets.append((.agent(i), r)) }
      }
      let n = flow.selected.count
      button(n == 0 ? "Continue" : "Connect \(n) agent" + (n == 1 ? "" : "s"), 406.7, width: 181.8)
    case .tryHold, .trySay, .tryStop: tryLesson()
    case .drawAsk, .drawHeld, .drawTracing, .drawStop: drawLesson()
    case .tryReplay, .drawReplay: review()
    case .bridge:
      prompt(
        "Try it with " + agentName, ["Ask your agent to make the Subscribe button bigger."],
        "Try it", Layout.actionWidth)
    case .handsHold, .handsHeld, .handsLocked, .handsStop, .handsStopped: hands()
    case .login:
      Canvas.text("Open at login?", .title, 400, 201.3)
      Canvas.text("Then the shortcut is ready whenever your Mac starts.", .body, 400, 242.1)
      button("Open at login", 277.8, width: 150.2, x: 332)
      button("Not now", 277.8, x: 479.8, action: .skip)
    case .ready:
      Canvas.text("You’re set.", Layout.end, 400, 122.5)
      Canvas.chord(317.6, 184.6, Layout.recallKey)
      Canvas.text("Hold to record. Let go to copy.", Layout.recall, 400, 302.4)
      button("Done", 336.8)
    default: practice()
    }
  }
  func prompt(
    _ title: String, _ lines: [String], _ label: String = "Open System Settings",
    _ width: CGFloat = Layout.permissionWidth
  ) {
    let offset = lines.count == 2 ? 12.25 : 0
    Canvas.text(title, .title, 400, 201.3 - offset)
    for (i, line) in lines.enumerated() {
      Canvas.text(line, .body, 400, 242.1 - offset + 24.5 * CGFloat(i))
    }
    button(label, 277.8 + offset, width: width, arrow: stage == .bridge)
  }
}
