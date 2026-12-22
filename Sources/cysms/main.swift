import Foundation
import Recording

let help = """
cysms [list]                       latest 20 local recordings
cysms REC                          walkthrough, transcript and one timestamped sheet
cysms REC find "copy button"       all matching times with nearby speech
cysms REC show "copy button"       before, during and after a phrase
cysms REC show 12.5                motion and nearby speech at 12.5 seconds
cysms REC show 10..14              compare views across an interval
cysms REC compare TIME TIME        two full views side by side
cysms REC clicks [START..END]      click sequences and coordinates
cysms REC gestures [START..END]    likely enclosures and their bounds
cysms REC changes [START..END]     strongest whole-screen changes and flashes
cysms REC inspect                  recording health and evidence limits
cysms REC frame TIME [pointer|X,Y,W,H]   native detail in video pixels
cysms REC clip START..END          movie excerpt with audio

REC accepts @~/Movies/CanYouSeeMyScreen/TAKE, a path, take name, . or latest.
TIME accepts seconds, 1:23 or '#3' from README. Use --plain to omit added marks,
--json for structured output. For repeated phrases, find first and show a time.
"""
struct Failure: Error {
    let message: String
    init(_ message: String) { self.message = message }
    static let usage = Failure("Run cysms --help for examples.")
}

func resolve(_ raw: String) throws -> URL {
    let path = raw.hasPrefix("@") ? String(raw.dropFirst()) : raw
    guard !path.isEmpty else { throw Failure.usage }
    if path == "latest" {
        guard let latest = try Reader().list().first else { throw Failure("No recordings yet.") }
        return latest
    }
    let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath).standardizedFileURL
    if FileManager.default.fileExists(atPath: url.path) { return url }
    guard !path.contains("/"), !path.hasPrefix("~") else { throw Failure("Recording folder not found.") }
    return Library.root.appending(path: path)
}

func run(_ args: [String]) async throws {
    var args = args
    func flag(_ name: String) -> Bool {
        guard let index = args.firstIndex(of: name) else { return false }
        args.remove(at: index)
        return true
    }
    if flag("--help") || flag("-h") { print(help); return }
    if args == ["--version"] { print("cysms 0.3.0"); return }
    let json = flag("--json"), plain = flag("--plain")
    guard !args.contains(where: { $0.hasPrefix("--") }) else { throw Failure.usage }
    if args.isEmpty || args == ["list"] {
        guard !plain else { throw Failure.usage }
        let reader = Reader()
        let rows = try reader.list().prefix(20).map { folder -> Report in
            var row = Report(recording: folder.path)
            do {
                let take = try reader.read(folder)
                row.duration = take.manifest.duration
                row.engine = take.transcript.engine
                row.summary = [stamp(take.manifest.duration) + "s", take.transcript.engine ?? "unknown"]
                if take.manifest.partial == true || take.manifest.interruption != nil { row.summary.append("partial") }
                if take.transcript.issue != nil { row.summary.append("speech issue") }
                if take.transcript.text.isEmpty { row.summary.append("no words") }
            } catch { row.summary = ["unreadable"] }
            return row
        }
        if json { try emit(rows) }
        else if rows.isEmpty { print("No recordings yet.") }
        else { for row in rows { print(row.recording, row.summary.joined(separator: " · ")) } }
        return
    }
    let folder = try resolve(args.removeFirst())
    let verb = args.isEmpty ? "overview" : args.removeFirst()
    let arity = ["overview":0...0, "inspect":0...0, "show":1...1, "find":1...1, "clip":1...1,
                 "compare":2...2, "frame":1...2, "changes":0...1, "gestures":0...1, "clicks":0...1]
    guard arity[verb]?.contains(args.count) == true, !plain || !["inspect","find","clip"].contains(verb)
    else { throw Failure.usage }
    let media = try Inspection(folder)
    let report = try await media.report(folder: folder, verb: verb, args: args, plain: plain)
    try report.output(json: json)
}

extension Inspection {
    func time(_ raw: String) throws -> Double {
        var value: Double?
        if raw.hasPrefix("#"), let n = Int(raw.dropFirst()) { value = try moment(n) }
        else if raw.contains(":") {
            let parts = raw.components(separatedBy: ":")
            if parts.count == 2, let m = Int(parts[0]), m >= 0, let s = Double(parts[1]), s >= 0, s < 60 {
                value = Double(m) * 60 + s
            }
        } else { value = Double(raw) }
        guard let value, (0...duration).contains(resolveTime(value)) else { throw MediaError.target }
        return resolveTime(value)
    }
    func span(_ raw: String?) throws -> ClosedRange<Double> {
        guard let raw else { return 0...duration }
        let parts = raw.components(separatedBy: "..")
        guard parts.count == 2 else { throw MediaError.range }
        let a = try time(parts[0]), b = try time(parts[1])
        guard a < b else { throw MediaError.range }
        return a...b
    }

    func report(folder: URL, verb: String, args: [String], plain: Bool) async throws -> Report {
        var report = Report(recording: folder.path)
        report.duration = duration
        report.engine = take.transcript.engine
        let events = take.events
        let clicks = events.clicks.filter(\.down)
        let shifts = self.displayChanges
        let stats = "\(stamp(duration))s · \(take.transcript.engine ?? "unknown") · \(clicks.count) clicks · \(events.strokes.count) strokes · \(shifts.count) display transitions"
        report.summary = [stats] + self.warnings
        var times = [Double]()
        var region: GestureRegion?
        switch verb {
        case "overview":
            if !Index.isComplete(folder) { try await Index.build(folder) }
            report.moments = try await self.overview()
            times = report.moments.map(\.time)
            report.transcript = take.transcript.text
            report.summary.append("Open the sheet. For detail use show TIME or frame TIME. For a phrase use find WORDS.")
        case "inspect":
            report.summary += await self.trackReport()
            report.summary += ["\(take.manifest.width)×\(take.manifest.height) · \(events.pointer.count) pointer samples",
                               Index.isComplete(folder) ? "Index ready" : "Index incomplete"]
            report.moments = self.excerpts(shifts, event: "display")
        case "find":
            report.moments = self.excerpts(self.matches(args[0]), event: "match")
        case "clip":
            report.files = [try await self.clip(span(args.first)).path]
        case "frame":
            let t = try time(args[0])
            var box: CGRect?
            if args.count == 2 && args[1] != "pointer" {
                let parts = args[1].components(separatedBy: ",")
                let v = parts.compactMap(Int.init)
                guard parts.count == 4, v.count == 4, v[0] >= 0, v[1] >= 0, v[2] > 0, v[3] > 0 else { throw MediaError.crop }
                box = CGRect(x: v[0], y: v[1], width: v[2], height: v[3])
            }
            if !Index.isComplete(folder) { try await Index.build(folder) }
            report.files = try await self.frames([t], box: box, focus: args.last == "pointer", plain: plain).map(\.path)
        case "compare":
            times = try args.map(time).sorted()
            guard times[0] < times[1] else { throw MediaError.range }
            report.moments = self.excerpts(times, event: "view")
        case "changes":
            report.moments = try await self.changes(in: span(args.first))
            times = report.moments.map(\.time)
        case "clicks":
            let range = try span(args.first)
            report.summary.append("Click positions in movie pixels. Use frame TIME pointer for detail.")
            let selected = clicks.filter { range.contains($0.point.time) }
            let size = CGSize(width: take.manifest.width, height: take.manifest.height)
            report.moments = selected.map { click in
                let p = click.point
                let button = click.button == 0 ? "left" : click.button == 1 ? "right" : "button \(click.button)"
                let location = p.location(in: size).map { "\(Int($0.x)),\(Int($0.y))" } ?? "outside movie"
                return Evidence(time: p.time, event: "\(button) · \(location) · display \(p.display)", speech: "")
            }
            // Keep every click in a short burst. Split into sheets of four triplets.
            let shown = sample(selected, limit: 8)
            for offset in stride(from: 0, to: shown.count, by: 4) {
                let batch = shown.dropFirst(offset).prefix(4)
                let triplets = batch.flatMap { click -> [Double] in
                    let t = click.point.time
                    return [max(0, t - 0.25), t, min(duration, t + 0.5)]
                }
                try await report.addSheet(self, times: distinct(triplets), plain: plain)
            }
            if selected.count > shown.count { report.summary.append("Sheets sample eight clicks. Narrow with clicks START..END.") }
        case "gestures":
            let range = try span(args.first)
            let regions = self.regions().filter { range.overlaps($0.start...$0.end) }
            let best = regions.sorted { $0.score > $1.score }.prefix(12).sorted { $0.end < $1.end }
            report.summary.append("\(regions.count) possible loops. Showing \(best.count). Automatic ink does not prove intent.")
            for item in best {
                report.summary.append("\(stamp(item.start))..\(stamp(item.end)) · \(boxText(item.box))")
            }
            times = best.map(\.end)
            report.moments = self.excerpts(times, event: "possible loop")
        case "show":
            let query = args[0]
            if query.contains("..") {
                let range = try span(query)
                let changes = try await self.changes(in: range)
                let count = 6
                let step = (range.upperBound - range.lowerBound) / Double(count - 1)
                times = [range.lowerBound] + (1..<(count - 1)).map { range.lowerBound + Double($0) * step } + [range.upperBound]
                times += sample(changes, limit: 6).map(\.time)
            } else {
                let t: Double
                if Double(query) != nil || query.hasPrefix("#") || query.first?.isNumber == true && query.contains(":") { t = try time(query) }
                else {
                    let hits = self.matches(query)
                    guard let hit = hits.first else { throw Failure("No match. Use find with words from the transcript or show with a valid time.") }
                    guard hits.count == 1 else { throw Failure("Choose a time with show: " + hits.prefix(12).map(stamp).joined(separator: ", ")) }
                    t = hit
                }
                let window = max(0,t - 2)...min(duration,t + 2)
                region = self.regions().filter { $0.start <= t + 0.5 && $0.end >= t - 0.5 }.max { $0.score < $1.score }
                times = [t,window.lowerBound,window.upperBound]
                if let region { times += [self.before(region), region.end] }
                times += shifts.filter(window.contains).map { min(duration,$0 + 0.08) }
                times += clicks.map(\.point.time).filter(window.contains)
                let context = try self.context(at: t)
                times += context.times
                report.summary += context.summary.components(separatedBy: "\n").dropLast()
            }
            times = distinct(times)
            report.moments = self.excerpts(times, event: "view")
        default: throw Failure.usage
        }
        if !plain && (!times.isEmpty || verb == "clicks" && !report.files.isEmpty) {
            report.summary.append("Blue = stroke · amber = recent motion · ring = pointer. Use --plain for movie pixels.")
        }
        if !times.isEmpty {
            try await report.addSheet(self, times: verb == "compare" ? times : distinct(times), plain: plain)
            if let region {
                let rect = region.box.insetBy(dx: -64, dy: -64).integral.intersection(CGRect(x: 0, y: 0, width: take.manifest.width, height: take.manifest.height))
                report.summary.append("Second sheet shows a possible loop at \(boxText(rect)), before and during. Verify against the full views.")
                try await report.addSheet(self, times: [self.before(region), region.end], plain: plain, box: rect)
            }
        } else if report.moments.isEmpty && report.files.isEmpty && verb != "inspect" {
            report.summary.append("No matching evidence. Try show START..END.")
        }
        return report
    }
}

do { try await run(Array(CommandLine.arguments.dropFirst())) }
catch {
    let message = (error as? Failure)?.message ?? (error as? MediaError)?.rawValue ??
        "Check that the recording folder exists and its media is readable."
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}
