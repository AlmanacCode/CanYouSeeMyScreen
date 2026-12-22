import AppKit
import Coast

/// The number and unit being typed for a time of someone's own. Nothing applies until Set.
struct CustomTime {
    static let presets = [24, 168, 720, 0]
    var open: Bool
    var number: String
    var days: Bool
    /// The first digit replaces the number that was there.
    var fresh = true

    init(_ hours: Int) {
        open = !Self.presets.contains(hours)
        days = open && hours % 24 == 0
        number = open ? String(days ? hours / 24 : hours) : "12"
    }
    var limit: Int { days ? 365 : 99 }
    var hours: Int? { Int(number).flatMap { (1...limit).contains($0) ? $0 * (days ? 24 : 1) : nil } }
    mutating func step(_ by: Int) {
        number = String(min(limit, max(1, (Int(number) ?? 0) + by)))
        fresh = true
    }
    mutating func type(_ digit: Character) {
        number = String(((fresh ? "" : number) + String(digit)).prefix(3))
        fresh = false
    }
    mutating func erase() {
        number = fresh ? "" : String(number.dropLast())
        fresh = false
    }
}

extension Desk {
    /// Digits, Delete, the arrows and Return while the custom time is open.
    func type(_ event: NSEvent) -> Bool {
        guard custom?.open == true, asking == nil,
            event.modifierFlags.intersection([.command, .control, .option]).isEmpty
        else { return false }
        switch event.keyCode {
        case 51: custom?.erase()
        case 125, 126: custom?.step(event.keyCode == 126 ? 1 : -1)
        case 36, 76:
            guard focused == nil, let hours = custom?.hours else { return false }
            propose(hours)
        default:
            guard let digit = event.characters?.first, digit.isASCII, digit.isNumber else { return false }
            custom?.type(digit)
        }
        needsDisplay = true
        return true
    }
    private func propose(_ hours: Int) {
        guard hours != owner.prefs.hours else { return }
        asking = owner.changeRetention(to: hours).map { (hours, $0) }
        needsDisplay = true
    }
    enum Answer { case keep, delete }
    /// Nil goes back to the time that was set.
    func answer(_ choice: Answer?) {
        guard let (hours, clips) = asking else { return }
        asking = nil
        switch choice {
        case .keep: owner.keep(clips, true, thenAfter: hours)
        case .delete: owner.deleteOverdue(clips, changingTo: hours)
        case nil: custom = CustomTime(owner.prefs.hours)
        }
        needsDisplay = true
    }

    func storage() {
        let clips = owner.clips
        let total = TypeStyle(36, 690, -1.62)
        Canvas.text(clips.size, total, Self.left, 103, Paint.label, left: true)
        Canvas.text(
            quantity(clips.count, "recording"), .init(15.5, 450, -0.155),
            Self.left + Canvas.width(clips.size, total) + 12, 110.5, Paint.secondary, left: true)

        // Everything below the choices moves when they change, so work the heights out first.
        let hours = owner.prefs.hours, time = custom ?? CustomTime(hours)
        let row1 = 142.0
        let typing = glide.value("custom", time.open ? 1 : 0, 0.3)
        let open = glide.value("asking", asking == nil ? 0 : 1, 0.3)
        if let asking { asked = asking }
        let top = row1 + 50 + 44 * typing, question = top + 31, folder = question + 106 * open
        card(row1, folder + 50 - row1)
        _ = row("Delete after", row1, first: true)
        let names = ["1 day", "7 days", "30 days", "Never", "Custom"], edge = Self.right - Self.inset
        let shown = CustomTime.presets.firstIndex(of: asking?.hours ?? hours) ?? 4
        segment(names, time.open ? 4 : shown, x: edge - Self.segmentWidth(names), y: row1 + 9) { [unowned self] i in
            asking = nil
            if i == 4 {
                custom = CustomTime(hours)
                custom?.open = true
            } else {
                custom?.open = false
                propose(CustomTime.presets[i])
            }
        }
        customRow(time, row1 + 50, open: typing)
        small(
            asking != nil
                ? "Still set to \(hours == 0 ? "Never" : span(hours))."
                : time.open && time.hours == nil
                    ? "Enter a number from 1 to \(time.limit)."
                    : hours == 0
                        ? "Recordings stay until you delete them."
                        : "Recordings are deleted \(span(hours)) after you make them. Ones you keep stay.",
            top + 9, x: Self.left + Self.inset)
        if let asked {
            let n = asked.clips.count
            self.question(
                "\(quantity(n, "recording")) \(n == 1 ? "is" : "are") already older than \(span(asked.hours))",
                "Nothing changes until you choose.", question, open: open,
                [
                    (n == 1 ? "Keep it" : "Keep them", .white, { [unowned self] in answer(.keep) }),
                    (n == 1 ? "Delete it" : "Delete \(n)", .red, { [unowned self] in answer(.delete) }),
                    ("Cancel", .plain, { [unowned self] in answer(nil) }),
                ])
        }
        _ = row("Recordings folder", folder)
        var shelf = Shelf(x: edge, y: folder + 11, leftward: true)
        button("Show in Finder", on: &shelf) { [unowned self] in
            Task {
                do {
                    let url = try await owner.archive.folder()
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                } catch { notice = "Couldn’t open Recordings. Check access to Movies." }
            }
        }
        let loose = clips.filter { !$0.kept }, kept = clips.count - loose.count
        var bottom = Shelf(x: Self.left, y: folder + 64, height: 32, gap: 12)
        button(
            kept == 0 ? "Delete all" : "Delete " + quantity(loose.count, "recording"), on: &bottom, .red,
            enabled: !loose.isEmpty
        ) { [unowned self] in owner.remove(loose) }
        if kept > 0 {
            small(kept == 1 ? "The one you kept stays." : "The \(kept) you kept stay.", bottom.y + 16, x: bottom.x)
        }
    }
    private func customRow(_ time: CustomTime, _ y: Double, open: Double) {
        guard open > 0 else { return }
        let before = targets.count
        Canvas.group {
            NSBezierPath(rect: .init(x: Self.left, y: y, width: Self.right - Self.left, height: 44 * open)).addClip()
            let x = Self.left + Self.inset
            Canvas.box(.init(x: x, y: y, width: 102, height: 32), 7, Paint.track)
            for (sign, dx, name) in [(-1, 0.0, "Less"), (1, 72, "More")] {
                let r = CGRect(x: x + dx, y: y, width: 30, height: 32)
                if over(r) { Canvas.box(r, 6, Paint.track) }
                Canvas.text(sign < 0 ? "−" : "+", .init(17, 500), r.midX, r.midY, over(r) ? .white : Paint.secondary)
                hit(r, name) { [unowned self] in
                    asking = nil
                    custom?.step(sign)
                }
            }
            let field = CGRect(x: x + 30, y: y + 2.5, width: 42, height: 27)
            let style = TypeStyle(14.5, 600, -0.145), width = Canvas.width(time.number, style)
            Canvas.box(field, 5, Paint.window)
            // Selected, so typing replaces it. After that, a caret.
            if time.fresh {
                Canvas.box(
                    .init(x: field.midX - width / 2 - 2, y: field.midY - 9, width: width + 4, height: 18), 2,
                    Paint.selection.withAlphaComponent(0.45))
            } else {
                Canvas.box(.init(x: field.midX + width / 2 + 1, y: field.midY - 9, width: 1.5, height: 18), 0, Paint.accent)
            }
            Canvas.text(time.number, style, field.midX, field.midY)
            let units = ["hours", "days"]
            segment(units, time.days ? 1 : 0, x: x + 110, y: y) { [unowned self] i in
                asking = nil
                custom?.days = i == 1
            }
            var shelf = Shelf(x: Self.right - Self.inset, y: y, height: 32, leftward: true)
            let ready = time.hours != nil && time.hours != owner.prefs.hours && asking == nil
            button("Set", on: &shelf, .white, enabled: ready, spoken: "Set to \(time.number) \(units[time.days ? 1 : 0])") {
                [unowned self] in if let hours = time.hours { propose(hours) }
            }
        }
        if open < 1 { targets.removeSubrange(before...) }
    }
}
