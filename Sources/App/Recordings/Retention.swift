import Foundation

/// Reserve one folder at a time on the UI actor. A click can arrive while an earlier
/// folder is moving, so the protection check belongs inside the loop.
@MainActor final class Retention {
    private(set) var moving: URL?

    func expire(
        _ clips: [Clip], days: Int, in archive: Archive,
        protected: () -> Set<URL>
    ) async throws -> [URL] {
        guard days > 0, moving == nil else { return [] }
        let cutoff = Date.now.addingTimeInterval(-86400 * Double(days))
        var trashed = [URL]()
        for clip in clips where clip.date < cutoff {
            try Task.checkCancellation()
            guard !protected().contains(clip.url) else { continue }
            moving = clip.url
            defer { moving = nil }
            trashed.append(try await archive.delete(clip))
        }
        return trashed
    }
}
