import Coast
import Foundation
import Recording

struct Clip: Sendable {
    let url: URL
    let date: Date
    let duration: Double
    let text: String
    let bytes: Int
    var movie: URL { url.appending(path: RecordingFile.movie.rawValue) }
    var length: String { Coast.clock(duration.rounded()) }
    var note = ""
    var spokenNote: String { note.isEmpty ? "" : ". " + note }
    var size: String { ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file) }
    var time: String {
        date.formatted(date: .omitted, time: .shortened)
            .replacingOccurrences(of: "\u{202F}", with: " ")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
    }
    var day: String {
        let c = Calendar.current
        if c.isDateInToday(date) { return "Today" }
        if c.isDateInYesterday(date) { return "Yesterday" }
        return date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }
}

actor Archive {
    let root: URL
    init(root: URL = Library.root) { self.root = root }
    enum Failure: Error { case unsafe, changed }
    private func validate(_ url: URL) throws {
        guard url.isFileURL,
            url.deletingLastPathComponent().standardizedFileURL.path == root.standardizedFileURL.path,
            !url.lastPathComponent.hasPrefix("."), !url.lastPathComponent.isEmpty,
            try root.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false,
            try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]).isDirectory == true,
            try url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false,
            url.resolvingSymlinksInPath().deletingLastPathComponent().path == root.resolvingSymlinksInPath().path
        else { throw Failure.unsafe }
    }
    private func read(_ url: URL) throws -> Clip {
        try validate(url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        func load<T: Decodable>(_ name: String) throws -> T {
            let file = url.appending(path: name)
            let values = try file.resourceValues(forKeys: [.isSymbolicLinkKey])
            guard values.isSymbolicLink == false else { throw Failure.unsafe }
            return try decoder.decode(T.self, from: Data(contentsOf: file))
        }
        let manifest: Manifest = try load(RecordingFile.manifest.rawValue)
        struct Summary: Decodable {
            let text: String
            let partial: Bool?
            let issue: String?
        }
        let transcript: Summary = try load(RecordingFile.transcript.rawValue)
        guard (0...Double(Int32.max)).contains(manifest.duration) else { throw Failure.changed }
        let keys: Set<URLResourceKey> = [.fileSizeKey, .isSymbolicLinkKey, .isDirectoryKey]
        let files = try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: Array(keys))
        let bytes = try files.reduce(0) { sum, file in
            let values = try file.resourceValues(forKeys: keys)
            guard values.isSymbolicLink == false else { throw Failure.unsafe }
            if values.isDirectory == true {
                let directory = RecordingFile(rawValue: file.lastPathComponent)
                guard directory == .frames || directory == .cache else { throw Failure.unsafe }
                let children = try FileManager.default.contentsOfDirectory(
                    at: file, includingPropertiesForKeys: Array(keys))
                return try children.reduce(sum) { total, child in
                    let entry = try child.resourceValues(forKeys: keys)
                    guard entry.isSymbolicLink == false, entry.isDirectory == false else { throw Failure.unsafe }
                    return total + (entry.fileSize ?? 0)
                }
            }
            return sum + (values.fileSize ?? 0)
        }
        let incomplete = manifest.partial == true || transcript.partial == true
        let note = [manifest.interruption, incomplete ? "Transcript incomplete." : nil, transcript.issue]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
        return Clip(
            url: url, date: manifest.date, duration: manifest.duration, text: transcript.text, bytes: bytes, note: note)
    }
    func list() throws -> (clips: [Clip], failed: Int) {
        var clips = [Clip]()
        var failed = 0
        for url in try Reader().list(root: root) {
            try Task.checkCancellation()
            do { clips.append(try read(url)) } catch { failed += 1 }
        }
        return (clips.sorted { $0.date > $1.date }, failed)
    }
    @discardableResult func delete(_ clip: Clip) throws -> URL {
        try validate(clip.url)
        guard clip.url.lastPathComponent.wholeMatch(of: /[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{4}(-[0-9]+)?/) != nil
        else { throw Failure.unsafe }
        let names = Set(try FileManager.default.contentsOfDirectory(atPath: clip.url.path))
        guard names.isSuperset(of: Library.required), names.isSubset(of: Library.known)
        else { throw Failure.unsafe }
        let current = try read(clip.url)
        guard current.date == clip.date, current.bytes == clip.bytes, current.text == clip.text,
            current.note == clip.note
        else {
            throw Failure.changed
        }
        var destination: NSURL?
        try FileManager.default.trashItem(at: clip.url, resultingItemURL: &destination)
        guard let destination else { throw Failure.changed }
        return destination as URL
    }
    func folder() throws -> URL {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }
}
