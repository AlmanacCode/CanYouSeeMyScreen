import AppKit
import Coast
import Recording
import ServiceManagement

extension Desk {
    func segment(
        _ names: [String], _ active: Int, _ x: Double, _ y: Double, _ width: Double,
        _ select: @escaping (Int) -> Void
    ) {
        Canvas.box(.init(x: x, y: y, width: width, height: 32), 9, Paint.divider)
        let w = (width - 5) / Double(names.count)
        for (i, name) in names.enumerated() {
            let r = CGRect(x: x + 2.5 + Double(i) * w, y: y + 2.5, width: w, height: 27)
            Canvas.cap(
                name, r, i == active ? .white : Paint.secondary, fill: i == active ? Paint.settings : .clear)
            hit(r, name + (i == active ? ", selected" : "")) { select(i) }
        }
    }
    func settings() {
        Canvas.box(.init(x: 0, y: 0, width: 213, height: 518), 0, Paint.sidebar)
        Canvas.box(.init(x: 212, y: 0, width: 1, height: 518), 0, Paint.divider)
        let names = ["General", "Recording", "Drawing", "Agents", "Storage", "Recordings"]
        let icons: [Canvas.AppIcon] = [.general, .recording, .drawing, .agents, .storage, .back]
        (owner.logo ?? NSApp.applicationIconImage!).draw(in: .init(x: 23, y: 56, width: 36, height: 36))
        Canvas.label("Settings", 67, 74, 18.1, 660)
        for (i, name) in names.enumerated() {
            let y = i == 5 ? 459 : 106.6 + Double(i) * 42.65
            let r = CGRect(x: 12.5, y: y, width: 187, height: 40)
            let selected = i == page.rawValue
            if selected { Canvas.box(r, 7, Paint.control) }
            Canvas.appIcon(
                icons[i], in: .init(x: 25, y: y + 11, width: 18, height: 18),
                color: selected ? Paint.accent : Paint.secondary
            )
            Canvas.label(name, 54, y + 20, 14.9, selected ? 610 : 520, selected ? .white : Paint.instruction)
            hit(r, name + (selected ? ", selected" : "")) { [unowned self] in navigate(Page(rawValue: i)!) }
        }
        Canvas.group {
            Canvas.label(names[page.rawValue], 255, 59, 26.88, 660)
            switch page {
            case .general: general()
            case .recording: recording()
            case .drawing: drawing()
            case .connections: agents()
            case .storage: storage()
            case .library: break
            }
        }
    }
    func small(_ text: String, _ y: Double, _ x: Double = 255) {
        Canvas.label(text, x, y, 13.76, 430, Paint.secondary)
    }
    func group(_ y: Double, _ h: Double, _ split: Double) {
        Canvas.groupCard(.init(x: 255, y: y, width: 578, height: h))
        Canvas.box(.init(x: 272, y: split, width: 544, height: 1), 0, Paint.divider)
    }
    func toggle(_ title: String, _ on: Bool, _ y: Double, _ action: @escaping () -> Void) {
        let r = CGRect(x: 781, y: y, width: 35, height: 21)
        Canvas.toggle(on, r)
        hit(r, title + (on ? ", on" : ", off"), action)
    }
    func general() {
        Canvas.label("Recording shortcut", 255, 112, 14.88, 590)
        Canvas.groupCard(.init(x: 255, y: 133, width: 578, height: 135))
        let labels =
            binding
            ? Preferences.labels(flags) + (key == nil ? [] : [owner.prefs.letter])
            : owner.fixture ? ["fn", "control"] : owner.prefs.labels
        if binding {
            Canvas.box(
                .init(x: 274, y: 152, width: 191, height: 63), 9, Paint.window, Paint(choice: color).drawing, 2)
            if labels.isEmpty { Canvas.label("Press the new shortcut", 369, 183, 16, 520, center: true) }
        }
        for (i, key) in labels.enumerated() {
            Canvas.key(key, in: .init(x: 274 + Double(i) * 68.5, y: 152, width: 63, height: 63), state: .settings)
        }
        button(binding ? "Cancel" : "Change", .init(x: 743, y: 167, width: 73, height: 33)) { [unowned self] in
            if binding {
                cancelBinding()
            } else if !owner.coordinator.phase.live {
                binding = true
                owner.coordinator.shortcut.suspend()
            } else {
                notice = "Stop recording before changing the shortcut."
            }
        }
        if binding || shortcutNote.isEmpty {
            small(
                binding
                ? bindingHint ?? "Hold the keys together, then let go."
                : "Hold to record. Press space while holding to go hands-free.", 239, 274)
        } else {
            Canvas.label(shortcutNote, 274, 239, Coast.detailSize, 520, Paint.accent)
        }
        Canvas.label("App behavior", 255, 289, 14.88, 590)
        group(307, 149, 365)
        Canvas.label("Paste automatically", 272, 324)
        small("Pastes at your cursor when you let go and also copies the recording.", 346, 272)
        toggle("Paste automatically", owner.prefs.autoPaste, 325) { [unowned self] in
            owner.prefs.autoPaste.toggle()
            needsDisplay = true
        }
        Canvas.box(.init(x: 272, y: 408, width: 544, height: 1), 0, Paint.divider)
        Canvas.label("Open at login", 272, 386)
        toggle("Open at login", owner.login, 376) { [unowned self] in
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
        Canvas.label("Show in Dock", 272, 432)
        toggle("Show in Dock", !owner.fixture && owner.prefs.dock, 421) { [unowned self] in
            let show = !owner.prefs.dock
            if NSApp.setActivationPolicy(show ? .regular : .accessory) {
                owner.prefs.dock = show
            } else {
                notice = "Couldn’t change the Dock icon. Reopen the app."
            }
        }
        if !owner.fixture, let issue = owner.permission {
            button(
                "Open Settings · "
                    + (issue == .screen ? "Screen recording" : issue == .keys ? "Accessibility" : "Microphone")
                    + " is off", .init(x: 255, y: 465, width: 330, height: 33)
            ) { [unowned self] in
                Task {
                    do { try await owner.services.request(issue) } catch {
                        notice = "Open Privacy & Security in System Settings."
                    }
                }
            }
        }
    }
}
