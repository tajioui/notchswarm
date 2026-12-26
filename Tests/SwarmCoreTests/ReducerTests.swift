import Foundation
import Testing
@testable import SwarmCore

func fixture(_ name: String) -> Data {
    let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures")!
    return try! Data(contentsOf: url)
}

let t0 = Date(timeIntervalSince1970: 1_800_000_000)

func ev(_ name: String, tool: String? = nil, agentID: String? = nil, notification: String? = nil,
        cwd: String? = "/Users/someone/code/webapp", agent: Agent = .claude) -> HookEvent {
    HookEvent(agent: agent, sessionID: "s1", name: name, cwd: cwd, toolName: tool,
              notificationType: notification, agentID: agentID)
}

/// Runs events in order, one second apart, starting from no record.
func run(_ events: [HookEvent], from start: SessionRecord? = nil) -> SessionRecord? {
    var r = start
    for (i, e) in events.enumerated() { r = reduce(r, e, now: t0.addingTimeInterval(Double(i))) }
    return r
}

// MARK: decoding

@Test func decodeKeepsOnlyWhitelistedFields() {
    let e = HookEvent.decode(fixture("claude-UserPromptSubmit"), agent: .claude)!
    #expect(e.sessionID == "s1" && e.name == "UserPromptSubmit")
    #expect(e.cwd == "/Users/someone/code/webapp")
    #expect(e.toolName == nil && e.agentID == nil && e.notificationType == nil)
    #expect(!String(describing: e).contains("secret"))
}

@Test func decodeReadsSubagentToolEvent() {
    let e = HookEvent.decode(fixture("claude-PreToolUse-subagent"), agent: .claude)!
    #expect(e.toolName == "Bash" && e.agentID == "a433")
    #expect(!String(describing: e).contains("secret"))
}

@Test func decodeReadsNotificationType() {
    #expect(HookEvent.decode(fixture("claude-Notification"), agent: .claude)?.notificationType == "permission_prompt")
}

@Test func decodeCodexEvent() {
    let e = HookEvent.decode(fixture("codex-PreToolUse"), agent: .codex)!
    #expect(e.agent == .codex && e.sessionID == "c9" && e.toolName == "Bash")
}

@Test func decodeRejectsMissingSessionID() {
    #expect(HookEvent.decode(Data("{\"hook_event_name\":\"Stop\"}".utf8), agent: .claude) == nil)
}

@Test func decodeRejectsGarbage() {
    #expect(HookEvent.decode(Data("not json".utf8), agent: .claude) == nil)
    #expect(HookEvent.decode(Data("[1,2]".utf8), agent: .claude) == nil)
    #expect(HookEvent.decode(Data(), agent: .claude) == nil)
}

// MARK: states table

@Test func sessionStartCreatesIdleRecord() {
    let r = run([ev("SessionStart")])!
    #expect(r.phase == .idle && r.project == "webapp" && r.agent == .claude && r.sessionID == "s1")
    #expect(r.created == t0 && r.since == t0)
}

@Test func promptMeansThinking() { #expect(run([ev("SessionStart"), ev("UserPromptSubmit")])?.phase == .thinking) }

@Test func preToolMeansTool() {
    let r = run([ev("UserPromptSubmit"), ev("PreToolUse", tool: "Bash")])!
    #expect(r.phase == .tool && r.tool == "Bash")
}

@Test func postToolMeansThinking() {
    #expect(run([ev("PreToolUse", tool: "Bash"), ev("PostToolUse", tool: "Bash")])?.phase == .thinking)
}

@Test func permissionRequestNeedsYou() {
    #expect(run([ev("PreToolUse", tool: "Bash"), ev("PermissionRequest", tool: "Bash")])?.phase == .needsYou)
}

@Test func needsYouNotifications() {
    for type in ["permission_prompt", "elicitation_dialog", "agent_needs_input"] {
        #expect(run([ev("UserPromptSubmit"), ev("Notification", notification: type)])?.phase == .needsYou)
    }
}

@Test func otherNotificationsChangeNothing() {
    #expect(run([ev("UserPromptSubmit"), ev("Notification", notification: "idle_prompt")])?.phase == .thinking)
}

@Test func subagentStartAndStopMoveTheOrbit() {
    let started = run([ev("UserPromptSubmit"), ev("SubagentStart", agentID: "b"), ev("SubagentStart", agentID: "a")])!
    #expect(started.subagents == ["a", "b"])
    let stopped = run([ev("SubagentStop", agentID: "b")], from: started)!
    #expect(stopped.subagents == ["a"])
}

@Test func subagentStartWakesIdleSession() {
    #expect(run([ev("SessionStart"), ev("SubagentStart", agentID: "a")])?.phase == .thinking)
}

@Test func stopMeansDone() { #expect(run([ev("UserPromptSubmit"), ev("Stop")])?.phase == .done) }

@Test func stopClearsOrbit() {
    let r = run([ev("UserPromptSubmit"), ev("SubagentStart", agentID: "a"), ev("Stop")])!
    #expect(r.phase == .done && r.subagents.isEmpty)
}

@Test func stopFailureMeansFailed() { #expect(run([ev("UserPromptSubmit"), ev("StopFailure")])?.phase == .failed) }

@Test func interruptMeansIdle() { #expect(run([ev("UserPromptSubmit"), ev("Interrupt")])?.phase == .idle) }

@Test func preCompactMeansCompacting() {
    let r = run([ev("UserPromptSubmit"), ev("PreCompact")])!
    #expect(r.phase == .thinking && r.tool == "compacting")
}

@Test func sessionEndRemoves() { #expect(run([ev("UserPromptSubmit"), ev("SessionEnd")]) == nil) }

// MARK: rules

@Test func phaseSinceOnlyMovesOnChange() {
    let r = run([ev("UserPromptSubmit"), ev("PreToolUse", tool: "Read"), ev("PreToolUse", tool: "Edit")])!
    #expect(r.phase == .tool && r.tool == "Edit")
    #expect(r.since == t0.addingTimeInterval(1))
    #expect(r.updated == t0.addingTimeInterval(2))
}

@Test func threeFailuresMeanFailed() {
    let f = ev("PostToolUseFailure", tool: "Bash")
    let two = run([ev("UserPromptSubmit"), f, f])!
    #expect(two.phase == .thinking && two.failures == 2)
    #expect(run([f], from: two)?.phase == .failed)
    #expect(run([ev("PostToolUse", tool: "Bash")], from: two)?.failures == 0)
}

@Test func subagentToolEventsOnlyTouchOrbit() {
    let r = run([ev("UserPromptSubmit"), ev("PreToolUse", tool: "Bash", agentID: "a1")])!
    #expect(r.phase == .thinking && r.subagents == ["a1"] && r.tool == nil)
}

@Test func subagentPermissionStillNeedsYou() {
    #expect(run([ev("UserPromptSubmit"), ev("PermissionRequest", tool: "Bash", agentID: "a1")])?.phase == .needsYou)
}

@Test func subagentToolClearsNeedsYou() {
    let r = run([ev("UserPromptSubmit"), ev("PermissionRequest", tool: "Bash", agentID: "a1"),
                 ev("PostToolUse", tool: "Bash", agentID: "a1")])!
    #expect(r.phase == .thinking)
}

@Test func needsYouClearedByNextTool() {
    let r = run([ev("PermissionRequest", tool: "Bash"), ev("PreToolUse", tool: "Bash")])!
    #expect(r.phase == .tool)
}

@Test func unknownEventCreatesIdleRecord() {
    let r = run([ev("Foo", cwd: "/a/b/tour")])!
    #expect(r.phase == .idle && r.project == "tour")
}

@Test func missingCwdGivesQuestionMark() { #expect(run([ev("SessionStart", cwd: nil)])?.project == "?") }

@Test func recordRoundTripsThroughJSON() throws {
    var r = run([ev("UserPromptSubmit"), ev("SubagentStart", agentID: "a")])!
    r.tty = "/dev/ttys004"; r.app = "com.mitchellh.ghostty"; r.agentPID = 42
    let data = try JSONEncoder().encode(r)
    #expect(try JSONDecoder().decode(SessionRecord.self, from: data) == r)
}
