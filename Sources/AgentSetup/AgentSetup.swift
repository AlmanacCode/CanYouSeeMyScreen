import Foundation

/// The coding agents the app can connect. The order is the order setup and Settings list them in.
public enum Agent: Int, CaseIterable, Sendable {
    case codex, claude, cursor, gemini, copilot, opencode, amp, windsurf
}

/// Gives an agent the recording skill and the `cysms` command.
public enum AgentSetup {
    /// Agents installed on this Mac.
    public static func present() -> Set<Agent> { [] }

    /// Agents that have the current skill and can run `cysms`.
    public static func connected() -> Set<Agent> { [] }

    /// Installs the `cysms` command from `cli` and the skill for each agent. Safe to repeat.
    public static func connect(_ agents: Set<Agent>, cli: URL) throws {
        throw CocoaError(.featureUnsupported)
    }

    /// Removes the skill from each agent.
    public static func disconnect(_ agents: Set<Agent>) throws {
        throw CocoaError(.featureUnsupported)
    }
}
