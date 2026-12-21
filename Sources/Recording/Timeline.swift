import Foundation

func seconds(_ time: Double) -> String { String(format: "%.3f", time) }

struct Moment {
    let time: Double
    let label: String
    var id = ""
    var priority = 10
    var offset = 0.0
    var point: Point?

    var path: String { RecordingFile.frames.rawValue + String(format: "/%07.3f.png", time) }
}

extension Recording {
    func writeText(in folder: URL) throws {
        try (transcript.text + "\n").write(to: folder.appending(path: RecordingFile.text.rawValue),
                                         atomically: true, encoding: .utf8)
    }

    private var speech: [Moment] {
        let words = transcript.words
        if words.isEmpty {
            return transcript.text.isEmpty ? [] : [Moment(time: 0, label: "speech · " + transcript.text)]
        }
        let tokens = transcript.text.split(whereSeparator: \.isWhitespace)
        var result = [Moment]()
        var phrase = [String]()
        var start = 0.0
        for (i, word) in words.enumerated() {
            if phrase.isEmpty { start = word.start }
            let text = tokens.count == words.count ? String(tokens[i]) : word.text
            phrase.append(text)
            if i + 1 == words.count || words[i + 1].start - word.end > 0.25 ||
                text.last.map({ ".?!。？！".contains($0) }) == true {
                let estimated = words[(i + 1 - phrase.count)...i].contains { $0.interpolated == true }
                let label = estimated ? "speech (estimated) · " : "speech · "
                result.append(Moment(time: start, label: label + phrase.joined(separator: " ")))
                phrase.removeAll(keepingCapacity: true)
            }
        }
        return result
    }

    private var rests: [Moment] {
        guard var anchor = events.pointer.first else { return [] }
        let hints = transcript.words.filter {
            ["this", "that", "here"].contains($0.text.lowercased().trimmingCharacters(in: .punctuationCharacters))
        }
        var result = [Moment]()
        var hint = 0
        func finish(_ end: Double) {
            guard end - anchor.time >= 1.2 else { return }
            while hint < hints.count && hints[hint].end < anchor.time - 1.5 { hint += 1 }
            let pointed = hint < hints.count && hints[hint].start <= end
            let time = pointed ? min(end - 0.01, max(anchor.time, hints[hint].end)) : (anchor.time + end) / 2
            result.append(Moment(time: time, label: "pointer rest", id: "d\(result.count + 1)",
                                 priority: pointed ? 2 : 10))
        }
        for p in events.pointer.dropFirst() {
            if p.display != anchor.display || hypot(p.x - anchor.x, p.y - anchor.y) > 22 {
                finish(p.time)
                anchor = p
            }
        }
        finish(manifest.duration)
        return result
    }

    var timeline: [Moment] {
        var rows = speech + rests
        for (i, stroke) in events.strokes.enumerated() {
            if let p = stroke.points.last {
                rows.append(Moment(time: p.time, label: "drawing ended", id: "s\(i + 1)",
                                   priority: 1, offset: 0.05, point: p))
            }
        }
        for (i, click) in events.clicks.filter(\.down).enumerated() {
            rows.append(Moment(time: click.point.time, label: "click", id: "c\(i + 1)",
                               priority: 3, offset: 0.25, point: click.point))
        }
        if let time = manifest.audioEndedAt { rows.append(Moment(time: time, label: "microphone stopped")) }
        if let reason = manifest.interruption {
            rows.append(Moment(time: manifest.duration, label: "interrupted · " + reason))
        }
        if let issue = transcript.issue { rows.append(Moment(time: manifest.duration, label: issue)) }
        if transcript.partial == true || manifest.partial == true {
            rows.append(Moment(time: manifest.duration, label: "transcript incomplete"))
        }
        return rows.sorted { $0.time < $1.time }
    }

    func readme(frames: [Moment] = [], changes: [Moment] = []) -> String {
        let state = frames.isEmpty ? "indexing" : "index ready"
        let size = "\(manifest.width)×\(manifest.height)"
        var lines = ["\(seconds(manifest.duration)) seconds · \(size) · \(state)", "",
                     "Open the full-size frames for the relevant moments. Read the spoken requests in order.", ""]
        if !frames.isEmpty {
            lines += ["## Selected frames", ""]
            lines += frames.map { "- \(seconds($0.time))s · \($0.label) · \($0.path)" }
            lines.append("")
        }
        lines += ["## Timeline", ""]
        for row in (timeline + changes).sorted(by: { $0.time < $1.time }) {
            let name = row.id.isEmpty ? "" : row.id + " · "
            var line = String(format: "- %.2fs · ", row.time) + name + row.label
            let target = row.time + row.offset
            if !row.id.isEmpty, let frame = frames.min(by: { abs($0.time-target) < abs($1.time-target) }),
               abs(frame.time-target) < 0.2 {
                line += " · " + frame.path
            }
            lines.append(line.replacingOccurrences(of: "\n", with: " "))
        }
        lines += ["", "Use `cysms frame DIR TARGET` with seconds or an event ID. The ring marks the pointer.",
                  "Use `--clean` to hide it or `cysms motion DIR START..END --strip` for a brief change.", ""]
        return lines.joined(separator: "\n")
    }
}
