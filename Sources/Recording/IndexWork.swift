import Foundation

/// All callers for the same folder await one writer. Keep it registered until
/// cancellation has drained any in-progress AVFoundation or file operation.
actor IndexWork {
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

extension Index {
    static let work = IndexWork()

    /// Wait until the active writer for this folder has stopped.
    public static func stop(_ folder: URL) async {
        await work.stop(folder)
    }

    public static func isComplete(_ folder: URL) -> Bool {
        do {
            let state = try IndexState.read(folder)
            let frames = state.rows.filter(\.hasFrame)
            guard !frames.isEmpty, try IndexState.fingerprint(folder) == state.source,
                  FileManager.default.fileExists(atPath: folder.appending(path: RecordingFile.readme.rawValue).path)
            else { return false }
            for frame in frames {
                let file = folder.appending(path: frame.path)
                let info = try file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
                guard info.isRegularFile == true, (info.fileSize ?? 0) > 0 else { return false }
            }
            return true
        } catch { return false }
    }

    /// Limit launch repair to one sequential decoder, newest recording first.
    static func resume(in root: URL) async {
        let folders: [URL]
        do { folders = try Reader().list(root: root) }
        catch {
            NSLog("Could not list recording indexes: %@", error.localizedDescription)
            return
        }
        for folder in folders {
            if Task.isCancelled { return }
            guard folder.lastPathComponent.wholeMatch(of: /[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{4}(-[0-9]+)?/) != nil,
                  (try? folder.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false,
                  !isComplete(folder) else { continue }
            do {
                try Library.migrate(folder)
                let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
                guard Library.required.isSubset(of: files), Set(files).isSubset(of: Library.known) else { continue }
                try await build(folder)
            } catch {
                NSLog("Could not resume recording index: %@", error.localizedDescription)
            }
        }
    }
}
