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

    public init(agent: Agent, sessionID: String, name: String, cwd: String? = nil, toolName: String? = nil,
                notificationType: String? = nil, agentID: String? = nil) {
        self.agent = agent
        self.sessionID = sessionID
        self.name = name
        self.cwd = cwd
        self.toolName = toolName
        self.notificationType = notificationType
        self.agentID = agentID
    }

    /// Nil when the data isn't a JSON object or lacks `session_id` / `hook_event_name`.
    public static func decode(_ data: Data, agent: Agent) -> HookEvent? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        func text(_ key: String) -> String? {
            guard let value = object[key] as? String, !value.isEmpty else { return nil }
            return value
        }
        guard let sessionID = text("session_id"), let name = text("hook_event_name") else { return nil }
        return HookEvent(agent: agent, sessionID: sessionID, name: name, cwd: text("cwd"), toolName: text("tool_name"),
                         notificationType: text("notification_type"), agentID: text("agent_id"))
    }
}
