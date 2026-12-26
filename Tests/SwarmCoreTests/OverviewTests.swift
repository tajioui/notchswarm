import Foundation
import Testing
@testable import SwarmCore

func session(_ id: String, _ phase: Phase, since: Date = t0, created: Date = t0) -> SessionRecord {
    SessionRecord(agent: .claude, sessionID: id, project: id, phase: phase, created: created, since: since, updated: since)
}

@Test func doneDecaysAfter8s() {
    let s = session("a", .done, since: t0)
    #expect(displayPhase(s, now: t0.addingTimeInterval(7.9)) == .done)
    #expect(displayPhase(s, now: t0.addingTimeInterval(8.1)) == .idle)
    #expect(displayPhase(session("b", .failed), now: t0.addingTimeInterval(8.1)) == .idle)
    #expect(displayPhase(session("c", .needsYou), now: t0.addingTimeInterval(600)) == .needsYou)
}

@Test func invisibleWhenAllIdle() {
    #expect(!Overview(records: [session("a", .idle), session("b", .done)], now: t0.addingTimeInterval(9)).visible)
    let o = Overview(records: [session("a", .idle), session("b", .thinking)], now: t0)
    #expect(o.visible && o.sessions.map(\.sessionID) == ["b"] && o.all.count == 2)
}

@Test func countsAndTop() {
    let o = Overview(records: [session("a", .thinking), session("b", .tool), session("c", .needsYou), session("d", .done)], now: t0)
    #expect(o.working == 2 && o.needsYou == 1 && o.done == 1 && o.top == .needsYou)
}

@Test func sessionsSortedByCreated() {
    let o = Overview(records: [session("b", .thinking, created: t0.addingTimeInterval(5)), session("a", .thinking, created: t0)], now: t0)
    #expect(o.sessions.map(\.sessionID) == ["a", "b"])
}

@Test func oldestNeedsYouPicksEarliestSince() {
    let o = Overview(records: [session("late", .needsYou, since: t0.addingTimeInterval(5)),
                               session("early", .needsYou, since: t0), session("x", .thinking)], now: t0.addingTimeInterval(6))
    #expect(o.oldestNeedsYou()?.sessionID == "early")
    #expect(Overview(records: [session("x", .thinking)], now: t0).oldestNeedsYou() == nil)
}

@Test func overflowBeyondEight() {
    let records = (0..<11).map { session("s\($0)", .thinking, created: t0.addingTimeInterval(Double($0))) }
    let o = Overview(records: records, now: t0)
    #expect(o.sessions.count == 8 && o.overflow == 3)
}

@Test func needsYouNeverHiddenByOverflow() {
    var records = (0..<10).map { session("s\($0)", .thinking, created: t0.addingTimeInterval(Double($0))) }
    records.append(session("late", .needsYou, created: t0.addingTimeInterval(100)))
    let o = Overview(records: records, now: t0)
    #expect(o.sessions.contains { $0.sessionID == "late" })
    #expect(o.sessions.count == 8 && o.overflow == 3)
}
