import Foundation
import Testing
@testable import SwarmCore

// A 14" MacBook Pro notch is about 185 pt wide; Swarm dots are 12 pt, orbits need 8 pt between dots.
@Test func eightDotsTightenToFitTheNotch() {
    let fit = fitDots(total: 8, width: 185, minGap: 8, maxGap: 12)
    #expect(fit.count == 8)
    #expect(abs(fit.gap - 61.0 / 7) < 0.001)
    #expect(8 * 12 + 7 * fit.gap + 28 <= 185)
}

@Test func fewDotsKeepFullSpacing() {
    #expect(fitDots(total: 3, width: 185, minGap: 8, maxGap: 12) == DotFit(count: 3, gap: 12))
}

@Test func tooManyFoldIntoPlusN() {
    let fit = fitDots(total: 12, width: 185, minGap: 8, maxGap: 12)
    #expect(fit.count == 7)
    #expect(abs(fit.gap - 8.5) < 0.001)
    #expect(7 * 12 + 6 * fit.gap + 22 + 28 <= 185)
}

@Test func narrowScreenShowsWhatFits() {
    #expect(fitDots(total: 8, width: 100, minGap: 8, maxGap: 12) == DotFit(count: 2, gap: 12))
    #expect(fitDots(total: 0, width: 185, minGap: 8, maxGap: 12).count == 0)
    #expect(fitDots(total: 1, width: 20, minGap: 8, maxGap: 12).count == 1)
}

func records(_ phases: [Phase]) -> [SessionRecord] {
    phases.enumerated().map { i, phase in
        var r = SessionRecord(agent: .claude, sessionID: "s\(i)", project: "p\(i)", created: t0.addingTimeInterval(Double(i)),
                              since: t0, updated: t0)
        r.phase = phase
        return r
    }
}

@Test func overviewLimitKeepsTheMostUrgent() {
    let o = Overview(records: records([.thinking, .tool, .idle, .thinking, .needsYou]), now: t0, limit: 3)
    #expect(o.sessions.map(\.sessionID) == ["s0", "s1", "s4"])
    #expect(o.overflow == 1 && o.all.count == 5)
}

@Test func idleSessionsLeaveTheRow() {
    let o = Overview(records: records([.idle, .tool, .idle, .needsYou, .idle]), now: t0)
    #expect(o.sessions.map(\.sessionID) == ["s1", "s3"])
    #expect(o.overflow == 0 && o.all.count == 5 && o.active == 2)
    // A finished session stays while it settles, then leaves with the idle ones.
    var done = records([.done])
    done[0].since = t0
    #expect(Overview(records: done, now: t0.addingTimeInterval(2)).sessions.count == 1)
    #expect(Overview(records: done, now: t0.addingTimeInterval(60)).sessions.isEmpty)
}
