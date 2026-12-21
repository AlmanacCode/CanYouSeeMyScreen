import AppKit
import Coast

extension Desk {
    func popup(_ names: [String], _ rect: CGRect, _ select: @escaping (Int) -> Void) {
        let menu = NSMenu()
        for (i, name) in names.enumerated() {
            let item = NSMenuItem(title: name, action: #selector(selected(_:)), keyEquivalent: "")
            item.target = self
            item.tag = i
            item.representedObject = select
            menu.addItem(item)
        }
        menu.popUp(positioning: nil, at: .init(x: rect.minX, y: rect.maxY), in: self)
    }
    @objc func selected(_ item: NSMenuItem) {
        (item.representedObject as? (Int) -> Void)?(item.tag)
        needsDisplay = true
    }
    func recording() {
        Canvas.label("Voice", 255, 112, 14.88, 590)
        group(133, 123, 194)
        Canvas.label("Microphone", 272, 164)
        let devices = owner.devices
        let mic = owner.prefs.microphone
        let name =
            devices.first { $0.0 == mic }?.1 ?? (mic == nil ? "System default" : "Unplugged · System default")
        let mr = CGRect(x: 615, y: 147, width: 201, height: 33)
        button(
            (owner.fixture ? "System default" : String(name.prefix(25))) + "  ⌄", mr, spoken: "Microphone, " + name
        ) { [unowned self] in
            popup(["System default"] + devices.map { $0.1 }, mr) { [unowned self] i in
                owner.prefs.microphone = i == 0 ? nil : devices[i - 1].0
                owner.applyCapture()
            }
        }
        Canvas.label("Transcription", 272, 226)
        let vr = CGRect(x: 689, y: 209, width: 127, height: 33)
        button(
            (owner.fixture || owner.prefs.voice == .wispr ? "Wispr Flow" : "Apple Speech") + "  ⌄", vr,
            spoken: "Transcription, " + (owner.prefs.voice == .wispr ? "Wispr Flow" : "Apple Speech")
        ) {
            [unowned self] in
            popup(["Wispr Flow", "Apple Speech"], vr) { [unowned self] i in
                if i == 0 && !owner.wispr {
                    notice = "Install Wispr Flow to use it for transcription."
                    return
                }
                owner.prefs.voice = i == 0 ? .wispr : .apple
            }
        }
        if !owner.fixture && owner.prefs.voice == .apple {
            small("Everything stays on this Mac.", 274)
        }
        Canvas.label("Video", 255, 320, 14.88, 590)
        group(340, 122, 401)
        Canvas.label("Resolution", 272, 370)
        Canvas.label("Frame rate", 272, 432)
        segment(["720p", "1080p"], owner.fixture || owner.prefs.height == 1080 ? 1 : 0, 688, 354, 128) {
            [unowned self] i in
            owner.prefs.height = [720, 1080][i]
            owner.applyCapture()
        }
        segment(
            ["15 fps", "30 fps", "60 fps"], owner.fixture ? 1 : [15, 30, 60].firstIndex(of: owner.prefs.fps)!, 621,
            416, 196
        ) { [unowned self] i in
            owner.prefs.fps = [15, 30, 60][i]
            owner.applyCapture()
        }
    }
    func storage() {
        Canvas.label(usage, 255, 123, 33.6, 700)
        Canvas.label("\(owner.clips.count) recordings", 392, 130, 16, 440, Paint.secondary)
        group(173, 122, 234)
        Canvas.label("Recordings folder", 272, 203)
        button("Show in Finder", .init(x: 700, y: 187, width: 116, height: 33)) { [unowned self] in
            Task {
                do {
                    let url = try await owner.archive.folder()
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                } catch { notice = "Couldn’t open Recordings. Check access to Movies." }
            }
        }
        Canvas.label("Delete after", 272, 265)
        let days = owner.fixture ? 0 : owner.prefs.days
        let options = [0, 1, 7, 30]
        segment(["Never", "1 day", "7 days", "30 days"], options.firstIndex(of: days)!, 557, 249, 260) {
            [unowned self] i in
            owner.prefs.days = options[i]
            owner.refresh()
        }
        small(
            days == 0
                ? "Recordings stay until you delete them."
                : "Recordings older than \(days) day\(days==1 ? "" : "s") are deleted.", 314)
        button("Delete all…", .init(x: 255, y: 357, width: 88, height: 33), Paint.destructive) { [unowned self] in
            ask(owner.clips)
        }
    }
    func agents() {
        small("Turn on the agents you want to use with your recordings.", 111)
        for (i, name) in Layout.agents.enumerated() {
            let x = 255 + Double(i % 2) * 294
            let y = 145 + Double(i / 2) * 73.4
            Canvas.box(.init(x: x, y: y, width: 284, height: 64), 8, Paint.card)
            Canvas.image("agents" + String(i), .init(x: x + 12, y: y + 17, width: 30, height: 30))
            let active = owner.connected.contains(i)
            let failure = owner.connectionErrors[i]
            let retry = active ? "Retry disconnecting." : "Retry connecting."
            let status = owner.changing.contains(i) ? "Updating…" : failure == nil ? nil : retry
            Canvas.label(name, x + 52, y + (status == nil ? 32 : 22), 14.8, 540)
            if let status { Canvas.label(status, x + 52, y + 43, Coast.detailSize, 430, Paint.secondary) }
            if owner.installed.contains(i) || active {
                let r = CGRect(x: x + 240, y: y + 22, width: 33, height: 20)
                Canvas.toggle(active, r)
                let label = (active ? "Disconnect " : "Connect ") + name
                hit(r, label + ((failure ?? status).map { ", " + $0 } ?? "")) { [unowned self] in
                    owner.toggleAgent(i)
                }
            } else {
                Canvas.label("Not installed", x + 208, y + 32, 11.6, 430, Paint.secondary)
            }
        }
        small("Each connected agent gets the recording skill and the cysms command.", 455)
    }
}
