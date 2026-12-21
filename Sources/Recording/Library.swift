import Foundation
import AVFoundation

/// The one list of names inside a recording folder. Use these, never a literal.
public enum RecordingFile: String, CaseIterable, Sendable {
    case frames = "frames", cache = ".cache", finder = ".DS_Store"
    case readme = "README.md", text = "transcript.txt"
    case movie = "recording.mp4", manifest = "manifest.json"
    case transcript = "transcript.json", events = "events.json"
}

public enum Library {
    /// Top-level names every finished recording has, including older recordings.
    public static let required = Set([RecordingFile.movie, .manifest, .events, .transcript].map(\.rawValue))
    /// Every top-level name the app or cysms may create in a recording folder.
    public static let known = Set(RecordingFile.allCases.map(\.rawValue))

    public static var root: URL {
        FileManager.default.homeDirectoryForCurrentUser.appending(path: "Movies/CanYouSeeMyScreen")
    }

    public static func paste(_ text: String, folder: URL) -> String {
        "\(text)\nHere's my screen recording:\n~/Movies/CanYouSeeMyScreen/\(folder.lastPathComponent)/"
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
    }

    public func discard() throws { try FileManager.default.removeItem(at: staging) }

    /// A movie that cannot be opened may still be repairable, so it goes to the Trash.
    fileprivate func setAside() throws { try FileManager.default.trashItem(at: staging, resultingItemURL: nil) }

    public func publish(_ recording: Recording) throws -> URL {
        let manager = FileManager.default
        guard manager.fileExists(atPath: movie.path) else { throw CocoaError(.fileNoSuchFile) }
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
        try take.writeText(in: staging)
        try take.readme().write(to: staging.appending(path: RecordingFile.readme.rawValue), atomically: true, encoding: .utf8)
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd-HHmm"
        let base = format.string(from: recording.manifest.date)
        var index = 1
        while true {
            let name = index == 1 ? base : "\(base)-\(index)"
            let folder = staging.deletingLastPathComponent().appending(path: name, directoryHint: .isDirectory)
            do {
                try manager.moveItem(at: staging, to: folder)
                return folder
            } catch CocoaError.fileWriteFileExists { index += 1 }
        }
    }
}

public struct Reader {
    public init() {}
    public func list(root: URL = Library.root) throws -> [URL] {
        do {
            return try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil,
                                                               options: .skipsHiddenFiles)
                .filter { FileManager.default.fileExists(atPath: $0.appending(path: RecordingFile.manifest.rawValue).path) }
                .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedDescending }
        } catch CocoaError.fileReadNoSuchFile { return [] }
    }

    public func read(_ folder: URL) throws -> Recording {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        func load<T: Decodable>(_ file: RecordingFile) throws -> T {
            try decoder.decode(T.self, from: Data(contentsOf: folder.appending(path: file.rawValue)))
        }
        return try Recording(manifest: load(.manifest), transcript: load(.transcript), events: load(.events))
    }
}

extension Library {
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
                let files = try manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isRegularFileKey])
                guard try files.allSatisfy({
                    guard let file = RecordingFile(rawValue: $0.lastPathComponent),
                          file != .frames, file != .cache else { return false }
                    let values = try $0.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                    return values.isRegularFile == true && values.isSymbolicLink != true
                }) else { continue }
                if let url = try await writer.recover(files: Set(files.map(\.lastPathComponent))) {
                    recovered.append(url)
                    Task.detached(priority: .utility) {
                        do { try await Index.build(url) }
                        catch { NSLog("Recovered recording index: %@", error.localizedDescription) }
                    }
                }
            } catch POSIXError.EAGAIN { continue }
            catch { failure = error }
        }
        if let failure { throw failure }
        return recovered
    }
}

private extension Writer {
    func recover(files: Set<String>) async throws -> URL? {
        guard files.contains(RecordingFile.movie.rawValue) else {
            try discard()
            return nil
        }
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
        var manifest: Manifest = try load(.manifest) ?? Manifest(date: date, duration: duration.seconds,
                                                               width: Int(size.width), height: Int(size.height))
        manifest.interruption = manifest.interruption ?? "Recovered after unexpected shutdown"
        var transcript: Transcript = try load(.transcript) ?? Transcript(text: "", words: [], issue: "Dictation interrupted")
        if transcript.engine == nil { transcript.partial = true }
        manifest.partial = transcript.partial
        let events: Events = try load(.events) ?? Events(pointer: [], clicks: [], strokes: [])
        return try publish(Recording(manifest: manifest, transcript: transcript, events: events))
    }
}
