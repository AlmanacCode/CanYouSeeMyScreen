import Foundation

/// The spoken words in order, grouped into sentences.
struct Speech {
    let words: [Word]
    let sentences: [Range<Int>]

    init(_ take: Recording) {
        let tokens = take.transcript.videoText.split(whereSeparator: \.isWhitespace).map(String.init)
        let timed = take.transcript.words
        var words = timed
        if timed.isEmpty {
            let step = take.manifest.duration / Double(max(1, tokens.count))
            words = tokens.enumerated().map { i, text in
                Word(text: text, start: Double(i) * step, end: Double(i + 1) * step, interpolated: true)
            }
        } else if timed.count == tokens.count {
            // The text has the punctuation the recognizer leaves out of its words.
            for i in words.indices { words[i].text = tokens[i] }
        }
        self.words = words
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

    /// What was being said between two times. A recognizer can stamp many words with one time, so a
    /// stretch gives no more words than a person can say in it.
    func text(from start: Double, to end: Double) -> String {
        let said = words.filter { $0.end >= start && $0.start <= end }
        let most = Int((end - start) * 5) + 5
        return Self.join(said.prefix(most)) + (said.count > most ? " …" : "")
    }

    struct Match { let start, end: Double; let sentence: String }

    /// Every place a phrase was said, ignoring case and punctuation.
    func matches(_ phrase: String) -> [Match] {
        func tokens(_ string: String) -> [String] {
            string.lowercased().replacing(/['’]/, with: "")
                .split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        }
        let needle = tokens(phrase)
        let heard = words.enumerated().flatMap { i, word in tokens(withoutTags(word.text)).map { (text: $0, word: i) } }
        guard !needle.isEmpty, needle.count <= heard.count else { return [] }
        return (0...(heard.count - needle.count)).compactMap { i in
            guard needle.indices.allSatisfy({ heard[i + $0].text == needle[$0] }) else { return nil }
            let first = heard[i].word, last = heard[i + needle.count - 1].word
            let around = sentences.filter { $0.overlaps(first..<(last + 1)) }
            return Match(start: words[first].start, end: words[last].end,
                         sentence: Self.join(words[around[0].lowerBound..<around[around.count - 1].upperBound]))
        }
    }

    private static func join(_ words: some Sequence<Word>) -> String {
        words.map { withoutTags($0.text) }.joined(separator: " ").split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }
}

/// Dictation can return a list as HTML. Only its own tags go: someone may well say "a < b".
private func withoutTags(_ text: String) -> String {
    text.replacing(/<\/?(ul|ol|li|p|b|i|em|strong|br) ?\/?>/, with: " ")
}

/// The transcript as plain paragraphs, with "- " for list items.
func plainText(_ text: String) -> String {
    withoutTags(text.replacing(/<li>\s*/, with: "\n- "))
        .replacing(/[ \t]+/, with: " ")
        .replacing(/[ ]?\n[ ]?/, with: "\n")
        .replacing(/\n{3,}/, with: "\n\n")
        .trimmingCharacters(in: .whitespacesAndNewlines)
}

extension Recording {
    /// The transcript as a player lights it up: word by word, or a sentence at a time where the
    /// times are only estimates.
    public var spoken: [Word] {
        let speech = Speech(self)
        return speech.sentences.flatMap { range -> [Word] in
            let words = Array(speech.words[range])
            guard words.contains(where: { $0.interpolated == true }), let first = words.first, let last = words.last
            else { return words }
            return [Word(text: words.map(\.text).joined(separator: " "), start: first.start, end: last.end,
                         interpolated: true)]
        }
    }
}
