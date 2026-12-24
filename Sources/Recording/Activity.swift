import Foundation

/// One picture worth showing, and the event it shows the result of.
struct Moment: Equatable {
    enum Kind: String { case view, screen, app, mark, click, end }
    /// When the picture is taken.
    var time: Double
    var kind: Kind
    /// When the event itself happened.
    var event: Double
}

/// What the person did while recording, read from the saved events.
struct Activity {
    /// A stroke that turns back on itself, like a circle or an underline drawn twice. Every move of
    /// the pointer draws, so a stroke that only travels is not a mark.
    struct Mark { let start, end: Double; let stroke: Stroke }
    struct Press {
        let point: Point
        let button: Int
        /// False when the recording never saw the button come up.
        let released: Bool
        var time: Double { point.time }
        var name: String { button == 0 ? "left" : button == 1 ? "right" : "button \(button)" }
    }
    /// The recording moved to another display, or another app or window came to the front.
    struct Switch { let time: Double; let kind: Moment.Kind; let name: String }

    let take: Recording
    let duration: Double
    let marks: [Mark]
    let presses: [Press]
    let switches: [Switch]

    init(_ take: Recording) {
        self.take = take
        let duration = take.manifest.duration
        self.duration = duration
        marks = take.events.strokes.compactMap { stroke in
            let p = stroke.points
            guard p.count >= 6, let first = p.first, let last = p.last, last.time <= duration + 1 else { return nil }
            let travel = zip(p, p.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
            guard travel >= 80, hypot(last.x - first.x, last.y - first.y) < travel / 2 else { return nil }
            return Mark(start: first.time, end: last.time, stroke: stroke)
        }
        let clicks = take.events.clicks
        presses = clicks.indices.compactMap { i in
            let click = clicks[i]
            guard click.down, click.point.time <= duration + 1 else { return nil }
            let next = clicks[(i + 1)...].first { $0.button == click.button }
            return Press(point: click.point, button: click.button, released: next?.down == false)
        }
        // The pointer can graze another display on its way past. A visit counts from 0.8 seconds, or if the
        // recording ends there.
        var visits = [(display: UInt32, start: Double)]()
        for point in take.events.pointer where point.display != visits.last?.display {
            if let last = visits.last, visits.count > 1, point.time - last.start < 0.8 { visits.removeLast() }
            if visits.last?.display != point.display { visits.append((point.display, point.time)) }
        }
        var switches = zip(visits, visits.dropFirst()).map {
            Switch(time: $1.start, kind: .screen, name: "display \($0.display) → \($1.display)")
        }
        // The first entry is what was in front when the recording began.
        switches += (take.events.apps ?? []).dropFirst().map { Switch(time: $0.time, kind: .app, name: $0.title) }
        self.switches = switches.filter { $0.time <= duration }.sorted { $0.time < $1.time }
    }

    func display(at time: Double) -> UInt32? {
        (take.events.pointer.last { $0.time <= time } ?? take.events.pointer.first)?.display
    }

    func app(at time: Double) -> AppSwitch? { take.events.apps?.last { $0.time <= time } }

    // MARK: The overview

    /// A click matters for what it did, so its picture is taken once the menu, page or message has appeared.
    static let settle = 0.45

    static func capacity(_ duration: Double) -> Int { duration <= 18 ? 6 : duration <= 45 ? 9 : 12 }

    /// The pictures for the overview: spread over the whole recording, best event first in each part.
    func overview() -> [Moment] {
        let last = max(0, duration - 0.05), limit = Self.capacity(duration)
        func moment(_ kind: Moment.Kind, _ event: Double, _ delay: Double) -> Moment {
            Moment(time: min(last, max(min(0.05, last), event + delay)), kind: kind, event: event)
        }
        let events = (marks.map { moment(.mark, $0.end, -0.05) }
            + presses.map { moment(.click, $0.time, Self.settle) }
            + switches.map { moment($0.kind, $0.time, 0.35) }).sorted { $0.time < $1.time }
        func rank(_ moment: Moment) -> Int {
            switch moment.kind {
            case .view: 0
            case .screen, .app: 1
            case .click: 2
            case .mark: 3
            case .end: 5
            }
        }

        var chosen = [Moment]()
        if events.isEmpty {
            let count = duration <= 15 ? 4 : 6
            chosen = (0..<count).map { moment(.view, duration * Double($0) / Double(count), 0.2) }
        }
        let parts = events.isEmpty ? 0 : min(limit, max(4, Int((duration / 3).rounded(.up))))
        let part = duration / Double(max(1, parts))
        let gap = max(0.9, duration / (Double(limit) * 1.5)) / 2
        // Clicks whose result a mark drawn just before would otherwise hide.
        var results = [Moment]()
        for i in 0..<parts {
            let lower = Double(i) * part, upper = i + 1 == parts ? .infinity : lower + part
            let inside = events.filter { $0.time >= lower && $0.time < upper }
            guard let best = inside.max(by: { (rank($0), $0.time) < (rank($1), $1.time) }) else {
                if duration > 16 || events.count < 4 { chosen.append(moment(.view, lower + part / 2, 0)) }
                continue
            }
            if best.time - (chosen.last?.time ?? -.infinity) >= gap { chosen.append(best) }
        }
        for mark in chosen where mark.kind == .mark {
            if let click = events.first(where: { $0.kind == .click && (0..<1.5).contains($0.time - mark.time) }),
               !chosen.contains(click) { results.append(click) }
        }
        chosen += results
        for event in events.sorted(by: { (rank($1), $0.time) < (rank($0), $1.time) }) where chosen.count < limit {
            // The result of a click is worth a picture even right beside another one.
            let apart = event.kind == .click ? 0.4 : 0.9
            if chosen.allSatisfy({ abs($0.time - event.time) >= apart }) { chosen.append(event) }
        }
        chosen.sort { $0.time < $1.time }

        // How the recording ended is often the answer. Show it unless the last picture already does.
        let final = Moment(time: max(0, duration - 0.1), kind: .end, event: max(0, duration - 0.1))
        if let shown = chosen.last, final.time - shown.time > 0.9 || display(at: shown.time) != display(at: final.time)
            || app(at: shown.time) != app(at: final.time) { chosen.append(final) }

        // The end and the clicks above may add one more row, never past twelve pictures.
        let most = results.isEmpty && chosen.last != final ? limit : min(12, limit + 3)
        while chosen.count > most {
            // Drop the least telling picture, and of equals the one with the closest neighbours.
            func cost(_ i: Int) -> (Int, Double) {
                let before = i > 0 ? chosen[i - 1].time : 0
                let after = i + 1 < chosen.count ? chosen[i + 1].time : duration
                return (results.contains(chosen[i]) ? 4 : rank(chosen[i]), after - before)
            }
            chosen.remove(at: chosen.indices.min { cost($0) < cost($1) }!)
        }
        return chosen
    }
}

extension AppSwitch {
    var title: String {
        guard let window, !window.isEmpty, window != app else { return app }
        return app + " — " + (window.count > 60 ? window.prefix(59) + "…" : window)
    }
}
