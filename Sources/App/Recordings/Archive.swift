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
    // Making the overview replaces the README and timing data. The original files stay put.
    struct Identity: Equatable, Sendable {
        let folder: UInt64
        let movie: UInt64
        let movieBytes: Int
    }
    var identity: Identity?
    var note = ""
    var kept = false
    /// Width over height of the video.
    var ratio = 1.6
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

/// A recording in the Trash, and where it came from.
struct Trashed: Sendable {
    let clip: Clip
    let url: URL
}

actor Archive {
    let root: URL
    private let trash: @Sendable (URL) throws -> URL
    init(root: URL = Library.root, trash: @escaping @Sendable (URL) throws -> URL = Archive.finder) {
        self.root = root
        self.trash = trash
    }
    enum Failure: Error { case unsafe, changed, emptied }
    static let finder: @Sendable (URL) throws -> URL = { folder in
        var destination: NSURL?
        try FileManager.default.trashItem(at: folder, resultingItemURL: &destination)
        guard let destination else { throw Failure.changed }
        return destination as URL
    }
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
    private func read(_ url: URL, forDeletion: Bool = false) throws -> Clip {
        try validate(url)
        guard let folderID = try url.resourceValues(forKeys: [.fileIdentifierKey]).fileIdentifier else {
            throw Failure.unsafe
        }
        try Library.migrate(url)
        guard try url.appending(path: RecordingFile.data.rawValue)
            .resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false else { throw Failure.unsafe }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        func load<T: Decodable>(_ name: String) throws -> T {
            let file = url.appending(path: name)
            let values = try file.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey])
            guard values.isSymbolicLink == false, values.isRegularFile == true else { throw Failure.unsafe }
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
        let keys: Set<URLResourceKey> = [.fileSizeKey, .isSymbolicLinkKey, .isDirectoryKey, .isRegularFileKey]
        let files = try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: Array(keys))
        var identity: Clip.Identity?
        var kept = false
        let bytes = try files.reduce(0) { sum, file in
            let values = try file.resourceValues(forKeys: keys)
            guard values.isSymbolicLink == false else { throw Failure.unsafe }
            if forDeletion {
                guard let kind = RecordingFile(rawValue: file.lastPathComponent),
                      kind == .frames || kind == .data ? values.isDirectory == true : values.isRegularFile == true
                else { throw Failure.unsafe }
            }
            if file.lastPathComponent == RecordingFile.movie.rawValue {
                let movie = try file.resourceValues(forKeys: [.fileIdentifierKey, .isRegularFileKey])
                guard movie.isRegularFile == true, let id = movie.fileIdentifier, let size = values.fileSize
                else { throw Failure.unsafe }
                identity = Clip.Identity(folder: folderID, movie: id, movieBytes: size)
            }
            if values.isDirectory == true {
                let directory = RecordingFile(rawValue: file.lastPathComponent)
                guard directory == .frames || directory == .data else { throw Failure.unsafe }
                let children = try FileManager.default.contentsOfDirectory(
                    at: file, includingPropertiesForKeys: Array(keys))
                if directory == .frames, forDeletion, !children.isEmpty {
                    guard let owned = try? Library.oldFrames(url),
                          children.allSatisfy({ owned.contains(RecordingFile.frames.rawValue + "/" + $0.lastPathComponent) })
                    else { throw Failure.unsafe }
                }
                return try children.reduce(sum) { total, child in
                    let entry = try child.resourceValues(forKeys: keys)
                    guard entry.isSymbolicLink == false else { throw Failure.unsafe }
                    if directory == .data {
                        guard let kind = RecordingFile(rawValue: "data/" + child.lastPathComponent) else {
                            throw Failure.unsafe
                        }
                        if kind == .kept {
                            guard entry.fileSize == 0 else { throw Failure.unsafe }
                            kept = true
                        }
                        if kind == .cache {
                            guard entry.isDirectory == true else { throw Failure.unsafe }
                            let cached = try FileManager.default.contentsOfDirectory(at: child, includingPropertiesForKeys: Array(keys))
                            return try cached.reduce(total) { sum, item in
                                let value = try item.resourceValues(forKeys: keys)
                                guard value.isSymbolicLink == false, value.isRegularFile == true else { throw Failure.unsafe }
                                if forDeletion {
                                    guard item.lastPathComponent.wholeMatch(of: /[0-9a-f]{24}\.(png|jpg|mp4)/) != nil
                                    else { throw Failure.unsafe }
                                }
                                return sum + (value.fileSize ?? 0)
                            }
                        }
                    }
                    guard entry.isRegularFile == true else { throw Failure.unsafe }
                    return total + (entry.fileSize ?? 0)
                }
            }
            return sum + (values.fileSize ?? 0)
        }
        let incomplete = manifest.partial == true || transcript.partial == true
        let note = [manifest.interruption, incomplete ? "Transcript incomplete." : nil, transcript.issue]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
        return Clip(
            url: url, date: manifest.date, duration: manifest.duration, text: transcript.text,
            bytes: bytes, identity: identity, note: note, kept: kept,
            ratio: manifest.width > 0 && manifest.height > 0
                ? Double(manifest.width) / Double(manifest.height) : 1.6)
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
    @discardableResult func delete(_ clip: Clip) async throws -> URL {
        try validate(clip.url)
        guard clip.url.lastPathComponent.wholeMatch(of: /[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{4}(-[0-9]+)?/) != nil
        else { throw Failure.unsafe }
        await Overview.stop(clip.url)
        try Task.checkCancellation()
        // Read fresh resource values after yielding, including the folder identifier.
        let folder = URL(fileURLWithPath: clip.url.path, isDirectory: true)
        try validate(folder)
        let names = Set(try FileManager.default.contentsOfDirectory(atPath: folder.path))
        guard names.isSuperset(of: Library.required), names.isSubset(of: Library.known)
        else { throw Failure.unsafe }
        let current = try read(folder, forDeletion: true)
        guard let identity = clip.identity, current.identity == identity, current.date == clip.date,
            current.text == clip.text, current.duration == clip.duration, current.note == clip.note, current.kept == clip.kept
        else {
            throw Failure.changed
        }
        return try trash(clip.url)
    }
    /// Kept recordings are marked beside the manifest. A changed manifest would rebuild the overview.
    func keep(_ folder: URL, _ on: Bool) throws {
        try validate(folder)
        let mark = folder.appending(path: RecordingFile.kept.rawValue)
        let data = try folder.appending(path: RecordingFile.data.rawValue)
            .resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard data.isDirectory == true, data.isSymbolicLink == false else { throw Failure.unsafe }
        if FileManager.default.fileExists(atPath: mark.path) {
            let info = try mark.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
            guard info.isRegularFile == true, info.isSymbolicLink == false, info.fileSize == 0 else { throw Failure.unsafe }
            if !on { try FileManager.default.removeItem(at: mark) }
        } else if on {
            try Data().write(to: mark, options: .withoutOverwriting)
        }
    }
    @discardableResult func restore(_ item: Trashed) throws -> URL {
        guard FileManager.default.fileExists(atPath: item.url.path) else { throw Failure.emptied }
        return try Library.place(item.url, as: item.clip.url.lastPathComponent, in: root)
    }
    func folder() throws -> URL {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }
}
