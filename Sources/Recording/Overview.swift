import CryptoKit
import Darwin
import Foundation

public struct SeeError: LocalizedError {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

/// A time as people write it: 1:05, or 1:05.2 with tenths.
public func stamp(_ seconds: Double, tenths: Bool = false) -> String {
    let units = Int((max(0, seconds) * (tenths ? 10 : 1)).rounded()), minute = tenths ? 600 : 60
    let rest = units % minute
    return tenths ? String(format: "%d:%02d.%d", units / minute, rest / 10, rest % 10)
        : String(format: "%d:%02d", units / minute, rest)
}

/// `overview.jpg` and `README.md`: what `see REC` shows, saved in the folder when a recording ends.
public enum Overview {
    /// Raise this when the pictures or the words change, and every recording gets a new overview.
    private static let version = 2
    static let work = OverviewWork()

    /// What `see REC` prints. Makes the overview first if there is none, or it no longer matches.
    public static func read(_ folder: URL) async throws -> String {
        if let text = current(folder) { return text }
        try await build(folder)
        guard let text = current(folder) else { throw SeeError("The recording changed while it was being read. Try again.") }
        return text
    }

    public static func isCurrent(_ folder: URL) -> Bool { current(folder) != nil }

    /// Wait until the active writer for this folder has stopped.
    public static func stop(_ folder: URL) async { await work.stop(folder) }

    // MARK: The files

    // README.md is written last, and its final line names what it was made from. One line in one file
    // then says whether the pictures and the words are both there and up to date.
    private static func seal(_ folder: URL) throws -> String {
        var hash = SHA256()
        hash.update(data: Data("\(version) \(home(folder).path)".utf8))
        for file in [RecordingFile.manifest, .transcript, .events] {
            hash.update(data: try Data(contentsOf: folder.appending(path: file.rawValue), options: .mappedIfSafe))
        }
        return "<!-- see " + hash.finalize().prefix(16).map { String(format: "%02x", $0) }.joined() + " -->\n"
    }

    private static func home(_ folder: URL) -> URL { folder.standardizedFileURL.resolvingSymlinksInPath() }

    private static func current(_ folder: URL) -> String? {
        guard let text = try? String(contentsOf: folder.appending(path: RecordingFile.readme.rawValue), encoding: .utf8),
              let seal = try? seal(folder), text.hasSuffix(seal),
              let sheet = try? folder.appending(path: RecordingFile.overview.rawValue)
                .resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              sheet.isRegularFile == true, (sheet.fileSize ?? 0) > 0 else { return nil }
        return String(text.dropLast(seal.count))
    }

    // A second recording in the same minute can reuse the name after a move.
    private static func folderID(_ folder: URL) -> ino_t? {
        var info = stat()
        return stat(folder.path, &info) == 0 ? info.st_ino : nil
    }

    public static func build(_ folder: URL) async throws {
        guard let identity = folderID(folder) else { return }
        // A waiter can join a finished task just as new timings reach disk.
        // Check again outside the registry, even when we only joined a writer.
        for _ in 0..<3 {
            try Task.checkCancellation()
            let finished = try await work.run(folder) {
                guard folderID(folder) == identity, !isCurrent(folder) else { return }
                do {
                    try Library.migrate(folder)
                    // The CLI and the app can both be asked for the same recording.
                    let path = folder.appending(path: RecordingFile.data.rawValue).path
                    let fd = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
                    guard fd >= 0 else { throw CocoaError(.fileReadNoPermission) }
                    defer { close(fd) }
                    while flock(fd, LOCK_EX | LOCK_NB) != 0 {
                        guard errno == EWOULDBLOCK else { throw CocoaError(.fileReadNoPermission) }
                        try await Task.sleep(for: .milliseconds(50))
                    }
                    if !isCurrent(folder) { try await write(folder, identity: identity) }
                } catch {
                    if Task.isCancelled || folderID(folder) != identity { return }
                    throw error
                }
            }
            guard finished, folderID(folder) == identity else { return }
            if isCurrent(folder) { return }
        }
        throw SeeError("The recording keeps changing. Try again in a moment.")
    }

    private static func write(_ folder: URL, identity: ino_t) async throws {
        let seal = try seal(folder)
        let footage = try await Footage(folder, take: Reader().read(folder))
        let activity = Activity(footage.take)
        let moments = activity.overview()
        let sheet = try await activity.sheet(
            moments.map { Panel(time: $0.time, label: stamp($0.time), tag: $0.kind.rawValue) }, from: footage)
        let notes = try await activity.notes(footage)
        try Task.checkCancellation()
        guard folderID(folder) == identity, try seal == self.seal(folder) else { return }
        let file = home(folder).appending(path: RecordingFile.overview.rawValue)
        try save(sheet, to: file)
        let line = "Sheet: \(file.path)  (\(moments.count) tiles, \(sheet.width)×\(sheet.height))"
        let text = activity.report(folder.lastPathComponent, notes: notes, sheet: line, moments: moments)
        try (text + seal).write(to: folder.appending(path: RecordingFile.readme.rawValue), atomically: true, encoding: .utf8)
    }

    /// README.md for the moment between saving a recording and finishing its overview.
    static func placeholder(_ take: Recording) -> String {
        let activity = Activity(take)
        return activity.report("Screen recording", notes: [],
                               sheet: "Sheet: not ready yet. Run ~/.local/bin/see on this folder.", moments: activity.overview())
    }

    /// Limit launch repair to one sequential decoder, newest recording first.
    static func resume(in root: URL) async {
        let folders: [URL]
        do { folders = try Reader().list(root: root) }
        catch {
            NSLog("Could not list recordings: %@", error.localizedDescription)
            return
        }
        for folder in folders {
            if Task.isCancelled { return }
            guard folder.lastPathComponent.wholeMatch(of: /[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{4}(-[0-9]+)?/) != nil,
                  (try? folder.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false,
                  !isCurrent(folder) else { continue }
            do {
                try Library.migrate(folder)
                let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
                guard Library.required.isSubset(of: files), Set(files).isSubset(of: Library.known) else { continue }
                try await build(folder)
            } catch {
                NSLog("Could not make a recording overview: %@", error.localizedDescription)
            }
        }
    }
}

extension Activity {
    // MARK: Words

    /// Only what is wrong. A healthy recording has no notes.
    fileprivate func notes(_ footage: Footage) async throws -> [String] {
        var notes = [footage.warning].compactMap { $0 }
        if let issue = take.transcript.issue, !issue.isEmpty {
            notes.append("NOTE: Transcription: " + String(plainText(issue).prefix(300)))
        }
        let words = take.transcript.words
        let count = max(words.count, take.transcript.text.split(whereSeparator: \.isWhitespace).count)
        if let audio = footage.audio {
            // Sound cannot be more active than it is long, so most recordings need no scan.
            if audio >= 4, Double(count) / audio < 0.45 {
                let active = try await footage.activeAudio()
                if active >= 4, Double(count) / active < 0.45 {
                    notes.append(String(format: "WARNING: %.1fs of active audio detected, but only ", active)
                        + "\(plural(count, "word")) transcribed "
                        + "(raw audio: \(footage.movie.path)).")
                }
            }
            let late = words.filter { $0.start > audio + 5 }.count
            if late > 0 {
                notes.append("WARNING: \(late) of \(words.count) words are timed past the end of the sound "
                    + "(\(stamp(audio))). Their times are wrong.")
            }
        }
        if let stop = take.manifest.audioEndedAt { notes.append("NOTE: The microphone stopped at \(stamp(stop)).") }
        else if take.manifest.partial == true || take.transcript.partial == true {
            notes.append("NOTE: Some of the speech is missing.")
        }
        if let reason = take.manifest.interruption {
            notes.append("NOTE: " + reason.replacingOccurrences(of: "\n", with: " "))
        }
        return notes
    }

    fileprivate func report(_ name: String, notes: [String], sheet: String, moments: [Moment]) -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "EEE d MMM yyyy, HH:mm:ss zzz"
        var lines = ["\(name) · \(stamp(duration)) (\(String(format: "%.1f", duration))s) · "
            + format.string(from: take.manifest.date)]
        let displays = switches.filter { $0.kind == .screen }.count, apps = switches.count - displays
        lines.append("Events: " + ([plural(marks.count, "mark"), plural(presses.count, "click")]
            + (displays > 0 ? [plural(displays, "display switch", "display switches")] : [])
            + (apps > 0 ? [plural(apps, "app or window switch", "app or window switches")] : [])).joined(separator: " · "))
        if let line = clickLine(presses) { lines.append(line) }
        lines += notes + [sheet, "", "Main events:"]
        lines += rows(moments)
        let shown = moments.filter { $0.kind == .mark }.count
        if marks.count > shown { lines.append("  (+\(plural(marks.count - shown, "more mark")). See a stretch to find them.)") }
        let words = plainText(take.transcript.text)
        lines += ["", "Transcript:", words.isEmpty ? "(no speech)" : words, "",
                  "Look closer with ~/.local/bin/see REC, where REC is this folder:",
                  "  see REC 10 · see REC 9..14 --every 0.5 · see REC \"phrase\" · see REC 13 28 41",
                  "  add --zoom (or --zoom x,y,w,h in % of the screen) · --full for native pixels", ""]
        return lines.joined(separator: "\n")
    }

    /// Clicks in movie pixels, the same places as in a `--full` picture.
    func clickLine(_ presses: [Press], label: String = "Clicks") -> String? {
        guard let first = presses.first, let last = presses.last else { return nil }
        let size = CGSize(width: take.manifest.width, height: take.manifest.height)
        func describe(_ press: Press) -> String {
            let place = press.point.location(in: size).map { " (\(Int($0.x)),\(Int($0.y)))" } ?? ""
            return String(format: "%.2fs ", press.time) + press.name + place + (press.released ? "" : " (no release)")
        }
        if presses.count <= 12 { return label + ": " + presses.map(describe).joined(separator: ", ") }
        let held = presses.filter { !$0.released }
        return label + ": \(presses.count) between \(stamp(first.time)) and \(stamp(last.time))"
            + (held.isEmpty ? "" : ", of which " + held.prefix(12).map(describe).joined(separator: ", "))
    }

    /// One line for each picture, and one for each switch or copy that has none.
    private func rows(_ moments: [Moment]) -> [String] {
        let speech = Speech(take)
        var copies = take.events.actions?.filter { $0.action == .copy } ?? []
        func copied(_ action: AppAction) -> String {
            "Copy clicked → clipboard write " + (action.verified ? "verified" : "failed")
        }
        func row(_ time: Double, _ kind: String, _ parts: [String]) -> (Double, String) {
            let tag = "[" + kind.padding(toLength: 6, withPad: " ", startingAt: 0) + "]"
            return (time, "  \(stamp(time))  \(tag)  " + parts.joined(separator: " · "))
        }
        var rows = moments.map { moment in
            var parts = [String]()
            if let change = switches.first(where: { $0.kind == moment.kind && $0.time == moment.event }) {
                parts.append(change.name)
            } else if let app = app(at: moment.time) { parts.append(app.title) }
            if moment.kind == .click {
                if presses.contains(where: { $0.time == moment.event && !$0.released }) { parts.append("(no release)") }
                if let i = copies.firstIndex(where: { (-0.1...1).contains($0.time - moment.event) }) {
                    parts.append(copied(copies.remove(at: i)))
                }
            }
            let said = speech.text(from: moment.event - 1.5, to: moment.event + 2)
            parts.append(said.isEmpty ? "(no transcript here)" : "\"\(said)\"")
            return row(moment.time, moment.kind.rawValue, parts)
        }
        let others = switches.filter { change in !moments.contains { $0.kind == change.kind && $0.event == change.time } }
        rows += others.prefix(24).map { row($0.time, $0.kind.rawValue, [$0.name]) }
        rows += copies.map { row($0.time, "click", [copied($0)]) }
        return rows.sorted { $0.0 < $1.0 }.map(\.1)
            + (others.count > 24 ? ["  (+\(others.count - 24) more switches)"] : [])
    }
}

func plural(_ count: Int, _ one: String, _ many: String? = nil) -> String {
    "\(count) " + (count == 1 ? one : many ?? one + "s")
}
