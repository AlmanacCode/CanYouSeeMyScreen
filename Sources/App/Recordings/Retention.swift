import Foundation

@MainActor final class Retention {
    struct Failure: LocalizedError {
        let clip: Clip
        let cause: any Error

        var errorDescription: String? {
            "Check \(clip.url.lastPathComponent) in Finder before trying to delete it again."
        }
    }

    private(set) var moving = Set<URL>()
    var onChange: ([Clip]) -> Void = { _ in }

    // Claim the entire selection in the button handler, before creating a Task.
    func reserve(_ clips: [Clip]) -> [Clip] {
        let batch = clips.filter { moving.insert($0.url).inserted }
        if !batch.isEmpty { onChange([]) }
        return batch
    }

    /// Stops at the first failure. Whatever was deleted before it is still returned, so it can be undone.
    func moveReserved(_ batch: [Clip], in archive: Archive) async -> (deleted: [Deleted], failure: Failure?) {
        var deleted = [Deleted]()
        defer {
            moving.subtract(batch.map(\.url))
            // Publish successful moves together, even if the next item failed.
            onChange(deleted.map(\.clip))
        }
        for clip in batch {
            do {
                try Task.checkCancellation()
                deleted.append(try await archive.delete(clip))
            } catch is CancellationError {
                break
            } catch {
                return (deleted, Failure(clip: clip, cause: error))
            }
        }
        return (deleted, nil)
    }

    func expire(
        _ clips: [Clip], hours: Int, in archive: Archive, protected: () -> Set<URL>
    ) async throws -> [Deleted] {
        let excluded = protected()
        let batch = reserve(clips.filter { $0.overdue(after: hours) && !excluded.contains($0.url) })
        let result = await moveReserved(batch, in: archive)
        // Nobody asked for these to go just now, so there is no Undo to wait for.
        try await archive.erase(result.deleted)
        if let failure = result.failure { throw failure }
        return result.deleted
    }
}

/// How long recordings stay. Zero hours means they stay until someone deletes them.
extension Clip {
    func due(after hours: Int) -> Date? {
        hours > 0 && !kept ? date.addingTimeInterval(3600 * Double(hours)) : nil
    }
    func overdue(after hours: Int, now: Date = .now) -> Bool {
        due(after: hours).map { $0 <= now } ?? false
    }
    func left(after hours: Int, now: Date = .now) -> (text: String, soon: Bool) {
        if kept { return ("Kept", false) }
        guard let due = due(after: hours) else { return ("", false) }
        let minutes = due.timeIntervalSince(now) / 60
        if minutes < 60 { return ("\(max(1, Int(minutes.rounded(.up)))) min left", true) }
        return ((minutes < 2880 ? quantity(Int(minutes / 60), "hour") : quantity(Int(minutes / 1440), "day")) + " left", false)
    }
}

func quantity(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }

/// 24 hours reads as 1 day, 36 as 36 hours.
func span(_ hours: Int) -> String {
    hours % 24 == 0 ? quantity(hours / 24, "day") : quantity(hours, "hour")
}
