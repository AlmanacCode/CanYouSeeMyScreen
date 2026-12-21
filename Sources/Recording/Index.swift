import Foundation

/// The files an agent reads first: README.md and the selected full-size frames.
public enum Index {
    /// Picks the frames, writes them under frames/ and rewrites README.md. Safe to repeat.
    public static func build(_ folder: URL) async throws {}
}
