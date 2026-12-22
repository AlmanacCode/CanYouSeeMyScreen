import AppKit
import Coast

extension Desk {
    private static let menuStyle = TypeStyle(14, 540, -0.14)

    func popup(_ names: [String], _ active: Int, _ rect: CGRect, _ select: @escaping (Int) -> Void) {
        let menu = NSMenu()
        for (i, name) in names.enumerated() {
            let item = NSMenuItem(title: name, action: #selector(selected(_:)), keyEquivalent: "")
            item.target = self
            item.tag = i
            item.state = i == active ? .on : .off
            item.representedObject = select
            menu.addItem(item)
        }
        menu.popUp(positioning: nil, at: .init(x: rect.minX, y: rect.maxY + 5), in: self)
    }
    @objc func selected(_ item: NSMenuItem) {
        (item.representedObject as? (Int) -> Void)?(item.tag)
        needsDisplay = true
    }
    /// A button that opens the system's own menu.
    private func choose(
        _ title: String, _ names: [String], _ active: Int, _ label: String, width: Double, middle: Double,
        _ select: @escaping (Int) -> Void
    ) {
        let r = CGRect(x: Self.right - Self.inset - width, y: middle - 16, width: width, height: 32)
        Canvas.box(r, 6, over(r) ? Paint.controlHover : Paint.control)
        Canvas.line(label, Self.menuStyle, r.minX + 12, r.midY, width: width - 44)
        Canvas.chevron(
            .init(x: r.maxX - 23, y: r.midY - 6, width: 12, height: 12),
            open: glide.value("menu." + title, openMenu == title ? 1 : 0, 0.2))
        hit(r, title + ", " + label) { [unowned self] in
            openMenu = title
            needsDisplay = true
            popup(names, active, r, select)
            openMenu = nil
        }
    }

    // MARK: Recording

    func recording() {
        var y = section("Voice", 82)
        let devices = owner.devices, mic = owner.prefs.microphone
        let microphones = ["System default"] + devices.map(\.1)
        let current = devices.firstIndex { $0.0 == mic }.map { $0 + 1 }
        let microphone = current.map { microphones[$0] } ?? (mic == nil ? "System default" : "Unplugged · System default")
        let voices = ["Wispr Flow", "Apple Speech"], voice = owner.prefs.voice == .wispr ? 0 : 1
        let width = min(260, max(172, [microphone, voices[voice]].map {
            ceil(Canvas.width($0, Self.menuStyle)) + 46
        }.max()!))
        card(y, 100)
        let middle = y + 25
        y = row("Microphone", y, first: true)
        choose("Microphone", microphones, current ?? 0, microphone, width: width, middle: middle) { [unowned self] i in
            owner.prefs.microphone = i == 0 ? nil : devices[i - 1].0
            owner.applyCapture()
        }
        y = row("Transcription", y)
        choose("Transcription", voices, voice, voices[voice], width: width, middle: middle + 50) { [unowned self] i in
            if i == 0 && !owner.wispr {
                notice = "Install Wispr Flow to use it for transcription."
                return
            }
            owner.prefs.voice = i == 0 ? .wispr : .apple
        }

        y = section("Video", y + 18)
        card(y, 100)
        let edge = Self.right - Self.inset
        let sizes = ["720p", "1080p"], rates = [15, 30, 60], rateNames = rates.map { "\($0) fps" }
        segment(
            sizes, owner.prefs.height == 1080 ? 1 : 0, x: edge - Self.segmentWidth(sizes), y: y + 9
        ) { [unowned self] i in
            owner.prefs.height = [720, 1080][i]
            owner.applyCapture()
        }
        y = row("Resolution", y, first: true)
        segment(
            rateNames, rates.firstIndex(of: owner.prefs.fps)!, x: edge - Self.segmentWidth(rateNames), y: y + 9
        ) { [unowned self] i in
            owner.prefs.fps = rates[i]
            owner.applyCapture()
        }
        y = row("Frame rate", y)

        y = section("Saved frames", y + 18)
        subtitles(y)
    }
    private func subtitles(_ y: Double) {
        let on = owner.prefs.subtitles
        let strip = 25 * glide.value("subtitles", on ? 1 : 0, 0.28)
        card(y, 116 + strip)
        let frame = CGRect(x: Self.left + 12, y: y + 12, width: 188, height: 92 + strip)
        Canvas.group {
            NSBezierPath(roundedRect: frame, xRadius: 6, yRadius: 6).addClip()
            Canvas.box(frame, 0, Paint.player)
            example(.init(x: frame.minX, y: frame.minY, width: frame.width, height: 92))
            Canvas.text(
                "#2 · 3.1s  Make this button bigger.", .init(10.5, 560, -0.1), frame.minX + 8, frame.minY + 104.5, .white,
                left: true)
        }
        Canvas.box(frame, 6, .clear, Paint.foreground.withAlphaComponent(0.1))
        let x = frame.maxX + 16, edge = Self.right - Self.inset
        Canvas.text("Subtitles", Self.rowStyle, x, frame.midY - 18, Paint.label, left: true)
        Canvas.paragraph(
            "Puts your words under each frame your agent opens.", Self.detailStyle,
            .init(x: x, y: frame.midY - 8, width: edge - 54 - x, height: 36), leading: 18, Paint.secondary)
        toggle("Subtitles on saved frames", on, right: edge, middle: frame.midY) { [unowned self] in
            owner.prefs.subtitles.toggle()
        }
    }

    /// The corner of the practice website with its button circled, as in the lessons.
    private func example(_ r: CGRect) {
        guard let site = Canvas.picture("juniperHold0") else { return }
        Canvas.group {
            NSBezierPath(rect: r).addClip()
            let width = 268.0, height = width * site.size.height / site.size.width
            let page = CGRect(x: r.minX - 8, y: r.maxY + 4 - height, width: width, height: height)
            Canvas.cover(site, page)
            let button = CGRect(x: page.minX + 0.086 * width, y: page.minY + 0.78 * height, width: 36, height: 12.5)
            Canvas.box(button, 2, Paint.subscribe)
            Canvas.text("Subscribe", .init(6, 650), button.midX, button.midY)
            let ring = NSBezierPath(ovalIn: button.insetBy(dx: -8, dy: -6.5))
            ring.lineWidth = 2.4
            Paint().drawing.setStroke()
            ring.stroke()
        }
    }

    // MARK: Agents

    func agents() {
        small("Turn on the agents you want to use with your recordings.", 91)
        let width = (Self.right - Self.left - 9) / 2
        for (i, name) in Layout.agents.enumerated() {
            let r = CGRect(
                x: Self.left + Double(i % 2) * (width + 9), y: 114 + Double(i / 2) * 69, width: width, height: 60)
            Canvas.box(r, 10, Paint.card, Paint.divider)
            Canvas.image("agents" + String(i), .init(x: r.minX + 13, y: r.midY - 15, width: 30, height: 30))
            let active = owner.connected.contains(i)
            let failure = owner.connectionErrors[i]
            let retry = active ? "Retry disconnecting." : "Retry connecting."
            let status = owner.changing.contains(i) ? "Updating…" : failure == nil ? nil : retry
            Canvas.text(
                name, .init(14.5, 560, -0.145), r.minX + 54, r.midY - (status == nil ? 0 : 9), Paint.label, left: true)
            if let status { small(status, r.midY + 10, x: r.minX + 54) }
            if owner.installed.contains(i) || active {
                let label = (active ? "Disconnect " : "Connect ") + name
                toggle(
                    label + ((failure ?? status).map { ", " + $0 } ?? ""), active, right: r.maxX - 13, middle: r.midY
                ) { [unowned self] in owner.toggleAgent(i) }
            } else {
                let style = TypeStyle(12, 430, -0.12)
                Canvas.text(
                    "Not installed", style, r.maxX - 13 - Canvas.width("Not installed", style), r.midY, Paint.secondary,
                    left: true)
            }
        }
        small("Each connected agent gets the recording skill and the cysms command.", 404)
    }
}
