import Foundation

/// Notification kinds that mean the agent is waiting on the person.
let needsYouNotifications: Set<String> = ["permission_prompt", "elicitation_dialog", "agent_needs_input"]

func needsYou(_ event: HookEvent) -> Bool {
    event.name == "PermissionRequest"
        || (event.name == "Notification" && needsYouNotifications.contains(event.notificationType ?? ""))
}

func projectName(_ cwd: String?) -> String {
    guard let cwd, !cwd.isEmpty else { return "?" }
    let name = URL(fileURLWithPath: cwd).lastPathComponent
    return name.isEmpty || name == "/" ? "?" : name
}

/// Applies one hook event to a session. Returns nil when the session should be removed.
public func reduce(_ record: SessionRecord?, _ event: HookEvent, now: Date) -> SessionRecord? {
    if event.name == "SessionEnd" { return nil }
    var r = record ?? SessionRecord(agent: event.agent, sessionID: event.sessionID, project: projectName(event.cwd),
                                    created: now, since: now, updated: now)
    r.updated = now
    if r.project == "?" { r.project = projectName(event.cwd) }
    // A subagent's events carry the subagent's transcript; the session keeps its own.
    if r.transcriptPath == nil, event.agentID == nil { r.transcriptPath = event.transcriptPath }

    func set(_ phase: Phase) {
        if r.phase != phase {
            r.phase = phase
            r.since = now
        }
    }

    // Events fired inside a subagent only move the orbit, except when they ask for the person.
    if let id = event.agentID, event.name != "SubagentStart", event.name != "SubagentStop" {
        // Antigravity has no SubagentStop: a subagent conversation's own Stop ends its orbit.
        if event.name == "Stop" {
            r.subagents.removeAll { $0 == id }
            r.subagentTypes[id] = nil
            return r
        }
        if !r.subagents.contains(id) { r.subagents = (r.subagents + [id]).sorted() }
        if let type = event.agentType { r.subagentTypes[id] = type }
        if needsYou(event) {
            set(.needsYou)
        } else if r.phase == .needsYou {
            set(.thinking)
        }
        return r
    }

    switch event.name {
    case "SessionStart":
        set(.idle)
        r.subagents = []
        r.subagentTypes = [:]
    case "UserPromptSubmit":
        set(.thinking)
        r.tool = nil
        r.failures = 0
    case "PreToolUse":
        set(.tool)
        r.tool = event.toolName
    case "PostToolUse" where !event.failed:
        set(.thinking)
        r.failures = 0
    case "PostToolUseFailure", "PostToolUse":
        r.failures += 1
        set(r.failures >= 3 ? .failed : .thinking)
    case "PermissionRequest", "Notification":
        if needsYou(event) { set(.needsYou) }
    case "SubagentStart":
        if let id = event.agentID, !r.subagents.contains(id) { r.subagents = (r.subagents + [id]).sorted() }
        if let id = event.agentID, let type = event.agentType { r.subagentTypes[id] = type }
        if r.phase == .idle { set(.thinking) }
    case "SubagentStop":
        r.subagents.removeAll { $0 == event.agentID }
        if let id = event.agentID { r.subagentTypes[id] = nil }
    case "Stop" where event.agent == .agy:
        switch event.stopReason {
        case "ERROR": set(.failed)
        case "USER_CANCELED": set(.idle)
        default:
            // Background work or subagents still running: not done yet.
            if event.fullyIdle == false { set(.thinking) } else { set(.done); r.subagents = []; r.subagentTypes = [:] }
        }
    case "PreInvocation":
        set(.thinking)
        r.tool = nil
    case "PostInvocation":
        if r.phase == .idle { set(.thinking) }
    case "Stop":
        set(.done)
        r.subagents = []
        r.subagentTypes = [:]
    case "StopFailure":
        set(.failed)
    case "Interrupt":
        set(.idle)
    case "PreCompact":
        set(.thinking)
        r.tool = "compacting"
    default:
        break
    }
    return r
}
