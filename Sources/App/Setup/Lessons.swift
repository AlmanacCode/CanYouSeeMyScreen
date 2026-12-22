import AppKit
import Coast

extension SetupView {
    func tryLesson() {
        Canvas.card(Layout.tryCard)
        Canvas.keyboard(y: Layout.deckY, keys: flow.keys, paint: paint)
        if stage == .tryHold {
            spokenText("Hold function and control", Layout.tryTitle, 400, 310.2)
        } else {
            Canvas.speech("Say “Can you see my screen?”", Layout.tryTitle, 310.2, elapsed)
        }
        spokenText(
            stage == .tryHold ? "They’re at the bottom left of your keyboard." : stopCue,
            Layout.lessonBody, 400, 346.4, Paint.instruction)
    }

    var stopCue: String {
        flow.locked ? "Press function to stop." : "Let go when you’re done."
    }

    func drawLesson() {
        let ask = stage == .drawAsk
        let dy = ask ? Layout.keyboardInset : 0
        Canvas.card(Layout.drawCard.insetBy(dx: 0, dy: dy))
        spokenText(ask ? "Hold function and control" : "Move the pointer to draw", Layout.drawTitle, 400, 128.8 + dy)
        spokenText(ask ? "Then move the pointer to draw." : stopCue, Layout.drawCue, 400, 185.85 + dy)
        if ask {
            Canvas.keyboard(y: Layout.lessonDeckY, keys: flow.keys, paint: paint)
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
        spokenText(drawing ? "Your drawing" : "Your first recording", Layout.review, 400, 55.4 + dy)
        Canvas.card(Layout.player(drawing: drawing))
        if fixture, let (media, image) = preview[stage] {
            let player = RecordingPlayer(frame: playerFrame)
            player.render(media, image: image, at: stage.replayFraction, in: playerFrame)
        }
        let metrics = RecordingPlayer.Transport.waveform.metrics
        targets.append((.play, metrics.play(in: playerFrame)))
        targets.append((.seek, metrics.seek(in: playerFrame)))
        if !drawing {
            let text = flow.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
            let line = text.isEmpty ? "No speech detected." : "“" + text + "”"
            instructions.append(line)
            Canvas.notice(line, in: .init(x: 222, y: 360, width: 356, height: 30), style: Layout.reviewLine)
        }
        button("Next", drawing ? 396.4 : 416.5, height: Layout.reviewButtonHeight, arrow: true)
    }
    static let handsStopDelay = 2.3

    func hands() {
        Canvas.card(Layout.tryCard)
        let stop = stage == .handsStop && elapsed >= Self.handsStopDelay
        let cue: String
        switch stage {
        case .handsLocked: cue = "Great work! You can let go of all three keys."
        case .handsStop: cue = stop ? "Press function to stop." : "Hands off the keys. Say “My hands are free.”"
        case .handsStopped: cue = "Recording stopped."
        case .handsHeld: cue = "Keep holding both keys and tap space."
        default: cue = "Hold function and control, then tap space."
        }
        let released = stage == .handsStop || stage == .handsStopped
        Canvas.keyboard(
            y: Layout.deckY,
            keys: released ? [] : (stage == .handsLocked || stage == .handsHeld ? [.maskSecondaryFn, .maskControl] : flow.keys),
            paint: paint,
            space: stage == .handsLocked ? .held : released ? nil : .hot,
            highlight: released ? (stop ? .maskSecondaryFn : []) : [.maskSecondaryFn, .maskControl])
        let locked = stage == .handsLocked || stage == .handsStop
        spokenText(locked ? "Recording hands-free" : "Record hands-free", Layout.tryTitle, 400, 310.2)
        let fade = stage == .handsStop ? min(elapsed, abs(elapsed - Self.handsStopDelay)) : elapsed
        Canvas.group(reduced ? 1 : Layout.curve(fade / 0.18)) {
            spokenText(cue, Layout.lessonBody, 400, 346.4, Paint.instruction)
        }
        if stage == .handsStopped { button("Next", 414, arrow: true) }
    }
    func practice() {
        let t = reduced ? 10 : elapsed
        let handoff = stage.chat ? Layout.curve(t / Layout.arrive) : 0
        let grow = stage == .done ? Layout.curve(t / Layout.grow, growing: true) : 0
        Canvas.site(stage == .done ? 1 : handoff, grow)
        if stage == .juniperHeld {
            Canvas.group(flow.ink.isEmpty ? 1 : 0.35) { Canvas.ring(paint) }
            Canvas.trace(flow.ink, paint: paint)
        }
        if stage.chat {
            Canvas.group(stage == .done ? 1 : handoff) {
                if stage != .done {
                    Canvas.context.translateBy(x: 0, y: (1 - handoff) * Layout.chatLift)
                }
                composer()
            }
        }
        switch stage {
        case .juniperHold:
            spokenText("Hold", .guide, 266, 95)
            Canvas.chord(295.2, 71, Layout.key, state: .guide, paint: paint, keys: flow.keys)
            spokenText("to start recording", .guide, 480, 95)
        case .juniperHeld:
            spokenText("Say “Make this button bigger.”", .guide, 400, 79)
            spokenText(stopCue, Layout.message, 400, 107, Paint.instruction)
        case .receiving:
            spokenText("Finishing recording…", .guide, 400, 85)
        case .manual:
            spokenText("Press ⌘V to paste", .guide, 400, 85)
        case .pasted:
            spokenText("Press", .guide, 312, 85)
            Canvas.key("return", in: Layout.enter, state: .guide)
            spokenText("to send", .guide, 477, 85)
        case .done:
            if t >= Layout.next { button("Next", 62, arrow: true) }
        default: break
        }
    }

    func composer() {
        Canvas.group {
            Canvas.context.setShadow(
                offset: CGSize(width: 0, height: -12.5), blur: 31.25,
                color: Paint.panelShadow.cgColor)
            Canvas.box(Layout.composer(reply: stage == .done), Layout.chatRadius,
                       Paint.button, Paint.keyBorder)
        }
        Canvas.image("agents\(flow.agent)", Layout.chatLogo)
        spokenText(agentName, Layout.label, 235.8, 367.8, left: true)
        if stage == .done {
            spokenText("I made the Subscribe button bigger.", Layout.message, 206, 397.5, left: true)
            return
        }
        let r = Layout.chatBox
        Canvas.box(r, Coast.corner, Paint.composer, Paint.keyBorder)
        let text = flow.draft
        if stage == .pasted { targets.append((.advance, Layout.enter)) }
        if text.isEmpty {
            Canvas.box(.init(x: 216, y: 393, width: 1.5, height: 18), 0, .white)
            return
        }
        instructions.append(text)
        let lines = text.split(whereSeparator: \.isNewline)
        let rows = lines.count > 3 ? [lines.first!] + Array(lines.suffix(2)) : Array(lines)
        Canvas.group {
            for (i, line) in rows.enumerated() {
                let path = line.hasPrefix("@~/")
                let style = path ? Layout.path : Layout.message
                let paragraph = NSMutableParagraphStyle()
                paragraph.lineBreakMode = path ? .byTruncatingMiddle : .byTruncatingTail
                let rect = CGRect(x: 216, y: 392 + Layout.chatLine * Double(i), width: r.width - 20, height: 20)
                let delay = Double(i - firstNewLine) * 0.055
                let reveal = revealingPaste && i >= firstNewLine
                    ? Layout.curve((elapsed - insertedAt - delay) / 0.2) : 1
                Canvas.group(reveal) {
                    (String(line) as NSString).draw(
                        in: rect.offsetBy(dx: 0, dy: 5 * (1 - reveal)),
                        withAttributes: [
                            .font: Coast.font(style.size, 400),
                            .foregroundColor: path ? Paint.path : NSColor.white,
                            .paragraphStyle: paragraph,
                        ])
                }
            }
        }
    }
}
