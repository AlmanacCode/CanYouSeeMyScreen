import Foundation

private enum File: String {
    case movie = "recording.mp4", manifest = "manifest.json"
    case transcript = "transcript.json", events = "events.json"
}

public enum Library {
    public static var root: URL {
        FileManager.default.homeDirectoryForCurrentUser.appending(path: "Movies/CanYouSeeMyScreen")
    }

    public static func paste(_ text: String, folder: URL) -> String {
        "\(text)\nHere's my screen recording:\n~/Movies/CanYouSeeMyScreen/\(folder.lastPathComponent)/"
    }
}

/// A private sibling directory lets one rename publish the entire recording.
public struct Writer: Sendable {
    private let staging: URL
    public var movie: URL { staging.appending(path: File.movie.rawValue) }

    public init(root: URL = Library.root) throws {
        staging = root.appending(path: ".pending-\(UUID())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
    }

    public func discard() throws { try FileManager.default.removeItem(at: staging) }

    public func publish(_ recording: Recording) throws -> URL {
        let manager = FileManager.default
        guard manager.fileExists(atPath: movie.path) else { throw CocoaError(.fileNoSuchFile) }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        func save(_ value: some Encodable, _ file: File) throws {
            try encoder.encode(value).write(to: staging.appending(path: file.rawValue))
        }
        try save(recording.manifest, .manifest)
        try save(recording.transcript, .transcript)
        try save(recording.events, .events)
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
                .filter { FileManager.default.fileExists(atPath: $0.appending(path: File.manifest.rawValue).path) }
                .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedDescending }
        } catch CocoaError.fileReadNoSuchFile { return [] }
    }

    public func read(_ folder: URL) throws -> Recording {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        func load<T: Decodable>(_ file: File) throws -> T {
            try decoder.decode(T.self, from: Data(contentsOf: folder.appending(path: file.rawValue)))
        }
        return try Recording(manifest: load(.manifest), transcript: load(.transcript), events: load(.events))
    }
}
