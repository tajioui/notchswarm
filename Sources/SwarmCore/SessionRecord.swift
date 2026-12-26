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
    /// Type of each running subagent, when the agent reports one.
    public var subagentTypes: [String: String]
    /// Consecutive failed tool calls.
    public var failures: Int
    public var tty: String?
    /// Bundle id of the app the session runs in.
    public var app: String?
    public var agentPID: Int32?
    /// The session's own transcript (from the hook payload), for token counts.
    public var transcriptPath: String?

    public init(agent: Agent, sessionID: String, project: String, phase: Phase = .idle, created: Date,
                since: Date, updated: Date, tool: String? = nil, subagents: [String] = [],
                subagentTypes: [String: String] = [:], failures: Int = 0,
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
        self.subagentTypes = subagentTypes
        self.failures = failures
        self.tty = tty
        self.app = app
        self.agentPID = agentPID
    }
}

extension SessionRecord {
    /// Files written by older versions lack the newer fields; those default instead of failing.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        agent = try c.decode(Agent.self, forKey: .agent)
        sessionID = try c.decode(String.self, forKey: .sessionID)
        project = try c.decode(String.self, forKey: .project)
        phase = try c.decode(Phase.self, forKey: .phase)
        created = try c.decode(Date.self, forKey: .created)
        since = try c.decode(Date.self, forKey: .since)
        updated = try c.decode(Date.self, forKey: .updated)
        tool = try c.decodeIfPresent(String.self, forKey: .tool)
        subagents = try c.decodeIfPresent([String].self, forKey: .subagents) ?? []
        subagentTypes = try c.decodeIfPresent([String: String].self, forKey: .subagentTypes) ?? [:]
        failures = try c.decodeIfPresent(Int.self, forKey: .failures) ?? 0
        tty = try c.decodeIfPresent(String.self, forKey: .tty)
        app = try c.decodeIfPresent(String.self, forKey: .app)
        agentPID = try c.decodeIfPresent(Int32.self, forKey: .agentPID)
        transcriptPath = try c.decodeIfPresent(String.self, forKey: .transcriptPath)
    }
}
