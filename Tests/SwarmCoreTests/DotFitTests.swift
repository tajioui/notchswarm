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

@Test func overviewLimitKeepsTheMostUrgent() {
    var records: [SessionRecord] = []
    for i in 0..<5 {
        var r = SessionRecord(agent: .claude, sessionID: "s\(i)", project: "p\(i)", created: t0.addingTimeInterval(Double(i)),
                              since: t0, updated: t0)
        r.phase = i == 4 ? .needsYou : (i == 1 ? .tool : .idle)
        records.append(r)
    }
    let o = Overview(records: records, now: t0, limit: 3)
    #expect(o.sessions.map(\.sessionID) == ["s0", "s1", "s4"])
    #expect(o.overflow == 2 && o.all.count == 5)
}
