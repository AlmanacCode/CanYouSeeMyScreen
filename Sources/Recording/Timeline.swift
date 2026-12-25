import Foundation

/// A time bucket is an index, never a claim that speech describes an event.
extension Activity {
    func timeline() -> [String] {
        let seconds = duration < 20 ? 4 : 10
        func bucket(_ t: Double) -> Int { Int(min(max(0, t), duration) / Double(seconds)) }
        let words = take.transcript.words.isEmpty ? [] : Speech(take).words
        let original = plainText(take.transcript.text)
        let tokenCount = take.transcript.videoText.split(whereSeparator: \.isWhitespace).count
        let ordered = zip(words, words.dropFirst()).allSatisfy { bucket($0.start) <= bucket($1.start) }
        let aligned = words.count == tokenCount && ordered && words.allSatisfy { $0.start >= 0 && $0.start <= duration + 1 }

        let speech = Dictionary(grouping: aligned ? words : []) { bucket($0.start) }
        let clicks = Dictionary(grouping: presses) { bucket($0.time) }
        let marks = Dictionary(grouping: marks) { bucket($0.start) }
        let changes = Dictionary(grouping: switches) { bucket($0.time) }
        var lines = ["Timeline · \(seconds)s rows · speech times approximate"]
        if take.transcript.joinedDictation == true {
            lines += ["Full dictation (started before video):", original,
                      aligned && !words.isEmpty ? "Video speech (Apple):" : "(no timed video speech)"]
        } else if original.isEmpty {
            lines.append("(no speech)")
        } else if !aligned {
            lines += ["Unaligned transcript:", original]
        }
        let keys = Set(speech.keys).union(clicks.keys).union(marks.keys).union(changes.keys)
        for i in keys.sorted() {
            let count = clicks[i]?.count ?? 0, drawn = marks[i]?.count ?? 0
            let windows = changes[i] ?? []
            var tags = [String]()
            if count > 0 { tags.append(plural(count, "click")) }
            if drawn > 0 { tags.append(plural(drawn, "mark")) }
            if let last = windows.last {
                let name = last.kind == .app ? (app(at: last.time)?.app ?? last.name) : last.name
                tags.append(windows.count == 1 ? name : "\(windows.count) switches → " + name)
            }
            let context = tags.isEmpty ? "" : " [" + tags.joined(separator: ", ") + "]"
            let text = plainText((speech[i] ?? []).map(\.text).joined(separator: " "))
            lines.append(stamp(Double(i * seconds)) + context + (text.isEmpty ? "" : " " + text))
        }
        return lines
    }

    func eventLines(from: Double, to: Double) -> [String] {
        var rows = [(Double, String)]()
        let size = CGSize(width: take.manifest.width, height: take.manifest.height)
        for press in presses where (from...to).contains(press.time) {
            let position = press.point.location(in: size).map {
                String(format: " (%.1f%%,%.1f%%)", 100 * $0.x / size.width, 100 * $0.y / size.height)
            } ?? ""
            rows.append((press.time, describe(press) + position))
        }
        for mark in marks where mark.start <= to && mark.end >= from {
            let crop = mark.stroke.points.compactMap { $0.location(in: size) }.reduce(CGRect.null) {
                $0.union(CGRect(origin: $1, size: .zero))
            }
            var line = "Mark: " + precise(mark.start) + ".." + precise(mark.end)
            if !crop.isNull {
                let box = crop.insetBy(dx: -size.width * 0.05, dy: -size.height * 0.05)
                    .intersection(CGRect(origin: .zero, size: size))
                if !box.isEmpty {
                    line += String(format: " --zoom %.1f,%.1f,%.1f,%.1f", box.minX * 100 / size.width,
                                   box.minY * 100 / size.height, box.width * 100 / size.width, box.height * 100 / size.height)
                }
            }
            rows.append((mark.start, line))
        }
        for action in take.events.actions ?? [] where (from...to).contains(action.time) {
            rows.append((action.time, precise(action.time) + " Copy " + (action.verified ? "verified" : "failed")))
        }
        for change in switches where (from...to).contains(change.time) {
            rows.append((change.time, precise(change.time) + " " + change.name))
        }
        return rows.sorted { $0.0 < $1.0 }.map(\.1)
    }
}

func precise(_ time: Double) -> String {
    let ms = Int((time * 1000).rounded())
    return String(format: "%d:%02d.%03d", ms / 60000, ms / 1000 % 60, ms % 1000)
}
