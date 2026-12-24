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

        y = section("Shared videos", y + 18)
        card(y, 54)
        let subtitles = "Add subtitles by default"
        toggle(subtitles, owner.prefs.shareSubtitles, right: edge, middle: y + 27) { [unowned self] in
            owner.prefs.shareSubtitles.toggle()
        }
        _ = row(subtitles, y, detail: "People can read what you said with the sound off.", height: 54, first: true)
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
        small("Each connected agent gets the recording skill and the see command.", 404)
    }
}
