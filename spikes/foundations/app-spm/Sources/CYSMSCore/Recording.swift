import Foundation

/// The manifest every recording folder carries. Shared by the app (writer)
/// and the CLI (reader), so the format has exactly one definition.
public struct RecordingManifest: Codable, Sendable, Equatable {
    public var formatVersion: Int
    public var id: String
    public var createdAt: Date
    public var durationSeconds: Double
    public var video: String

    public init(id: String, createdAt: Date, durationSeconds: Double, video: String = "video.mp4") {
        self.formatVersion = 1
        self.id = id
        self.createdAt = createdAt
        self.durationSeconds = durationSeconds
        self.video = video
    }
}

public enum RecordingStore {
    /// `~/Movies/CanYouSeeMyScreen/` (conclusions §6).
    public static var root: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Movies/CanYouSeeMyScreen", directoryHint: .isDirectory)
    }
}
