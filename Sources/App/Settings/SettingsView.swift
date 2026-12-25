import AppKit
import Coast
import ServiceManagement
import Shortcut

extension Desk {
    static let sidebar = 204.0
    static let left = sidebar + 40, right = size.width - 40, inset = 14.0
    static let rowStyle = TypeStyle(15, 540, -0.15), detailStyle = TypeStyle(13, 440, -0.13)
    static let sectionStyle = TypeStyle(14.5, 600, -0.145)

    func settings() {
        let names = ["General", "Recording", "Drawing", "Agents", "Storage"]
        side(names)
        Canvas.text(names[page.rawValue], .init(27, 670, -1.08), Self.left, 51, Paint.label, left: true)
        switch page {
        case .general: general()
        case .recording: recording()
        case .drawing: drawing()
        case .connections: agents()
        case .storage: storage()
        case .library: break
        }
    }
    private func side(_ names: [String]) {
        let panel = CGRect(x: 0, y: 0, width: Self.sidebar, height: bounds.height)
        Canvas.box(panel, 0, Paint.sidebar)
        Canvas.group {
            NSBezierPath(rect: panel).addClip()
            let coast = CGRect(x: -4, y: 250, width: 208, height: 430)
            Canvas.context.beginTransparencyLayer(auxiliaryInfo: nil)
            if let night = Canvas.picture("coastNight") { Canvas.cover(night, coast) }
            // The sky fades out under the list.
            Canvas.context.setBlendMode(.destinationIn)
            NSGradient(colors: [.clear, .white], atLocations: [0, 1], colorSpace: .sRGB)!
                .draw(
                    from: .init(x: 0, y: coast.minY + 17), to: .init(x: 0, y: coast.minY + 198),
                    options: [.drawsBeforeStartingLocation, .drawsAfterEndingLocation])
            Canvas.context.endTransparencyLayer()
        }
        Canvas.box(.init(x: panel.maxX - 1, y: 0, width: 1, height: panel.height), 0, Paint.divider)
        Canvas.text("Settings", .init(18, 660, -0.45), 18, 66, Paint.label, left: true)
        let icons: [Canvas.AppIcon] = [.general, .recording, .drawing, .agents, .storage]
        for (i, name) in names.enumerated() {
            let r = CGRect(x: 10, y: 90 + Double(i) * 40, width: panel.width - 21, height: 38)
            let selected = i == page.rawValue
            let waiting = i == 0 && !selected && owner.openClash != nil
            if selected || over(r) {
                Canvas.box(r, 7, selected ? Paint.control : Paint.foreground.withAlphaComponent(0.06))
            }
            Canvas.appIcon(
                icons[i], in: .init(x: 20, y: r.midY - 9, width: 18, height: 18),
                color: selected ? Paint.accent : Paint.secondary)
            Canvas.text(
                name, .init(14.5, selected ? 610 : 500, -0.145), 49, r.midY, selected ? .white : Paint.instruction,
                left: true)
            if waiting { dot(.init(x: r.maxX - 13.5, y: r.midY), radius: 3.5) }
            hit(r, name + (selected ? ", selected" : waiting ? ", shortcut needs attention" : "")) { [unowned self] in
                navigate(Page(rawValue: i)!)
            }
        }
        let back = CGRect(x: 10, y: bounds.height - 50, width: panel.width - 21, height: 38)
        Canvas.box(back, 7, Paint.night.withAlphaComponent(over(back) ? 0.9 : 0.62))
        Canvas.appIcon(.back, in: .init(x: 20, y: back.midY - 9, width: 18, height: 18), color: .white)
        Canvas.text("Recordings", .init(14.5, 500, -0.145), 49, back.midY, .white, left: true)
        hit(back, "Recordings") { [unowned self] in navigate(.library) }
    }

    // MARK: Parts every page is built from. Each takes the top and returns the next one.

    func section(_ name: String, _ y: Double, value: String = "") -> Double {
        Canvas.text(name, Self.sectionStyle, Self.left, y + 9.8, Paint.label, left: true)
        if !value.isEmpty {
            let style = TypeStyle(14.5, 470, -0.145)
            Canvas.text(value, style, Self.right - Canvas.width(value, style), y + 9.8, Paint.secondary, left: true)
        }
        return y + 27.6
    }
    func small(_ text: String, _ y: Double, x: Double = left) {
        Canvas.text(text, Self.detailStyle, x, y, Paint.secondary, left: true)
    }
    func card(_ y: Double, _ height: Double) {
        Canvas.box(.init(x: Self.left, y: y, width: Self.right - Self.left, height: height), 10, Paint.card, Paint.divider)
    }
    func row(_ name: String, _ y: Double, detail: String = "", height: Double = 50, first: Bool = false) -> Double {
        if !first {
            Canvas.box(
                .init(x: Self.left + Self.inset, y: y, width: Self.right - Self.left - 2 * Self.inset, height: 1), 0,
                Paint.divider)
        }
        let middle = y + height / 2
        Canvas.text(
            name, Self.rowStyle, Self.left + Self.inset, middle - (detail.isEmpty ? 0 : 9), Paint.label, left: true)
        if !detail.isEmpty { small(detail, middle + 10, x: Self.left + Self.inset) }
        return y + height
    }
    /// Something needs an answer. 100 points high, and it unfolds with the card it is in.
    func question(
        _ title: String, _ detail: String, _ y: Double, open: Double, icon: NSImage? = nil,
        _ buttons: [(String, Look, () -> Void)]
    ) {
        guard open > 0 else { return }
        let before = targets.count
        Canvas.group {
            let r = CGRect(x: Self.left + 6, y: y, width: Self.right - Self.left - 12, height: 100)
            NSBezierPath(rect: .init(x: Self.left, y: y, width: Self.right - Self.left, height: 106 * open)).addClip()
            Canvas.box(r, 7, Paint.lantern.withAlphaComponent(0.12), Paint.lantern.withAlphaComponent(0.28))
            var x = r.minX + 12
            if let icon {
                icon.draw(
                    in: .init(x: x, y: r.minY + 12, width: 34, height: 34), from: .zero, operation: .sourceOver,
                    fraction: 1, respectFlipped: true, hints: nil)
                x += 46
            }
            Canvas.text(title, .init(14.5, 620, -0.145), x, r.minY + 22, Paint.noticeTitle, left: true)
            Canvas.text(detail, Self.detailStyle, x, r.minY + 41, Paint.noticeText, left: true)
            var shelf = Shelf(x: x, y: r.minY + 60)
            for (name, look, action) in buttons { button(name, on: &shelf, look, action) }
        }
        if open < 1 { targets.removeSubrange(before...) }
    }

    // MARK: General

    private func general() {
        var y = section("Recording shortcut", 82)
        let clash = binding ? nil : owner.openClash
        let open = glide.value("clash", clash == nil ? 0 : 1, 0.3)
        card(y, 94 + 106 * open)
        shortcut(y)
        if let clash = clash ?? owner.clash {
            question(
                clash.title(owner.prefs.labels), clash.detail, y + 94, open: open, icon: clashIcon,
                [
                    ("Choose other keys", .white, { [unowned self] in bind() }),
                    ("Keep these", .plain, { [unowned self] in owner.accept(clash) }),
                ])
        }
        y = section("App behavior", y + 94 + 106 * open + 18)
        card(y, owner.updates.available ? 208 : 154)
        let edge = Self.right - Self.inset
        toggle("Paste automatically", owner.prefs.autoPaste, right: edge, middle: y + 27) { [unowned self] in
            owner.prefs.autoPaste.toggle()
        }
        y = row(
            "Paste automatically", y, detail: "Pastes if the same text field stays focused.", height: 54,
            first: true)
        toggle("Open at login", owner.login, right: edge, middle: y + 25) { [unowned self] in
            Task {
                do {
                    if owner.login {
                        try await SMAppService.mainApp.unregister()
                    } else {
                        try await owner.services.login()
                    }
                } catch { notice = "Open Login Items in System Settings to change this." }
                owner.activated()
            }
        }
        y = row("Open at login", y)
        toggle("Show in Dock", owner.prefs.dock, right: edge, middle: y + 25) { [unowned self] in
            let show = !owner.prefs.dock
            if NSApp.setActivationPolicy(show ? .regular : .accessory) {
                owner.prefs.dock = show
            } else {
                notice = "Couldn’t change the Dock icon. Reopen the app."
            }
        }
        y = row("Show in Dock", y)
        if owner.updates.available {
            toggle("Check for updates", owner.updates.automatic, right: edge, middle: y + 27) { [unowned self] in
                owner.updates.automatic.toggle()
                needsDisplay = true
            }
            var shelf = Shelf(x: edge - 38 - 12, y: y + 13, leftward: true)
            button(owner.updates.waiting == nil ? "Check now" : "Update", on: &shelf) { [unowned self] in owner.update() }
            y = row("Check for updates", y, detail: "You have version \(Updates.version).", height: 54)
        }
        guard let issue = owner.permission else { return }
        var shelf = Shelf(x: Self.left, y: y + 14, height: 32)
        let name = issue == .screen ? "Screen recording" : issue == .keys ? "Accessibility" : "Microphone"
        button("Open Settings · \(name) is off", on: &shelf) { [unowned self] in
            Task {
                do { try await owner.services.request(issue) } catch {
                    notice = "Open Privacy & Security in System Settings."
                }
            }
        }
    }
    private func shortcut(_ y: Double) {
        let labels = binding
            ? Preferences.labels(flags) + (key == nil ? [] : [owner.prefs.letter]) : owner.prefs.labels
        let x = Self.left + Self.inset
        var keys = Shelf(x: x, y: y + 14, height: 66, gap: 7)
        if binding {
            let well = CGRect(x: x, y: y + 14, width: 214, height: 66)
            Canvas.box(well, 8, Paint.window, Paint.selection, 2)
            if labels.isEmpty { Canvas.text("Press the new shortcut", .init(15, 560, -0.15), well.midX, well.midY) }
        }
        for name in labels { Canvas.key(name, in: keys.take(66), state: .settings) }
        var shelf = Shelf(x: Self.right - Self.inset, y: y + 33, leftward: true)
        button(binding ? "Cancel" : "Change", on: &shelf) { [unowned self] in
            if binding { cancelBinding() } else { bind() }
        }
        if !binding, owner.prefs.shortcut.codes != Shortcut.standard.codes {
            button("Reset", on: &shelf, spoken: "Reset to function and control") { [unowned self] in
                owner.replaceShortcut(.standard, start: true)
            }
        }
        let start = (binding ? x + 221 : keys.x) + 9
        let hint = binding
            ? bindingHint ?? "Hold two keys together, then let go."
            : owner.clash.map { owner.prefs.acceptedClashes.contains($0.id) ? $0.accepted : "" } ?? shortcutNote
        Canvas.paragraph(
            hint.isEmpty ? "Hold to record. Press space while holding to go hands-free." : hint,
            .init(14, 450, -0.14), .init(x: start, y: y + 14, width: shelf.x - 8 - start, height: 66), leading: 20,
            Paint.secondary, centered: true)
    }
    func bind() {
        guard owner.coordinator.phase.acceptsRecording else {
            notice = "Wait until the recording finishes before changing the shortcut."
            return
        }
        binding = true
        owner.coordinator.shortcut.suspend()
        needsDisplay = true
    }
}
