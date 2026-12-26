import Foundation
import Testing
@testable import SwarmCore

func view(_ records: SessionRecord..., at now: Date = t0) -> Overview { Overview(records: records, now: now) }

@Test func needsYouFiresOnceOnTransition() {
    let before = view(session("a", .thinking)), after = view(session("a", .needsYou))
    #expect(moments(from: before, to: after) == [Moment(kind: .needsYou, sessionKey: "claude-a", project: "a", text: "wants your answer")])
    #expect(moments(from: after, to: after).isEmpty)
}

@Test func needsYouTextNamesTheTool() {
    var r = session("a", .needsYou)
    r.tool = "Bash"
    #expect(moments(from: view(session("a", .tool)), to: view(r)).first?.text == "asks to use Bash")
    r.tool = "mcp__github__create_issue"
    #expect(moments(from: view(session("a", .tool)), to: view(r)).first?.text == "asks to use create_issue")
}

@Test func doneAndFailedFire() {
    #expect(moments(from: view(session("a", .thinking)), to: view(session("a", .done))).map(\.kind) == [.done])
    #expect(moments(from: view(session("a", .tool)), to: view(session("a", .failed))).map(\.kind) == [.failed])
}

@Test func newSessionThatNeedsYouFires() {
    #expect(moments(from: view(), to: view(session("a", .needsYou))).map(\.kind) == [.needsYou])
}

@Test func fadingToIdleIsNotAMoment() {
    let done = session("a", .done, since: t0)
    #expect(moments(from: view(done, at: t0.addingTimeInterval(7)), to: view(done, at: t0.addingTimeInterval(9))).isEmpty)
}

@Test func workingChangesAreNotMoments() {
    #expect(moments(from: view(session("a", .thinking)), to: view(session("a", .tool))).isEmpty)
    #expect(moments(from: view(session("a", .needsYou)), to: view(session("a", .thinking))).isEmpty)
}

@Test func isWaitingFollowsThePhase() {
    #expect(view(session("a", .needsYou)).isWaiting(key: "claude-a"))
    #expect(!view(session("a", .tool)).isWaiting(key: "claude-a"))
    #expect(!view().isWaiting(key: "claude-a"))
}
