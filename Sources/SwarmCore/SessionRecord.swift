import Foundation

/// What a session is doing right now.
public enum Phase: String, Codable, Sendable, CaseIterable {
    case idle, thinking, tool, needsYou, done, failed
}

/// Everything Swarm stores about one agent session. Never holds prompt text, tool input or output.
public struct SessionRecord: Codable, Equatable, Sendable {
    public var agent: Agent
    public var sessionID: String
    /// Last path component of the session's working directory.
    public var project: String
    public var phase: Phase
    public var created: Date
    /// When `phase` last changed.
    public var since: Date
    /// When the last event arrived.
    public var updated: Date
    /// Last tool name only, never its input.
    public var tool: String?
    /// Ids of subagents currently running, sorted and unique.
    public var subagents: [String]
    /// Consecutive failed tool calls.
    public var failures: Int
    public var tty: String?
    /// Bundle id of the app the session runs in.
    public var app: String?
    public var agentPID: Int32?

    public init(agent: Agent, sessionID: String, project: String, phase: Phase = .idle, created: Date,
                since: Date, updated: Date, tool: String? = nil, subagents: [String] = [], failures: Int = 0,
                tty: String? = nil, app: String? = nil, agentPID: Int32? = nil) {
        self.agent = agent
        self.sessionID = sessionID
        self.project = project
        self.phase = phase
        self.created = created
        self.since = since
        self.updated = updated
        self.tool = tool
        self.subagents = subagents
        self.failures = failures
        self.tty = tty
        self.app = app
        self.agentPID = agentPID
    }
}
