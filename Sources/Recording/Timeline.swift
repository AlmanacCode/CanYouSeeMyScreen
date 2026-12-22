import Foundation

func seconds(_ time: Double) -> String { String(format: "%.3f", time) }

struct Moment: Codable {
    let time: Double
    var action = ""
    var point: Point?
    var speech = ""
    var hasFrame = false
    var approximate = false
    var path: String { RecordingFile.frames.rawValue + String(format: "/%07.3f.png", time) }
}

struct Brief {
    static let instructions = "Start with the listed frames. For a missing transition, use `cysms . 0..2` with the relevant seconds. Add `--video` for motion."
    static func budget(_ duration: Double) -> Int { max(1, Int(min(12, duration / 6).rounded())) }

    let take: Recording
    let words: [Word]
    let sentences: [Range<Int>]
    let estimated: Bool

    init(_ take: Recording) {
        self.take = take
        let tokens = take.transcript.text.split(whereSeparator: \.isWhitespace).map(String.init)
        let timed = take.transcript.words
        let duration = take.manifest.duration
        var words = [Word]()
        for (i, text) in tokens.enumerated() {
            if tokens.count == timed.count {
                var word = timed[i]
                word.text = text
                words.append(word)
            } else {
                let step = duration / Double(tokens.count)
                words.append(Word(text: text, start: Double(i) * step, end: Double(i + 1) * step, interpolated: true))
            }
        }
        self.words = words
        estimated = words.filter { $0.interpolated == true }.count > words.count / 2
        var ranges = [Range<Int>]()
        var start = 0
        for (i, word) in words.enumerated() {
            if i + 1 == words.count || words[i + 1].start - word.end > 0.8 ||
                word.text.last.map({ ".?!。？！".contains($0) }) == true || i - start >= 35 {
                ranges.append(start..<(i + 1))
                start = i + 1
            }
        }
        sentences = ranges
    }

    func caption(at time: Double) -> String {
        guard let sentence = sentences.min(by: { distance($0, time) < distance($1, time) }),
              distance(sentence, time) < 2 else { return "" }
        return words[sentence].map(\.text).joined(separator: " ")
    }

    private func distance(_ range: Range<Int>, _ time: Double) -> Double {
        max(0, words[range.lowerBound].start - time, time - words[range.upperBound - 1].end)
    }

    private var rests: [ClosedRange<Double>] {
        guard var anchor = take.events.pointer.first else { return [] }
        var result = [ClosedRange<Double>]()
        for point in take.events.pointer.dropFirst() {
            if point.display != anchor.display || hypot(point.x - anchor.x, point.y - anchor.y) > 22 {
                if point.time - anchor.time >= 1.2 { result.append(anchor.time...point.time) }
                anchor = point
            }
        }
        if take.manifest.duration - anchor.time >= 1.2 { result.append(anchor.time...take.manifest.duration) }
        return result
    }

    func select(_ changes: [Change]) -> [Moment] {
        let duration = take.manifest.duration
        let last = max(0, duration - 0.001)
        let drawings = take.events.strokes.compactMap { $0.points.last }
        let count = min(12, max(Self.budget(duration), drawings.count))
        var chosen = [Moment]()
        func add(_ t: Double, _ reason: String, point: Point? = nil) {
            let time = min(last, max(0, t))
            guard chosen.count < count, !chosen.contains(where: {
                let gap = abs($0.time - time)
                if reason == "drew" && $0.action == "drew" { return gap < 0.001 }
                return gap < (reason == "clicked" ? 1.5 : 1)
            }) else { return }
            chosen.append(Moment(time: time, action: reason, point: point))
        }
        for point in drawings { add(point.time + 0.05, "drew", point: point) }
        let pauses = rests
        let sentenceEnds = sentences.map { words[$0.upperBound - 1].end }
        let flashes = changes.compactMap { change in change.reverted.map { ($0 + change.time) / 2 } }
        let pointing = words.filter {
            $0.interpolated != true && ["this", "that", "here", "these", "those"].contains(
                $0.text.lowercased().trimmingCharacters(in: .punctuationCharacters))
        }.map { ($0.start + $0.end) / 2 }
        // Give each part of the recording a chance before filling any gaps.
        let step = duration / Double(count)
        for slot in 0..<count where chosen.count < count {
            let lo = step * Double(slot)
            let hi = lo + step
            let center = (lo + hi) / 2
            if chosen.contains(where: { $0.time >= lo && $0.time < hi }) { continue }
            func closest(_ times: [Double]) -> Double? {
                times.filter { $0 >= lo && $0 <= hi }.min { abs($0 - center) < abs($1 - center) }
            }
            if let t = closest(pointing), take.events.pointer.first?.time ?? .infinity <= t {
                add(t, "pointed")
            } else if !estimated, let t = closest(sentenceEnds) {
                add(t, "")
            } else if let t = closest(flashes) {
                add(t, "brief flash")
            } else if estimated {
                // Favor a stable pointer near the middle without clustering adjacent slots.
                let rest = pauses.map { min($0.upperBound - 0.1, max($0.lowerBound + 0.1, center)) }
                    .min { abs($0 - center) < abs($1 - center) }
                if let rest, abs(rest - center) <= step / 4 {
                    add(rest, "rested the pointer")
                } else {
                    add(center, "")
                }
            }
        }
        for t in pointing where take.events.pointer.first?.time ?? .infinity <= t { add(t, "pointed") }
        for t in sentenceEnds { add(t, "") }
        for t in flashes { add(t, "brief flash") }
        for click in take.events.clicks where click.down {
            if let change = changes.first(where: { (0...0.6).contains($0.time - click.point.time) }) {
                add(change.time + 0.05, "clicked", point: click.point)
            }
        }
        if chosen.isEmpty { add(changes.first?.time ?? duration / 2, "") }
        return chosen.sorted { $0.time < $1.time }
    }

    func moments(_ frames: [Moment]) -> [Moment] {
        var rows = [Moment]()
        var cursor = 0
        let group = max(1, (sentences.count + 39) / 40)
        func appendSpeech(through end: Int) {
            guard cursor < end else { return }
            let text = words[cursor..<end].map(\.text).joined(separator: " ")
            rows.append(Moment(time: words[cursor].start, speech: text, approximate: words[cursor].interpolated == true))
            cursor = end
        }
        for var frame in frames {
            var end = cursor
            while end < words.count && words[end].start <= frame.time { end += 1 }
            if frames.count == 1 && sentences.count == 1 { end = words.count }
            // Keep short runs together. Do not turn every sentence fragment into a new line.
            while end - cursor > 36 {
                appendSpeech(through: cursor + 36)
            }
            let start = cursor
            cursor = end
            frame.hasFrame = true
            frame.speech = words[start..<cursor].map(\.text).joined(separator: " ")
            rows.append(frame)
        }
        if frames.isEmpty {
            for i in sentences.indices where (i + 1) % group == 0 { appendSpeech(through: sentences[i].upperBound) }
        } else {
            while words.count - cursor > 36 { appendSpeech(through: cursor + 36) }
        }
        appendSpeech(through: words.count)
        return rows
    }

    func readme(_ frames: [Moment] = []) -> String {
        var lines = ["# Screen recording · \(seconds(take.manifest.duration))s", Self.instructions]
        var issues = [take.manifest.interruption, take.transcript.issue].compactMap { $0 }
        if let t = take.manifest.audioEndedAt { issues.append("Microphone stopped at \(seconds(t))s.") }
        if take.transcript.partial == true || take.manifest.partial == true { issues.append("Partial transcript.") }
        if estimated { issues.append("Speech times are approximate.") }
        if !issues.isEmpty { lines.append(issues.joined(separator: " ").replacingOccurrences(of: "\n", with: " ")) }
        let presses = take.events.clicks.filter(\.down)
        if !presses.isEmpty {
            // A change detector can miss a click with no visible result.
            // Keep a bounded list of real input timestamps for close-ups.
            let samples = presses.prefix(12).map { click in
                let name = switch click.button {
                case 0: "left"
                case 1: "right"
                default: "button \(click.button)"
                }
                return "\(name) \(seconds(click.point.time))s"
            }
            let omitted = presses.count - samples.count
            let more = omitted == 0 ? "" : " (+\(omitted) more)"
            lines.append("Mouse down · " + samples.joined(separator: ", ") + more)
        }
        if frames.isEmpty { lines.append("Frames are being prepared. Run `cysms REC` again in a moment.") }
        lines.append("")
        for (i, row) in moments(frames).enumerated() {
            let path = row.hasFrame ? row.path : ""
            let stamp = seconds(row.time) + (row.approximate && !estimated ? "s (estimated)" : "s")
            let parts = [path, stamp, row.speech, row.action].filter { !$0.isEmpty }
            lines.append("\(i + 1). " + parts.joined(separator: " · "))
        }
        if frames.isEmpty && words.isEmpty { lines.append("No speech recorded.") }
        lines += ["", "For another moment, run `cysms . \(seconds(min(2, take.manifest.duration / 2)))` in this folder.", ""]
        return lines.joined(separator: "\n")
    }
}

extension Recording {
    /// The transcript as a player lights it up: word by word, or a sentence at a time where the
    /// times are only estimates.
    public var spoken: [Word] {
        let brief = Brief(self)
        return brief.sentences.flatMap { range -> [Word] in
            let words = Array(brief.words[range])
            guard words.contains(where: { $0.interpolated == true }), let first = words.first, let last = words.last
            else { return words }
            return [Word(text: words.map(\.text).joined(separator: " "), start: first.start, end: last.end,
                         interpolated: true)]
        }
    }
}
