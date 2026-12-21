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

    fileprivate var skill: String {
        let root = self == .codex ? ".agents" : configuration
        return "\(root)/skills/see-my-screen/SKILL.md"
    }
}

public struct AgentSetupError: LocalizedError {
    public let failures: [String]
    public var errorDescription: String? { failures.joined(separator: "\n") }
}

public enum AgentSetup {
    private static let lock = NSLock()
    private static var files: FileManager { FileManager.default }
    private static let command = ".local/bin/cysms"
    private static let receipt = "app.cysms.installed-sha256"

    // Match the entire released file before replacing or removing it, even if the marker survived an edit.
    public static let skill: String = """
    ---
    name: see-my-screen
    description: >-
      Read a screen recording when the user pastes "Here's my screen recording:" followed by a folder.
    ---
    Read README.md in the recording folder first. It lists the timestamped full-size images. Open the ones that resolve the user's words, including any correction. Use the images as evidence for the user's coding request.

    For a gap, run `~/.local/bin/cysms frame DIR SECONDS` and open the printed file. Add `--box X,Y,W,H` for exact small text. Add `--clean` when the pointer masks the text. Use `~/.local/bin/cysms motion DIR START..END --strip` for a brief glitch. Use `~/.local/bin/cysms grid DIR START..END` to find a timestamp. Read precise text from a full frame or crop.

    The movie may still be finalizing. Use the images already present, or retry the necessary extraction once when the movie appears. Keep the recording local.
    """
    private static let previousSkill = Data((skill.replacingOccurrences(of: "~/.local/bin/cysms", with: "cysms")
        + "\n<!-- cysms:see-my-screen v1 -->\n").utf8)
    private static let currentSkill = Data((skill + "\n<!-- cysms:see-my-screen v2 -->\n").utf8)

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
            return Set(Agent.allCases.filter {
                (try? readSkill(home.appending(path: $0.skill))) == currentSkill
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
        for agent in Agent.allCases where agents.contains(agent) {
            attempt(agent.skill) {
                let url = home.appending(path: agent.skill)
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
        if source == nil && failures.isEmpty {
            attempt(command) {
                for agent in Agent.allCases {
                    let skill = home.appending(path: agent.skill)
                    do {
                        if try readSkill(skill) != nil { return }
                    } catch is Conflict {
                        continue
                    }
                }
                if try ownedCommand(cli) { try unlinkFile(cli) }
            }
        }
        if !failures.isEmpty { throw AgentSetupError(failures: failures) }
    }

    private struct Conflict: Error {}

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
        guard data == currentSkill || data == previousSkill else { throw Conflict() }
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
        let temporary = folder.appending(path: ".cysms-\(UUID().uuidString)")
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
