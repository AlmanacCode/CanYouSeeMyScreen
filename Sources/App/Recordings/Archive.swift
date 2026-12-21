import Foundation
import Recording

struct Clip: Sendable {
    let url: URL
    let date: Date
    let duration: Double
    let text: String
    let bytes: Int
    var movie: URL { url.appending(path: "recording.mp4") }
    var length: String {
        let s = Int(duration.rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
    }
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
        let manifest: Manifest = try load("manifest.json")
        struct Summary: Decodable { let text: String }
        let transcript: Summary = try load("transcript.json")
        guard (0...Double(Int32.max)).contains(manifest.duration) else { throw Failure.changed }
        let keys: Set<URLResourceKey> = [.fileSizeKey, .isSymbolicLinkKey]
        let files = try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: Array(keys))
        let bytes = try files.reduce(0) { sum, file in
            let values = try file.resourceValues(forKeys: keys)
            guard values.isSymbolicLink != true else { throw Failure.unsafe }
            return sum + (values.fileSize ?? 0)
        }
        return Clip(
            url: url, date: manifest.date, duration: manifest.duration, text: transcript.text, bytes: bytes)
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
        guard names.isSuperset(of: ["recording.mp4", "manifest.json", "events.json", "transcript.json"]),
            names.isSubset(of: [
                "recording.mp4", "manifest.json", "events.json", "transcript.json", "audio.wav", ".DS_Store",
            ])
        else { throw Failure.unsafe }
        let current = try read(clip.url)
        guard current.date == clip.date, current.bytes == clip.bytes, current.text == clip.text else {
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
