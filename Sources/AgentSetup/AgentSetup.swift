import CryptoKit
import Darwin
import Foundation

public enum Agent: Int, CaseIterable, Sendable {
    case codex, claude, cursor, gemini, copilot, opencode, amp, windsurf

    fileprivate var configuration: String {
        switch self {
        case .codex: ".codex"
        case .claude: ".claude"
        case .cursor: ".cursor"
        case .gemini: ".gemini"
        case .copilot: ".copilot"
        case .opencode: ".config/opencode"
        case .amp: ".config/amp"
        case .windsurf: ".config/devin"
        }
    }

    fileprivate var skills: [String] {
        let roots: [String]
        switch self {
        case .codex: roots = [".agents"]
        case .gemini: roots = [configuration, ".gemini/antigravity-cli"]
        default: roots = [configuration]
        }
        return roots.map { "\($0)/skills/see-my-screen/SKILL.md" }
    }
}

public struct AgentSetupError: LocalizedError {
    public let failures: [String]
    public var errorDescription: String? { failures.joined(separator: "\n") }
}

public enum AgentSetup {
    private static let lock = NSLock()
    private static var files: FileManager { FileManager.default }
    private static let command = ".local/bin/see"
    /// The command before 0.4. Every skill that used it is replaced along with it.
    private static let oldCommand = ".local/bin/cysms"
    private static let receipt = "app.cysms.installed-sha256"

    public static let skill: String = """
    ---
    name: see-my-screen
    description: >-
      Watch a screen recording. Use this FIRST whenever a message contains
      @~/Movies/CanYouSeeMyScreen/..., ~/Movies/CanYouSeeMyScreen/... or a link to
      that folder, or says "Here's my screen recording:".
    ---
    First run ~/.local/bin/see REC with REC exactly as pasted. Times accept seconds or m:ss.sss.
    Open the image path after "Sheet:" and read it with the events and transcript.
    Timeline rows group nearby events. Speech can refer to earlier actions. Check the lead-up.
      see REC 9..14 --events · event times and mark crops, text only
      see REC 9..10 --frames · consecutive frames for brief changes, up to 16 per sheet
      see REC 10 · before, during and after 0:10
      see REC 9..14 [--every 0.5] · steps through a stretch
      see REC "phrase" · every time it was said
      see REC 13 28 41 · chosen times on one sheet
    Add --zoom (pointer or mark), --zoom x,y,w,h (% of screen) or --full (video pixels).
    Report only what the pixels, events and speech show. Say unknown for the rest; never guess causes.
    """
    private static let currentSkill = Data((skill + "\n<!-- see-my-screen v9 -->\n").utf8)

    // The exact files earlier versions installed: v1, v2, v3, v4, v6, v7 and v8. Only a file that matches one
    // completely is ours to replace or remove, even if its marker survived an edit.
    private static let earlierSkills: Set<String> = [
        "69c5d40af1dc32253e312f9db4c09bef992c81e5248b6e2f5501a12dbd05fe65",
        "28401e806e78fcf5d13d0d15f111f81ab922b156d6c9efcca94846fa65397ea0",
        "7c099d2559635ba8053c7f0067a6a41404f7c84da27f2a9122959bc7ff390171",
        "7de11da3e651046981b223ff1ee7fab8df1945be8129d2e7d1faf95ef8c51570",
        "f461baf1cd30479c88e8dca0a5b0ff3cf36e1ade92216ab8b54728920e742f9f",
        "7c512711a34523f08cf09772f274d69008d70f4a460e5c289a09b1a16d433bc6",
        "ca3dc5657c278c6450cd98715cdf59e3f545ae0c379340b88fee283e7a195238"
    ]

    public static func present(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Set<Agent> {
        func directory(_ path: String) -> Bool {
            var isDirectory: ObjCBool = false
            return files.fileExists(atPath: home.appending(path: path).path, isDirectory: &isDirectory)
                && isDirectory.boolValue
        }
        return Set(Agent.allCases.filter {
            directory($0.configuration) || ($0 == .windsurf && directory(".codeium/windsurf"))
        })
    }

    public static func connected(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Set<Agent> {
        lock.withLock {
            let cli = home.appending(path: command)
            guard files.isExecutableFile(atPath: cli.path), (try? ownedCommand(cli)) == true else { return [] }
            return Set(Agent.allCases.filter { agent in
                agent.skills.allSatisfy { (try? readSkill(home.appending(path: $0))) == currentSkill }
            })
        }
    }

    public static func connect(_ agents: Set<Agent>, cli: URL, home: URL = FileManager.default.homeDirectoryForCurrentUser) throws {
        try update(agents, source: cli, home: home)
    }

    public static func disconnect(_ agents: Set<Agent>, home: URL = FileManager.default.homeDirectoryForCurrentUser) throws {
        try update(agents, source: nil, home: home)
    }

    private static func update(_ agents: Set<Agent>, source: URL?, home: URL) throws {
        guard !agents.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        let cli = home.appending(path: command)
        var failures = [String]()
        func attempt(_ path: String, _ operation: () throws -> Void) {
            do {
                try operation()
            } catch is Conflict {
                failures.append("Move the existing item at ~/\(path) aside and try again.")
            } catch {
                failures.append("Check file permissions for ~/\(path) and try again.")
            }
        }

        if let source {
            attempt(command) { try installCommand(from: source, at: cli) }
            guard failures.isEmpty else { throw AgentSetupError(failures: failures) }
        }
        var paths = Agent.allCases.filter({ agents.contains($0) }).flatMap(\.skills)
        if source != nil {
            // An earlier skill names the old command, so replace them all before it goes.
            paths += Agent.allCases.filter { !agents.contains($0) }.flatMap(\.skills).filter {
                guard let skill = try? readSkill(home.appending(path: $0)) else { return false }
                return skill != currentSkill
            }
        }
        for path in paths {
            attempt(path) {
                let url = home.appending(path: path)
                let existing = try readSkill(url)
                if source != nil {
                    guard existing != currentSkill else { return }
                    try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try currentSkill.write(to: url, options: existing == nil ? .withoutOverwriting : .atomic)
                } else if existing != nil {
                    try unlinkFile(url)
                    // rmdir cannot remove a directory containing a person's other files.
                    _ = rmdir(url.deletingLastPathComponent().path)
                }
            }
        }
        if source != nil && failures.isEmpty { attempt(oldCommand) { try removeOldCommand(home) } }
        if source == nil && failures.isEmpty {
            attempt(command) {
                for path in Agent.allCases.flatMap(\.skills) {
                    let skill = home.appending(path: path)
                    do {
                        if try readSkill(skill) != nil { return }
                    } catch is Conflict {
                        continue
                    }
                }
                if try ownedCommand(cli) { try unlinkFile(cli) }
                try removeOldCommand(home)
            }
        }
        if !failures.isEmpty { throw AgentSetupError(failures: failures) }
    }

    private struct Conflict: Error {}

    private static func removeOldCommand(_ home: URL) throws {
        let url = home.appending(path: oldCommand)
        // Someone's own file of that name is not in the way of anything.
        do { if try ownedCommand(url) { try unlinkFile(url) } } catch is Conflict {}
    }

    private static func regularFile(_ url: URL) throws -> Bool {
        var info = stat()
        guard lstat(url.path, &info) == 0 else {
            if errno == ENOENT { return false }
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        guard info.st_mode & S_IFMT == S_IFREG else { throw Conflict() }
        return true
    }

    private static func readSkill(_ url: URL) throws -> Data? {
        let folder = url.deletingLastPathComponent()
        var info = stat()
        if lstat(folder.path, &info) == 0 && info.st_mode & S_IFMT != S_IFDIR { throw Conflict() }
        guard try regularFile(url) else { return nil }
        let data = try Data(contentsOf: url)
        guard data == currentSkill || earlierSkills.contains(
            SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()) else { throw Conflict() }
        return data
    }

    private static func unlinkFile(_ url: URL) throws {
        guard unlink(url.path) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }

    // Keep the receipt on the executable so both change together in the same rename.
    private static func ownedCommand(_ url: URL) throws -> Bool {
        guard try regularFile(url) else { return false }
        var stored = [UInt8](repeating: 0, count: SHA256.byteCount)
        let length = getxattr(url.path, receipt, &stored, stored.count, 0, XATTR_NOFOLLOW)
        guard length == stored.count, try stored == Array(SHA256.hash(data: Data(contentsOf: url))) else {
            throw Conflict()
        }
        return true
    }

    private static func installCommand(from source: URL, at url: URL) throws {
        let bytes = try Data(contentsOf: source)
        guard !bytes.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        let folder = url.deletingLastPathComponent()
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let temporary = folder.appending(path: ".see-\(UUID().uuidString)")
        try bytes.write(to: temporary, options: .withoutOverwriting)
        defer { _ = unlink(temporary.path) }
        let result = SHA256.hash(data: bytes).withUnsafeBytes {
            setxattr(temporary.path, receipt, $0.baseAddress, $0.count, 0, XATTR_NOFOLLOW)
        }
        guard result == 0, chmod(temporary.path, 0o755) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        let flags = try ownedCommand(url) ? UInt32(0) : UInt32(RENAME_EXCL)
        guard renamex_np(temporary.path, url.path, flags) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }
}
