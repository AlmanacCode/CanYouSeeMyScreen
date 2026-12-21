import AppKit
import Coast

extension SetupView {
  var light: Double { reduced ? 1 : Layout.ease(elapsed / Layout.keys) }
  func tryLesson() {
    Canvas.card(Layout.tryCard)
    Canvas.keyboard(y: Layout.deckY, held: stage != .tryHold, paint: paint, light: light)
    let title =
      stage == .tryHold
      ? "Hold fn and control"
      : stage == .trySay || stage == .tryReplay
        ? "Say “Can you see my screen?”" : "Let go to stop recording"
    if stage == .trySay || stage == .tryReplay {
      Canvas.speech(title, Layout.tryTitle, 310.2, elapsed)
    } else {
      Canvas.text(title, Layout.tryTitle, 400, 310.2)
    }
    if stage != .tryStop {
      Canvas.text(
        stage == .tryHold
          ? "They’re at the bottom left of your keyboard." : "Keep holding both keys.",
        Layout.lessonBody, 400, 346.4, Paint.instruction)
    }
  }
  func drawLesson() {
    let ask = stage == .drawAsk
    let dy = ask ? Layout.keyboardInset : 0
    Canvas.card(Layout.drawCard.insetBy(dx: 0, dy: dy))
    Canvas.text("Draw while you record", Layout.drawTitle, 400, 128.8 + dy)
    Canvas.text(
      ask
        ? "Hold fn and control"
        : stage == .drawStop || stage == .drawReplay
          ? "Let go to stop recording." : "Trace the dotted line.", Layout.drawCue, 400, 185.85 + dy
    )
    if ask {
      Canvas.keyboard(y: Layout.lessonDeckY, held: false, paint: paint, light: 1)
    } else {
      Canvas.image("drawHeld0", Layout.pad)
      Canvas.trace(flow.ink, paint: paint)
    }
  }
  var videoRect: CGRect {
    Layout.movie.offsetBy(dx: 0, dy: stage == .drawReplay ? Layout.reviewInset : 0)
  }
  func review() {
    let drawing = stage == .drawReplay
    let dy = drawing ? Layout.reviewInset : 0
    Canvas.text(drawing ? "Your drawing" : "Your first recording", Layout.review, 400, 55.4 + dy)
    Canvas.card(Layout.player(drawing: drawing))
    Canvas.group {
      let r = videoRect
      NSBezierPath(roundedRect: r, xRadius: Coast.corner, yRadius: Coast.corner).addClip()
      if fixture {
        Canvas.box(r, Coast.corner, Paint.settings)
        let c = Canvas.context
        c.translateBy(x: r.minX + r.width * 0.07, y: r.minY + r.height * 0.105)
        c.scaleBy(x: r.width * 0.86 / bounds.width, y: r.height * 0.83 / bounds.height)
        Canvas.backdrop(stage.sky)
        Canvas.lights()
        Canvas.progress(stage.index)
        if drawing { drawLesson() } else { tryLesson() }
      }
    }
    let seek = Layout.seek.offsetBy(dx: 0, dy: dy)
    targets.append((.seek, seek))
    targets.append((.play, CGRect(x: 216, y: seek.minY, width: 35, height: seek.height)))
    Canvas.transport(seek, paused: paused, position: playback, duration: duration)
    if !drawing { Canvas.text("“Can you see my screen?”", Layout.reviewLine, 400, 375) }
    button("Next", drawing ? 396.4 : 416.5, height: Layout.reviewButtonHeight, arrow: true)
  }
  func hands() {
    let short = stage == .handsLocked || stage == .handsStopped
    Canvas.text("Record hands-free", .title, 400, short ? 209.2 : 205.8)
    switch stage {
    case .handsLocked: Canvas.text("Let go. It keeps recording.", .hands, 400, 268.6)
    case .handsStop:
      Canvas.text("You’re still recording. Press", .hands, 305, 268.6)
      Canvas.chord(422.5, 242.1, Layout.handsKey)
      Canvas.text("to stop.", .hands, 571, 268.6)
    case .handsStopped:
      Canvas.text("Recording stopped.", .hands, 400, 268.6)
      button("Next", 327.7, arrow: true)
    default:
      Canvas.text("Hold", .hands, 216, 268.6)
      Canvas.chord(
        241.8, 242.1, Layout.handsKey, state: stage == .handsHeld ? .held : .resting, paint: paint,
        light: light)
      Canvas.text("and tap", .hands, 392, 268.6)
      Canvas.key("space", in: Layout.space)
    }
  }
  func practice() {
    let t = reduced ? 10 : elapsed
    let handoff = stage == .copied ? Layout.curve(t / Layout.arrive) : stage.chat ? 1 : 0
    let grow = stage == .done ? Layout.curve(t / Layout.grow, growing: true) : 0
    Canvas.site(handoff, grow)
    if [.juniperHeld, .juniperCircle, .juniperCircled].contains(stage) {
      let alpha =
        stage == .juniperCircled
        ? max(0, min(1, 1 - (t - Layout.guideDelay) / Layout.guideFade)) : 1
      Canvas.group(alpha) { Canvas.ring(flow.sectors, paint: paint, time: t, reduced: reduced) }
    }
    if stage.chat {
      Canvas.group {
        Canvas.context.translateBy(x: 0, y: (1 - handoff) * Layout.chatLift)
        composer()
      }
    }
    Canvas.group {
      if stage != .juniperCircle {
        Canvas.context.translateBy(x: 0, y: Layout.cueLift * (1 - Layout.curve(t / Layout.cue)))
      }
      switch stage {
      case .juniperHold:
        Canvas.text("Hold", .guide, 266, 95)
        Canvas.chord(295.2, 71, Layout.key, state: .guide)
        Canvas.text("to start recording", .guide, 480, 95)
      case .juniperHeld, .juniperCircle: Canvas.text("Circle the Subscribe button", .guide, 400, 96)
      case .juniperCircled: Canvas.speech("Say “Make this button bigger”", .guide, 96, elapsed)
      case .juniperStop: Canvas.text("Let go to stop recording", .guide, 400, 96)
      case .copied, .pasted:
        let paste = stage == .copied
        Canvas.text("Press", .guide, paste ? 296 : 312, 85)
        if paste {
          Canvas.key("command", in: Layout.command, state: .guide)
          Canvas.key("V", in: Layout.v, state: .guide)
        } else {
          Canvas.key("return", in: Layout.enter, state: .guide)
        }
        Canvas.text(paste ? "to paste" : "to send", .guide, paste ? 490 : 477, 85)
        targets.append((.advance, Layout.keyTarget))
      case .done: if t >= Layout.next { button("Next", 62, arrow: true) }
      default: break
      }
    }
  }
  func composer() {
    Canvas.box(
      Layout.composer(empty: stage == .copied, reply: stage == .done), Layout.chatRadius,
      Paint.button, Paint.keyBorder)
    Canvas.image("agents\(flow.agent)", Layout.chatLogo)
    Canvas.text(agentName, Layout.label, 235.8, 367.8, left: true)
    if stage == .done {
      Canvas.text("I made the Subscribe button bigger.", Layout.message, 206, 397.5, left: true)
      return
    }
    var r = Layout.chatBox
    if stage == .copied { r.size.height = Layout.emptyHeight }
    Canvas.box(r, Coast.corner, Paint.composer, Paint.keyBorder)
    targets.append((.advance, r))
    if stage == .pasted {
      for (i, line) in Layout.example.split(separator: "\n").enumerated() {
        Canvas.text(
          String(line), i == 2 ? Layout.path : Layout.message, 216.3,
          401.7 + Layout.chatLine * Double(i), i == 2 ? Paint.path : .white, left: true)
      }
    }
    if reduced || elapsed.truncatingRemainder(dividingBy: Layout.blink) < Layout.blink / 2 {
      Canvas.box(Layout.caret(empty: stage == .copied), 0, .white)
    }
  }
}
