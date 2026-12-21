import Foundation

@MainActor final class Retention {
    struct Failure: LocalizedError {
        let clip: Clip
        let cause: any Error

        var errorDescription: String? {
            "Check \(clip.url.lastPathComponent) in Finder before trying to move it to Trash again."
        }
    }

    private(set) var moving = Set<URL>()
    var onChange: ([Clip]) -> Void = { _ in }

    // Claim the entire selection in the confirmation handler, before creating a Task.
    func reserve(_ clips: [Clip]) -> [Clip] {
        let batch = clips.filter { moving.insert($0.url).inserted }
        if !batch.isEmpty { onChange([]) }
        return batch
    }

    func moveReserved(_ batch: [Clip], in archive: Archive) async throws -> [URL] {
        var trashed = [URL]()
        defer {
            moving.subtract(batch.map(\.url))
            // Publish successful moves together, even if the next item failed.
            onChange(Array(batch.prefix(trashed.count)))
        }
        for clip in batch {
            try Task.checkCancellation()
            do {
                trashed.append(try await archive.delete(clip))
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                throw Failure(clip: clip, cause: error)
            }
        }
        return trashed
    }

    func expire(
        _ clips: [Clip], days: Int, in archive: Archive,
        protected: () -> Set<URL>
    ) async throws -> [URL] {
        guard days > 0 else { return [] }
        let cutoff = Date.now.addingTimeInterval(-86400 * Double(days))
        let excluded = protected()
        let batch = reserve(clips.filter { $0.date < cutoff && !excluded.contains($0.url) })
        guard !batch.isEmpty else { return [] }
        return try await moveReserved(batch, in: archive)
    }
}
