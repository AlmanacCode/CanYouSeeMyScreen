import CoreGraphics
import Foundation

/// A closer look at part of a recording.
public struct Look: Sendable {
    public enum Place: Equatable, Sendable {
        /// One time shows before, during and after. Several show one picture each.
        case times([Double])
        case range(Double, Double)
        case phrase(String)
    }
    public enum Zoom: Equatable, Sendable {
        /// Around the pointer or the mark.
        case pointer
        /// A part of the screen, from 0 to 1.
        case box(CGRect)
    }
    public var place: Place
    public var every: Double?
    public var zoom: Zoom?
    public var full = false
    public enum Mode: Sendable { case sample, events, frames }
    public var mode: Mode = .sample

    static let limit = 16

    public init(_ place: Place, every: Double? = nil, zoom: Zoom? = nil, full: Bool = false) {
        self.place = place
        self.every = every
        self.zoom = zoom
        self.full = full
    }

    /// Panels that belong to one moment, and so share one crop.
    struct Group: Equatable {
        /// The time the group is about.
        let focus: Double
        var panels: [(time: Double, tag: String)]
        static func == (a: Group, b: Group) -> Bool {
            a.focus == b.focus && a.panels.elementsEqual(b.panels, by: ==)
        }
    }

    /// Which pictures answer the question, and a line that says so.
    func plan(_ activity: Activity, _ speech: Speech) throws -> (title: String, groups: [Group], lines: [String]) {
        let end = activity.duration, last = max(0, end - 0.05)
        func check(_ time: Double) throws -> Double {
            // The overview rounds its times, so its last one can fall just past the end.
            guard time <= end + 0.5 else {
                throw SeeError("Requested time is past the end. The recording is \(stamp(end, tenths: true)) long.")
            }
            return min(time, last)
        }
        func around(_ start: Double, _ middle: Double, _ after: [Double]) -> Group {
            var panels = [(time: max(0, start), tag: "before")]
            for (time, tag) in [(middle, "during")] + after.map({ ($0, "after") }) {
                let time = min(last, time)
                // At either end of the recording some of these are the same picture.
                if time - panels[panels.count - 1].time >= 0.15 { panels.append((time, tag)) }
                else if tag == "during" { panels[panels.count - 1] = (time, tag) }
            }
            return Group(focus: min(last, middle), panels: panels)
        }

        switch place {
        case .times(let times) where times.count == 1:
            let time = try check(times[0])
            if full { return ("native picture at \(stamp(time, tenths: true))", [Group(focus: time, panels: [(time, "")])], []) }
            // Ink covers what it marks. Go back to just before this stroke began.
            let stroke = activity.take.events.strokes.first {
                guard let first = $0.points.first?.time, let last = $0.points.last?.time else { return false }
                return first - 0.3 <= time && time <= last + 0.4
            }
            let clean = stroke?.points.first.map { $0.time - 0.25 } ?? time - 0.8
            return ("before, during and after \(stamp(time, tenths: true))",
                    [around(min(clean, time - 0.15), time, [time + 0.5, time + 1.2])], [])
        case .times(let times):
            guard times.count <= Self.limit else { throw SeeError("Ask for at most \(Self.limit) times at once.") }
            let times = try times.map(check)
            return (plural(times.count, "moment"), times.map { Group(focus: $0, panels: [($0, "")]) }, [])
        case .range(let from, let to):
            guard from < to else { throw SeeError("The start of a stretch comes before its end, like 9..14.") }
            let from = try check(from), to = min(to, last)
            let times: [Double], title: String
            var lines = [String]()
            if let every {
                let steps = Int(((to - from) / every + 0.001).rounded(.down)) + 1
                times = (0..<min(Self.limit, steps)).map { from + Double($0) * every }
                title = "\(stamp(from, tenths: true)) to \(stamp(to, tenths: true)), every \(every.formatted())s"
                if steps > Self.limit {
                    lines.append("Only the first \(Self.limit) of \(steps) steps, up to "
                        + "\(stamp(times[Self.limit - 1], tenths: true)). Ask again from there for the rest.")
                }
            } else {
                times = (0..<6).map { from + (to - from) * Double($0) / 5 }
                title = "\(stamp(from, tenths: true)) to \(stamp(to, tenths: true))"
            }
            return (title, [Group(focus: (times[0] + times[times.count - 1]) / 2, panels: times.map { ($0, "") })], lines)
        case .phrase(let phrase):
            let matches = speech.matches(phrase)
            guard !matches.isEmpty else {
                throw SeeError("\"\(phrase)\" was not said. The transcript is in `see REC`; try fewer words.")
            }
            let lines = ["Matches:"] + matches.enumerated().map { i, match in
                let click = i < 3 ? activity.presses.last { $0.time <= match.start } : nil
                let prior = click.map { " · preceding click " + precise($0.time) } ?? ""
                return "  #\(i + 1)  \(stamp(match.start, tenths: true))  \"\(match.sentence)\"" + prior
            }
            let groups = matches.prefix(3).map {
                around(max(0, min($0.start, last) - 0.6), ($0.start + $0.end) / 2, [$0.end + 0.6])
            }
            let shown = matches.count > 3 ? ", pictures for the first 3" : ""
            return ("\"\(phrase)\" · \(plural(matches.count, "match", "matches"))\(shown)", groups, lines)
        }
    }

    /// Makes the sheet and returns what to print.
    public func report(_ folder: URL) async throws -> String {
        let footage = try await Footage(folder, take: Reader().read(folder))
        let activity = Activity(footage.take), speech = Speech(footage.take)
        var (title, groups, lines) = try plan(activity, speech)
        if mode == .frames, case .range(let from, let to) = place {
            let times = try await footage.frames(from: from, to: to, limit: Self.limit)
            let shown = times.prefix(Self.limit)
            groups = [Group(focus: shown[shown.count / 2], panels: shown.map { ($0, "") })]
            title = "Consecutive frames · " + precise(times[0]) + " to " + precise(times[shown.count - 1])
            lines.append("Frame times: " + shown.map(precise).joined(separator: " "))
            if times.count > Self.limit {
                // Round up so the cursor never seeks back into the preceding frame.
                let next = ceil(times[Self.limit] * 1000) / 1000
                let stop = max(next + 0.001, min(to, activity.duration))
                let crop: String
                switch zoom {
                case .none: crop = ""
                case .pointer: crop = " --zoom"
                case .box(let box):
                    crop = " --zoom " + [box.minX, box.minY, box.width, box.height]
                        .map { String(format: "%.4f", $0 * 100) }.joined(separator: ",")
                }
                lines.append("More frames: see REC " + precise(next) + ".." + precise(stop)
                             + " --frames" + crop + (full ? " --full" : ""))

            }
        }
        if mode == .events {
            guard case .range(let from, let to) = place else { throw SeeError("Use a range with --events.") }
            let rows = activity.eventLines(from: from, to: to)
            let front = activity.app(at: from).map { "In front at start: " + $0.title }
                ?? activity.take.events.apps?.first.map { "First observed at " + precise($0.time) + " " + $0.title }
                ?? "Front app unknown"
            return ([title, front] +
                (rows.isEmpty ? ["No events."] : rows)).joined(separator: "\n") + "\n"
        }
        // One steady crop for each moment, so what moves between panels is the screen and not the crop.
        let crops: [CGRect?] = switch zoom {
        case nil: groups.map { _ in nil }
        case .box(let box): groups.map { _ in box }
        case .pointer: activity.zoom(at: groups.map(\.focus), size: footage.size)
        }
        let panels = zip(groups, crops).flatMap { group, crop in
            group.panels.map { Panel(time: $0.time, label: precise($0.time), tag: $0.tag, crop: crop) }
        }
        let sheet = try await activity.sheet(panels, from: footage, native: full)
        let key = "\(panels.map { "\($0.time) \($0.label) \($0.tag) \(String(describing: $0.crop))" }) \(full)"
        // Text stays sharp in a PNG. A sheet of whole screens is too large for one.
        let file = try Library.cache(folder.standardizedFileURL.resolvingSymlinksInPath(), key: key,
                                     ext: full || zoom != nil ? "png" : "jpg")
        try save(sheet, to: file)

        var result = ["\(folder.lastPathComponent) · \(title)",
                      "Sheet: \(file.path)\nImage (\(plural(panels.count, "panel")), \(sheet.width)×\(sheet.height))"]
        if let crop = crops.first ?? nil {
            let parts = [crop.minX, crop.minY, crop.width, crop.height].map { String(format: "%.1f", $0 * 100) }
            result.append("Zoom: " + parts.joined(separator: ",") + " (x,y,w,h in % of the screen)"
                + (groups.count > 1 && zoom == .pointer ? " in the first moment" : ""))
        }
        result += lines
        func near(_ time: Double) -> Bool {
            groups.contains { $0.panels[0].time - 0.5 <= time && time <= $0.panels[$0.panels.count - 1].time + 0.5 }
        }
        if let clicks = activity.clickLine(activity.presses.filter { near($0.time) }, label: "Clicks near these") {
            result.append(clicks)
        }
        let switches = activity.switches.filter { near($0.time) }
        if !switches.isEmpty {
            result.append("Switches: " + switches.map { "\(stamp($0.time, tenths: true)) \($0.name)" }.joined(separator: ", "))
        } else if let app = activity.app(at: groups[0].focus) {
            result.append("In front: " + app.title)
        }
        if case .phrase = place { return result.joined(separator: "\n") + "\n" }
        for group in groups {
            let from = group.panels[0].time, to = group.panels[group.panels.count - 1].time
            let said = speech.text(from: from - 1.5, to: to + 1.5)
            let when = from == to ? "around \(stamp(from, tenths: true))" : "\(stamp(from)) to \(stamp(to))"
            result.append("Speech \(when): " + (said.isEmpty ? "(no transcript here)" : "\"\(said)\""))
        }
        return result.joined(separator: "\n") + "\n"
    }
}
