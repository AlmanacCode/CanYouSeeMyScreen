import Foundation

/// All callers for the same folder await one writer. Keep it registered until
/// cancellation has drained any in-progress AVFoundation or file operation.
actor IndexWork {
    private var active = [String: Task<Void, Error>]()

    func run(_ folder: URL, operation: @escaping @Sendable () async throws -> Void) async throws {
        let key = folder.standardizedFileURL.path
        if let existing = active[key] {
            try await existing.value
            return
        }
        let task = Task.detached(priority: .utility, operation: operation)
        active[key] = task
        defer { active[key] = nil }
        try await task.value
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

    /// The README is committed last. Check its selected section only, since
    /// the speech in the timeline can contain arbitrary file names.
    public static func isComplete(_ folder: URL) -> Bool {
        do {
            let readme = folder.appending(path: RecordingFile.readme.rawValue)
            let date = try readme.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            guard let date else { return false }
            for file in [RecordingFile.manifest, .transcript, .events, .text] {
                let url = folder.appending(path: file.rawValue)
                let info = try url.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey])
                guard info.isRegularFile == true, let modified = info.contentModificationDate, modified <= date else {
                    return false
                }
            }
            let lines = try String(contentsOf: readme, encoding: .utf8).split(separator: "\n")
            guard lines.first?.hasSuffix(" · index ready") == true,
                  let start = lines.firstIndex(of: "## Selected frames"),
                  let end = lines.firstIndex(of: "## Timeline"), start + 1 < end else { return false }
            for line in lines[(start + 1)..<end] {
                guard let path = line.split(separator: " ").last,
                      path.hasPrefix(RecordingFile.frames.rawValue + "/"),
                      path.dropFirst(RecordingFile.frames.rawValue.count + 1).wholeMatch(of: /[0-9]+\.[0-9]{3}\.png/) != nil
                else { return false }
                let info = try folder.appending(path: String(path)).resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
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
                let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
                guard Library.required.isSubset(of: files), Set(files).isSubset(of: Library.known) else { continue }
                try await build(folder)
            } catch {
                NSLog("Could not resume recording index: %@", error.localizedDescription)
            }
        }
    }
}
