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
    static let instructions = "Run `cysms .` for a visual overview or open the listed frames. Use `cysms . show 0..2` for a transition or `cysms . clip 0..2` for motion."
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
        let containing = sentences.first { words[$0.lowerBound].start <= time && time < words[$0.upperBound - 1].end }
        guard let sentence = containing ?? sentences.min(by: { distance($0, time) < distance($1, time) }),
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

    // A short click demonstration can be all motion and still hide the
    // response. Scan up to one second per available overview tile.
    var scanClicks: Bool {
        take.manifest.duration <= 12 && take.events.clicks.contains(where: \.down)
    }

    func select(_ changes: [Change]) -> [Moment] {
        let duration = take.manifest.duration
        let last = max(0, duration - 0.001)
        let events = take.events
        let count = min(12, max(Self.budget(duration), events.strokes.count))
        let step = duration / Double(count)
        let size = CGSize(width: take.manifest.width, height: take.manifest.height)
        let pauses = rests
        let pointing: Set<String> = ["this", "that", "here", "these", "those", "there"]
        let comparisons: Set<String> = ["compare", "versus", "instead", "before", "after"]
        let references = words.compactMap { word -> Moment? in
            guard word.interpolated != true else { return nil }
            let key = word.text.lowercased().trimmingCharacters(in: .punctuationCharacters)
            guard pointing.contains(key) || comparisons.contains(key) else { return nil }
            let time = (word.start + word.end) / 2
            let pointed = pointing.contains(key) && (events.pointer.first?.time ?? .infinity) <= time
            return Moment(time: time, action: pointed ? "pointed" : "")
        }
        let sentenceEnds = sentences.map { words[$0.upperBound - 1].end }

        // Allocate time first. Even a long burst of marks can only spend its own interval.
        var frames = [Moment]()
        for slot in 0..<count {
            let lo = step * Double(slot)
            let hi = step * Double(slot + 1)
            let center = (lo + hi) / 2
            var best: (moment: Moment, score: Double)?
            func consider(_ t: Double, _ action: String, _ score: Double, point: Point? = nil) {
                let time = min(last, max(0, t))
                guard time >= lo, time < hi || slot == count - 1 else { return }
                if let previous = frames.last, time - previous.time < min(1, step / 2) { return }
                if let best {
                    if score < best.score { return }
                    if score == best.score && abs(time - center) >= abs(best.moment.time - center) { return }
                }
                best = (Moment(time: time, action: action, point: point), score)
            }
            // Only a confirmed flash outranks every stroke. A click with a visible
            // result can beat a stray mark. Timed references beat bare clicks.
            let nearby = references.filter { $0.time >= lo - 1 && $0.time <= hi }
            for stroke in events.strokes {
                guard let start = stroke.points.first, let end = stroke.points.last else { continue }
                let time = min(last, end.time + 0.05)
                guard time >= lo, time < hi else { continue }
                // Up to one point each for sustained motion, enclosure and matching speech.
                let motion = min(1, (end.time - start.time) / 2)
                let loop = stroke.region(in: size)?.score ?? 0
                let spoken = nearby.contains { $0.time >= start.time && $0.time <= time }
                consider(time, "drew", 3 + motion + loop + (spoken ? 1 : 0), point: end)
            }
            for change in changes {
                if let end = change.reverted {
                    consider((change.time + end) / 2, "brief flash", 7)
                } else {
                    consider(change.time + 0.05, "", 1)
                }
            }
            for click in events.clicks where click.down {
                let t = click.point.time
                let change = changes.first { (0...0.6).contains($0.time - t) }
                consider((change?.time ?? t) + 0.05, "clicked", change == nil ? 2 : 4, point: click.point)
            }
            for cue in nearby { consider(cue.time, cue.action, 2.5) }
            if !estimated {
                for t in sentenceEnds { consider(t, "", 1) }
            }
            for pause in pauses {
                let t = min(pause.upperBound - 0.1, max(pause.lowerBound + 0.1, center))
                if abs(t - center) <= step / 4 { consider(t, "rested the pointer", 0) }
            }
            let frame = best?.moment ?? Moment(time: min(last, center))
            if frames.last?.path != frame.path { frames.append(frame) }
        }
        // A single-tile take can contain both a completed gesture and a
        // transient response. Keep the action as well as its result.
        if count == 1, frames.first?.action == "brief flash",
           let point = events.strokes.first?.points.last {
            let action = Moment(time: min(last, point.time + 0.05), action: "drew", point: point)
            if action.path != frames.first?.path { frames.append(action) }
            frames.sort { $0.time < $1.time }
        }
        return frames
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
        lines += ["", "For another moment, run `cysms . show \(seconds(min(2, take.manifest.duration / 2)))` in this folder.", ""]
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
