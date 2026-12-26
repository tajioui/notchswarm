import Foundation

/// The few fields Swarm reads from a hook payload. Everything else in the payload is ignored.
public struct HookEvent: Equatable, Sendable {
    public var agent: Agent
    public var sessionID: String
    public var name: String
    public var cwd: String?
    public var toolName: String?
    public var notificationType: String?
    public var agentID: String?
    /// Subagent type (Claude Code: Explore, Plan, general-purpose or a custom agent's name).
    public var agentType: String?
    /// The tool call failed (Antigravity's PostToolUse carries a non-empty `error`).
    public var failed: Bool
    /// Antigravity's Stop: `terminationReason` and `fullyIdle`.
    public var stopReason: String?
    public var fullyIdle: Bool?
    /// Where the agent writes its transcript; the app reads token counts from it, never text.
    public var transcriptPath: String?

    public init(agent: Agent, sessionID: String, name: String, cwd: String? = nil, toolName: String? = nil,
                notificationType: String? = nil, agentID: String? = nil, agentType: String? = nil, failed: Bool = false,
                stopReason: String? = nil, fullyIdle: Bool? = nil, transcriptPath: String? = nil) {
        self.agent = agent
        self.sessionID = sessionID
        self.name = name
        self.cwd = cwd
        self.toolName = toolName
        self.notificationType = notificationType
        self.agentID = agentID
        self.agentType = agentType
        self.failed = failed
        self.stopReason = stopReason
        self.fullyIdle = fullyIdle
        self.transcriptPath = transcriptPath
    }

    /// Nil when the data isn't a JSON object or lacks `session_id` / `hook_event_name`.
    public static func decode(_ data: Data, agent: Agent) -> HookEvent? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        func text(_ key: String) -> String? {
            guard let value = object[key] as? String, !value.isEmpty else { return nil }
            return value
        }
        if agent == .agy { return decodeAntigravity(object, text) }
        guard let sessionID = text("session_id"), let name = text("hook_event_name") else { return nil }
        return HookEvent(agent: agent, sessionID: sessionID, name: name, cwd: text("cwd"), toolName: text("tool_name"),
                         notificationType: text("notification_type"), agentID: text("agent_id"),
                         agentType: text("agent_type"), transcriptPath: text("transcript_path"))
    }

    /// Antigravity uses camelCase and conversations: a subagent is a conversation whose root differs.
    static func decodeAntigravity(_ object: [String: Any], _ text: (String) -> String?) -> HookEvent? {
        guard let conversation = text("conversationId"), let name = text("hookEventName") else { return nil }
        let root = text("rootConversationId") ?? conversation
        let cwd = text("cwd") ?? (object["workspacePaths"] as? [String])?.first { !$0.isEmpty }
        let tool = ((object["toolCall"] as? [String: Any])?["name"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        return HookEvent(agent: .agy, sessionID: root, name: name, cwd: cwd, toolName: tool,
                         agentID: conversation == root ? nil : conversation,
                         failed: name == "PostToolUse" && text("error") != nil,
                         stopReason: text("terminationReason"), fullyIdle: object["fullyIdle"] as? Bool,
                         transcriptPath: text("transcriptPath"))
    }
}
