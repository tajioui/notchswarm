import Foundation
import Testing
@testable import SwarmCore

@Test func stickyDoneStaysLitUntilSeen() {
    let s = session("a", .done, since: t0)
    // Stays done well past 8s when stickyDone is on.
    #expect(displayPhase(s, now: t0.addingTimeInterval(120), stickyDone: true) == .done)
    // Settles immediately once acknowledged after `since`.
    #expect(displayPhase(s, now: t0.addingTimeInterval(120), stickyDone: true, seenAt: t0.addingTimeInterval(10)) == .idle)
    // A newer completion after `seenAt` lights back up.
    let newer = session("a", .done, since: t0.addingTimeInterval(20))
    #expect(displayPhase(newer, now: t0.addingTimeInterval(120), stickyDone: true, seenAt: t0.addingTimeInterval(10)) == .done)
    // Safety expiry after 4h.
    #expect(displayPhase(s, now: t0.addingTimeInterval(stickyDoneExpiry + 1), stickyDone: true) == .idle)
}

@Test func jumpTargetPrioritizesNeedsYouThenFailedThenDone() {
    let working = session("w", .thinking, since: t0.addingTimeInterval(50))
    let doneOld = session("d1", .done, since: t0.addingTimeInterval(10))
    let doneNew = session("d2", .done, since: t0.addingTimeInterval(20))
    let failed = session("f", .failed, since: t0.addingTimeInterval(15))
    let needs = session("n", .needsYou, since: t0.addingTimeInterval(30))

    let now = t0.addingTimeInterval(60)
    #expect(Overview(records: [working, doneOld, doneNew, failed, needs], now: now, stickyDone: true).jumpTarget()?.sessionID == "n")
    #expect(Overview(records: [working, doneOld, doneNew, failed], now: now, stickyDone: true).jumpTarget()?.sessionID == "f")
    #expect(Overview(records: [working, doneOld, doneNew], now: now, stickyDone: true).jumpTarget()?.sessionID == "d1")
    #expect(Overview(records: [working], now: now, stickyDone: true).jumpTarget()?.sessionID == "w")
}

@Test func supersededAgySessionsArePrunedByPid() throws {
    let store = tempStore()
    let now = Date()
    let older = SessionRecord(agent: .agy, sessionID: "old-conv", project: "p", phase: .done,
                              created: now.addingTimeInterval(-600), since: now.addingTimeInterval(-500),
                              updated: now.addingTimeInterval(-500), tty: "/dev/ttys005", agentPID: 42)
    let newer = SessionRecord(agent: .agy, sessionID: "new-conv", project: "p", phase: .tool,
                              created: now.addingTimeInterval(-10), since: now.addingTimeInterval(-5),
                              updated: now, tty: "/dev/ttys005", agentPID: 42)
    try store.update(agent: .agy, sessionID: "old-conv") { _ in older }
    try store.update(agent: .agy, sessionID: "new-conv") { _ in newer }

    let removed = store.prune(isAlive: { $0 == 42 }, now: now)
    #expect(removed == 1)
    #expect(store.loadAll().map(\.sessionID) == ["new-conv"])
}

@Test func contextExtractsClaudePromptReplyTitleAndBranch() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("ctx-claude-\(UUID().uuidString).jsonl")
    defer { try? FileManager.default.removeItem(at: url) }
    let lines = [
        #"{"type":"ai-title","aiTitle":"Fix CPU burn in overlay"}"#,
        #"{"type":"user","gitBranch":"main","message":{"role":"user","content":"<system-reminder>ignore me</system-reminder>"}}"#,
        #"{"type":"user","gitBranch":"feat/perf","message":{"role":"user","content":"Make the notch app stop burning 23% CPU"}}"#,
        #"{"type":"assistant","message":{"role":"assistant","content":[{"type":"text","text":"Switched dots to 15fps Canvas; CPU dropped to ~1%."}]}}"#
    ].joined(separator: "\n") + "\n"
    try Data(lines.utf8).write(to: url)

    let ctx = try #require(SessionContext.read(path: url.path, agent: .claude))
    #expect(ctx.title == "Fix CPU burn in overlay")
    #expect(ctx.branch == "feat/perf")
    #expect(ctx.prompt == "Make the notch app stop burning 23% CPU")
    #expect(ctx.reply == "Switched dots to 15fps Canvas; CPU dropped to ~1%.")
    #expect(ctx.line(for: .thinking) == ctx.prompt)
    #expect(ctx.line(for: .done) == ctx.reply)
}

@Test func contextExtractsAgyUserRequest() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("ctx-agy-\(UUID().uuidString).jsonl")
    defer { try? FileManager.default.removeItem(at: url) }
    let lines = [
        #"{"type":"USER_INPUT","content":"<USER_REQUEST>\ncheck notch-agent-light-app\n</USER_REQUEST>\n<ADDITIONAL_METADATA>x</ADDITIONAL_METADATA>"}"#,
        #"{"type":"PLANNER_RESPONSE","response":"Found 23% CPU burn and missing sticky done state."}"#
    ].joined(separator: "\n") + "\n"
    try Data(lines.utf8).write(to: url)

    let ctx = try #require(SessionContext.read(path: url.path, agent: .agy))
    #expect(ctx.prompt == "check notch-agent-light-app")
    #expect(ctx.reply == "Found 23% CPU burn and missing sticky done state.")
}

@Test func contextExtractsCodexPromptAndReply() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("ctx-codex-\(UUID().uuidString).jsonl")
    defer { try? FileManager.default.removeItem(at: url) }
    let lines = [
        #"{"type":"event_msg","payload":{"type":"user_message","message":"Refactor auth middleware"}}"#,
        #"{"type":"event_msg","payload":{"type":"task_complete","last_agent_message":"Refactored auth middleware and added 6 tests."}}"#
    ].joined(separator: "\n") + "\n"
    try Data(lines.utf8).write(to: url)

    let ctx = try #require(SessionContext.read(path: url.path, agent: .codex))
    #expect(ctx.prompt == "Refactor auth middleware")
    #expect(ctx.reply == "Refactored auth middleware and added 6 tests.")
}
