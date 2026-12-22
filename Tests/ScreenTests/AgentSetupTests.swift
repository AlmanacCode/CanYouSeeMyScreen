import Foundation
import Testing

@testable import AgentSetup

private func withHome(_ test: (URL, URL, URL) throws -> Void) throws {
    let home = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: home, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: home) }
    let source = home.appending(path: "helper")
    try Data("first".utf8).write(to: source)
    try test(home, source, home.appending(path: ".local/bin/cysms"))
}

@Test func agentInstallAndUpgrade() throws {
    try withHome { home, source, cli in
        let all = Set(Agent.allCases)
        #expect(AgentSetup.present(home: home).isEmpty)
        try AgentSetup.connect(all, cli: source, home: home)
        #expect(AgentSetup.connected(home: home) == all)
        let url = home.appending(path: ".agents/skills/see-my-screen/SKILL.md")
        let current = try Data(contentsOf: url)
        #expect(String(decoding: current, as: UTF8.self) == AgentSetup.skill + "\n<!-- cysms:see-my-screen v7 -->\n")
        #expect(AgentSetup.skill.contains("~/.local/bin/cysms REC show 12.5"))
        let previous = AgentSetup.sixthSkill + "\n<!-- cysms:see-my-screen v6 -->\n"
        try Data(previous.utf8).write(to: url)
        try AgentSetup.connect([.codex], cli: source, home: home)
        #expect(try Data(contentsOf: url) == current)
        let old = AgentSetup.legacySkill + "\n<!-- cysms:see-my-screen v2 -->\n"
        try Data(old.utf8).write(to: url)
        #expect(AgentSetup.connected(home: home) == all.subtracting([.codex]))
        try Data("second".utf8).write(to: source)
        #expect(try Data(contentsOf: cli) == Data("first".utf8))
        try AgentSetup.connect(all, cli: source, home: home)
        #expect(try Data(contentsOf: cli) == Data("second".utf8))
        #expect(try Data(contentsOf: url) == current)
        #expect(try FileManager.default.attributesOfItem(atPath: cli.path)[.posixPermissions] as? Int == 0o755)
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: cli.path)
        #expect(AgentSetup.connected(home: home).isEmpty)
        try AgentSetup.connect(all, cli: source, home: home)
        try AgentSetup.disconnect(all.subtracting([.codex]), home: home)
        #expect(AgentSetup.connected(home: home) == [.codex])
        try AgentSetup.disconnect([.codex], home: home)
        #expect(!FileManager.default.fileExists(atPath: cli.path))
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }
}

@Test func agentEditsSurvivePartialFailure() throws {
    try withHome { home, source, cli in
        let agents: Set<Agent> = [.claude, .cursor, .gemini]
        try AgentSetup.connect(agents, cli: source, home: home)
        let skill = home.appending(path: ".claude/skills/see-my-screen/SKILL.md")
        let edited = try Data(contentsOf: skill) + Data("my notes".utf8)
        try edited.write(to: skill)
        let other = home.appending(path: ".cursor/skills/see-my-screen/SKILL.md")
        try Data("personal".utf8).write(to: other)
        let sibling = home.appending(path: ".gemini/skills/see-my-screen/notes")
        try edited.write(to: sibling)
        do {
            try AgentSetup.disconnect(agents, home: home)
            Issue.record("Expected two conflicts")
        } catch let failure as AgentSetupError {
            #expect(failure.failures.count == 2)
        }
        #expect(!FileManager.default.fileExists(atPath: sibling.deletingLastPathComponent().appending(path: "SKILL.md").path))
        #expect(try Data(contentsOf: sibling) == edited)
        #expect(FileManager.default.isExecutableFile(atPath: cli.path))
        #expect(throws: AgentSetupError.self) {
            try AgentSetup.connect(agents, cli: source, home: home)
        }
        #expect(AgentSetup.connected(home: home) == [.gemini])
        #expect(try Data(contentsOf: skill) == edited)
        #expect(try Data(contentsOf: other) == Data("personal".utf8))
    }
}

@Test func replacedCommandSurvivesDisconnect() throws {
    try withHome { home, source, cli in
        try AgentSetup.connect([.amp], cli: source, home: home)
        let replacement = Data("my command".utf8)
        try replacement.write(to: cli)
        #expect(AgentSetup.connected(home: home).isEmpty)
        #expect(throws: AgentSetupError.self) {
            try AgentSetup.disconnect([.amp], home: home)
        }
        #expect(try Data(contentsOf: cli) == replacement)
    }
}

@Test func geminiInstallsBothClientsAndPreservesEdits() throws {
    try withHome { home, source, _ in
        let root = home.appending(path: ".gemini/antigravity-cli")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        #expect(AgentSetup.present(home: home) == [.gemini])
        let cli = root.appending(path: "skills/see-my-screen/SKILL.md")
        let shared = home.appending(path: ".gemini/skills/see-my-screen/SKILL.md")
        try AgentSetup.connect([.gemini], cli: source, home: home)
        #expect(try Data(contentsOf: cli) == Data(contentsOf: shared))
        #expect(AgentSetup.connected(home: home) == [.gemini])
        try Data("edited".utf8).write(to: cli)
        #expect(AgentSetup.connected(home: home).isEmpty)
        #expect(throws: AgentSetupError.self) { try AgentSetup.disconnect([.gemini], home: home) }
        #expect(try Data(contentsOf: cli) == Data("edited".utf8))
        #expect(!FileManager.default.fileExists(atPath: shared.path))
    }
}
