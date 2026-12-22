import Foundation

/// All callers for the same folder await one writer. Keep it registered until
/// cancellation has drained any in-progress AVFoundation or file operation.
actor OverviewWork {
    private var active = [String: Task<Void, Error>]()

    func start(_ folder: URL, operation: @escaping @Sendable () async throws -> Void) -> Task<Void, Error> {
        let key = folder.standardizedFileURL.path
        if let existing = active[key] { return existing }
        let task = Task.detached(priority: .utility, operation: operation)
        active[key] = task
        return task
    }

    @discardableResult
    func run(_ folder: URL, operation: @escaping @Sendable () async throws -> Void) async throws -> Bool {
        let key = folder.standardizedFileURL.path
        let task = start(folder, operation: operation)
        // Any waiter can finish first. Never unregister a newer replacement.
        defer { if active[key] == task { active[key] = nil } }
        try await task.value
        return !task.isCancelled
    }

    func stop(_ folder: URL) async {
        guard let task = active[folder.standardizedFileURL.path] else { return }
        task.cancel()
        _ = await task.result
    }
}
