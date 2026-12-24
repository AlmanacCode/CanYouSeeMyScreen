import AVFoundation
import CryptoKit
import Foundation

/// The one list of names inside a recording folder. Use these, never a literal.
public enum RecordingFile: String, CaseIterable, Sendable {
    case data = "data", cache = "data/.cache", finder = ".DS_Store"
    case overview = "overview.jpg", readme = "README.md"
    case movie = "recording.mp4", manifest = "data/manifest.json"
    case transcript = "data/transcript.json", events = "data/events.json"
    /// An empty file. Its presence protects the recording from automatic deletion.
    case kept = "data/kept"
    /// Written by 0.3 and earlier. Nothing reads the pictures, but deleting a recording takes them too.
    case frames = "frames", index = "data/index.json"
}

public enum Library {
    /// Top-level names every finished recording has, including older recordings.
    public static let required = Set([RecordingFile.movie, .data].map(\.rawValue))
    /// Every top-level name the app or `see` may create in a recording folder.
    public static let known = Set(RecordingFile.allCases.map(\.rawValue).filter { !$0.contains("/") })

    public static var root: URL {
        FileManager.default.homeDirectoryForCurrentUser.appending(path: "Movies/CanYouSeeMyScreen")
    }

    /// The pictures 0.3 and earlier saved in `frames`. Never take a file name from the index as
    /// permission to delete it: only a path made from one of its times counts.
    public static func oldFrames(_ folder: URL) throws -> Set<String> {
        struct Old: Decodable {
            struct Row: Decodable { let time: Double; let hasFrame: Bool }
            let rows: [Row]
        }
        let index = folder.appending(path: RecordingFile.index.rawValue)
        let info = try index.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard info.isRegularFile == true, info.isSymbolicLink == false else { throw CocoaError(.fileReadNoPermission) }
        return Set(try JSONDecoder().decode(Old.self, from: Data(contentsOf: index)).rows.filter(\.hasFrame).map {
            RecordingFile.frames.rawValue + String(format: "/%07.3f.png", $0.time)
        })
    }

    /// One move publishes or restores a whole recording. A taken name becomes -2, then -3.
    public static func place(_ folder: URL, as name: String, in root: URL) throws -> URL {
        let minute = name.prefix(15) // yyyy-MM-dd-HHmm
        var index = 1
        while true {
            let target = root.appending(path: index == 1 ? name : "\(minute)-\(index)", directoryHint: .isDirectory)
            do {
                try FileManager.default.moveItem(at: folder, to: target)
                return target
            } catch CocoaError.fileWriteFileExists { index += 1 }
        }
    }

    /// Where `see` keeps a picture it was asked for. The same question finds it again.
    public static func cache(_ folder: URL, key: String, ext: String) throws -> URL {
        let cache = folder.appending(path: RecordingFile.cache.rawValue)
        do { try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: false) }
        catch CocoaError.fileWriteFileExists {
            let info = try cache.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard info.isDirectory == true, info.isSymbolicLink == false else { throw CocoaError(.fileWriteFileExists) }
        }
        let name = SHA256.hash(data: Data(key.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
        return cache.appending(path: "\(name).\(ext)")
    }

    public static func paste(_ text: String, folder: URL) -> String {
        // The final space terminates the mention in text-based composers.
        let mention = "@~/Movies/CanYouSeeMyScreen/\(folder.lastPathComponent) "
        return text.isEmpty ? mention : text + "\n" + mention
    }
}

/// A private sibling directory lets one rename publish the entire recording.
public final class Writer: Sendable {
    private let descriptor: Int32
    deinit { close(descriptor) }

    private static func lock(_ folder: URL) throws -> Int32 {
        let fd = open(folder.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_EXLOCK | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        return fd
    }

    fileprivate init(resuming folder: URL) throws {
        staging = folder
        descriptor = try Self.lock(folder)
    }

    private let staging: URL
    public var movie: URL { staging.appending(path: RecordingFile.movie.rawValue) }

    public init(root: URL = Library.root) throws {
        staging = root.appending(path: ".pending-\(UUID())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        descriptor = try Self.lock(staging)
        try Library.prepareData(staging)
    }

    public func discard() throws { try FileManager.default.removeItem(at: staging) }

    /// A movie that cannot be opened may still be repairable, so it goes to the Trash.
    fileprivate func setAside() throws { try FileManager.default.trashItem(at: staging, resultingItemURL: nil) }

    public func publish(_ recording: Recording) throws -> URL {
        guard FileManager.default.fileExists(atPath: movie.path) else { throw CocoaError(.fileNoSuchFile) }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        func save(_ value: some Encodable, _ file: RecordingFile) throws {
            try encoder.encode(value).write(to: staging.appending(path: file.rawValue), options: .atomic)
        }
        try save(recording.manifest, .manifest)
        try save(recording.transcript, .transcript)
        var take = recording
        take.events.pointer = recording.events.pointer.reduce(into: []) { points, point in
            if let last = points.last, last.display == point.display, last.x == point.x,
               last.y == point.y, last.width == point.width, last.height == point.height { return }
            points.append(point)
        }
        try save(take.events, .events)
        try Overview.placeholder(take).write(to: staging.appending(path: RecordingFile.readme.rawValue), atomically: true, encoding: .utf8)
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd-HHmm"
        return try Library.place(staging, as: format.string(from: recording.manifest.date),
                                 in: staging.deletingLastPathComponent())
    }
}

public struct Reader {
    public init() {}
    public func list(root: URL = Library.root) throws -> [URL] {
        do {
            return try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil,
                                                               options: .skipsHiddenFiles)
                .filter { folder in
                    [RecordingFile.manifest.rawValue, "manifest.json"].contains {
                        FileManager.default.fileExists(atPath: folder.appending(path: $0).path)
                    }
                }
                .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedDescending }
        } catch CocoaError.fileReadNoSuchFile { return [] }
    }

    public func read(_ folder: URL) throws -> Recording {
        try Library.migrate(folder)
        return try Recording(manifest: load(.manifest, folder), transcript: load(.transcript, folder),
                             events: load(.events, folder))
    }

    /// One line for a list: how long the recording is and how it starts. The events can be large, so they stay unread.
    public func summary(_ folder: URL) async throws -> (duration: Double, words: String) {
        let take = try metadata(folder)
        return (try await Footage(folder, take: take).duration, plainText(take.transcript.text))
    }

    private func metadata(_ folder: URL) throws -> Recording {
        try Library.migrate(folder)
        return try Recording(manifest: load(.manifest, folder), transcript: load(.transcript, folder),
                             events: Events(pointer: [], clicks: [], strokes: []))
    }

    /// The same word timing and punctuation as the CLI, without loading pointer history.
    public func captionWords(_ folder: URL) throws -> (words: [Word], duration: Double) {
        let take = try metadata(folder)
        return (Speech(take).words, take.manifest.duration)
    }

    private func load<T: Decodable>(_ file: RecordingFile, _ folder: URL) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(T.self, from: Data(contentsOf: folder.appending(path: file.rawValue)))
    }
}

extension Library {
    static func prepareData(_ folder: URL) throws {
        let directory = folder.appending(path: RecordingFile.data.rawValue)
        do { try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false) }
        catch CocoaError.fileWriteFileExists {
            let info = try directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard info.isDirectory == true, info.isSymbolicLink == false else { throw CocoaError(.fileWriteFileExists) }
        }
    }

    /// Move the manifest last. Its old name signals that an interrupted migration must resume.
    public static func migrate(_ folder: URL) throws {
        try migrate(folder, pending: false)
    }

    private static func migrate(_ folder: URL, pending: Bool) throws {
        let manager = FileManager.default
        guard pending || manager.fileExists(atPath: folder.appending(path: "manifest.json").path) else { return }
        guard try folder.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false else {
            throw CocoaError(.fileReadNoPermission)
        }
        // Only old layouts require serialization. The manifest moves last.
        let legacy = folder.appending(path: "manifest.json")
        let fd = pending ? -1 : open(legacy.path, O_RDONLY | O_NOFOLLOW | O_EXLOCK | O_CLOEXEC)
        defer { if fd >= 0 { close(fd) } }
        if !pending {
            guard manager.fileExists(atPath: legacy.path) else { return }
            guard fd >= 0 else { throw CocoaError(.fileReadNoPermission) }
            guard manager.fileExists(atPath: folder.appending(path: RecordingFile.movie.rawValue).path) else {
                throw CocoaError(.fileNoSuchFile)
            }
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            _ = try decoder.decode(Manifest.self, from: Data(contentsOf: folder.appending(path: "manifest.json")))
        }
        try prepareData(folder)
        for file in [RecordingFile.events, .transcript, .cache, .manifest] {
            let destination = folder.appending(path: file.rawValue)
            let source = folder.appending(path: destination.lastPathComponent)
            if file == .manifest {
                let plain = folder.appending(path: "transcript.txt")
                if manager.fileExists(atPath: plain.path) {
                    let json = folder.appending(path: RecordingFile.transcript.rawValue)
                    let transcript = try JSONDecoder().decode(Transcript.self, from: Data(contentsOf: json))
                    if try Data(contentsOf: plain) == Data((transcript.text + "\n").utf8) {
                        try manager.removeItem(at: plain)
                    }
                }
            }
            guard manager.fileExists(atPath: source.path) else { continue }
            let info = try source.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey, .isRegularFileKey])
            guard info.isSymbolicLink == false, file == .cache ? info.isDirectory == true : info.isRegularFile == true
            else { throw CocoaError(.fileReadNoPermission) }
            try manager.moveItem(at: source, to: destination)
        }
    }

    // Check the complete staging tree before migration can move anything.
    // Return canonical paths so a legacy file cannot shadow a current file.
    private static func pendingFiles(_ folder: URL) throws -> Set<String>? {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey]
        let legacy = [RecordingFile.events, .transcript, .manifest]
        var files = Set<String>()
        func inspect(_ directory: URL, prefix: String) throws -> Bool {
            for child in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys)) {
                let values = try child.resourceValues(forKeys: keys)
                guard values.isSymbolicLink == false else { return false }
                let path = prefix + child.lastPathComponent
                if path == RecordingFile.data.rawValue {
                    guard values.isDirectory == true, try inspect(child, prefix: path + "/") else { return false }
                    continue
                }
                guard values.isRegularFile == true else { return false }
                if path == "transcript.txt" {
                    files.insert(path)
                    continue
                }
                guard let file = RecordingFile(rawValue: path) ?? legacy.first(where: { $0.rawValue == "data/" + path }),
                      file != .frames, file != .cache, files.insert(file.rawValue).inserted else { return false }
            }
            return true
        }
        return try inspect(folder, prefix: "") ? files : nil
    }

    /// Only our UUID directories, with no unknown files or symlinks, are eligible.
    public static func recover(root: URL = root) async throws -> [URL] {
        let manager = FileManager.default
        let folders: [URL]
        do { folders = try manager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) }
        catch CocoaError.fileReadNoSuchFile { return [] }
        var recovered = [URL]()
        var failure: Error?
        for folder in folders where folder.lastPathComponent.hasPrefix(".pending-") {
            guard UUID(uuidString: String(folder.lastPathComponent.dropFirst(9))) != nil else { continue }
            do {
                let writer = try Writer(resuming: folder)
                guard let files = try pendingFiles(folder) else { continue }
                guard files.contains(RecordingFile.movie.rawValue) else {
                    // A transcript or drawing may be all that survived the crash.
                    if files.isEmpty { try writer.discard() }
                    continue
                }
                try migrate(folder, pending: true)
                guard !manager.fileExists(atPath: folder.appending(path: "transcript.txt").path) else { continue }
                if let url = try await writer.recover(files: files) {
                    recovered.append(url)
                }
            } catch POSIXError.EAGAIN { continue }
            catch { failure = error }
        }
        Task.detached(priority: .utility) { await Overview.resume(in: root) }
        if let failure { throw failure }
        return recovered
    }
}

private extension Writer {
    func recover(files: Set<String>) async throws -> URL? {
        let asset = AVURLAsset(url: movie)
        let duration: CMTime
        let size: CGSize
        do {
            duration = try await asset.load(.duration)
            guard duration.isNumeric, duration.seconds > 0,
                  let track = try await asset.loadTracks(withMediaType: .video).first else {
                try setAside()
                return nil
            }
            size = try await track.load(.naturalSize)
            _ = try await AVAssetImageGenerator(asset: asset).image(at: .zero)
        } catch let error as AVError where [.fileFormatNotRecognized, .fileFailedToParse, .invalidSourceMedia].contains(error.code) {
            try setAside()
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        func load<T: Decodable>(_ file: RecordingFile) throws -> T? {
            guard files.contains(file.rawValue) else { return nil }
            let data = try Data(contentsOf: staging.appending(path: file.rawValue))
            do { return try decoder.decode(T.self, from: data) }
            catch is DecodingError { return nil }
        }
        let date = try movie.resourceValues(forKeys: [.creationDateKey]).creationDate ?? Date()
        var manifest = try load(.manifest) ?? Manifest(date: date, duration: duration.seconds,
                                         width: Int(size.width), height: Int(size.height))
        // A crash may leave a shorter playable movie than the original hold.
        manifest.duration = duration.seconds
        manifest.interruption = manifest.interruption ?? "Recovered after unexpected shutdown"
        var transcript: Transcript = try load(.transcript) ?? Transcript(text: "", words: [], issue: "Dictation interrupted")
        if transcript.engine == nil { transcript.partial = true }
        manifest.partial = transcript.partial
        let events: Events = try load(.events) ?? Events(pointer: [], clicks: [], strokes: [])
        return try publish(Recording(manifest: manifest, transcript: transcript, events: events))
    }
}
