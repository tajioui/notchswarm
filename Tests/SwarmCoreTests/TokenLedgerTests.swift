import Foundation
import Testing
@testable import SwarmCore

/// t0 is exactly on a minute boundary; `now` sits 50 s into that minute.
let now = t0.addingTimeInterval(50)

func tok(_ secondsAgo: Double, project: String = "webapp", layer: String = "lead", model: String = "m1",
         session: String = "claude-s1", input: Int = 10, output: Int = 1, read: Int = 100, write: Int = 0) -> TokenEntry {
    TokenEntry(time: now.addingTimeInterval(-secondsAgo), sessionKey: session, project: project, layer: layer, model: model,
               input: input, output: output, cacheRead: read, cacheWrite: write)
}

@Test func ledgerBucketsByMinute() {
    var l = TokenLedger()
    l.add([tok(10), tok(20), tok(65)])
    #expect(l.bucketCount == 2)
    #expect(l.total(window: 3600, measure: .fresh, now: now) == 33)
}

@Test func ledgerWindowExcludesOld() {
    var l = TokenLedger()
    l.add([tok(30), tok(3500), tok(3700)])
    #expect(l.total(window: 3600, measure: .fresh, now: now) == 22)
    #expect(l.total(window: 86400, measure: .fresh, now: now) == 33)
}

@Test func ledgerMeasureFreshVsAll() {
    var l = TokenLedger()
    l.add([tok(5, input: 10, output: 2, read: 300, write: 40)])
    #expect(l.total(window: 3600, measure: .fresh, now: now) == 12)
    #expect(l.total(window: 3600, measure: .all, now: now) == 352)
}

@Test func ledgerPerMinuteSeries() {
    var l = TokenLedger()
    l.add([tok(30), tok(185, input: 5, output: 0), tok(900)])
    let s = l.perMinute(window: 600, measure: .fresh, now: now)
    #expect(s.count == 10 && s[9] == 11 && s[6] == 5 && s.reduce(0, +) == 16)
}

@Test func ledgerPerSessionSeries() {
    var l = TokenLedger()
    l.add([tok(30), tok(30, session: "codex-s2", input: 50)])
    #expect(l.perMinute(window: 600, measure: .fresh, now: now, sessionKey: "codex-s2").last == 51)
    #expect(l.perMinute(window: 600, measure: .fresh, now: now, sessionKey: "claude-s1").last == 11)
}

@Test func ledgerTreeNestsAndSorts() {
    var l = TokenLedger()
    l.add([tok(5, project: "a", layer: "lead", model: "opus", input: 100, output: 0),
           tok(5, project: "a", layer: "Explore", model: "haiku", input: 30, output: 0),
           tok(5, project: "b", layer: "codex", model: "gpt", input: 50, output: 0),
           tok(5, project: "c", layer: "lead", model: "opus", input: 0, output: 0, read: 999)])
    let root = l.tree(window: 3600, measure: .fresh, now: now)
    #expect(root.value == 180 && root.children.map(\.name) == ["a", "b"])
    #expect(root.children[0].children.map(\.name) == ["lead", "Explore"])
    #expect(root.children[0].children[1].children == [FlowNode(name: "haiku", value: 30, children: [])])
}

@Test func ledgerTreeFoldsIntoOther() {
    var l = TokenLedger()
    l.add((1...7).map { tok(5, project: "p\($0)", layer: "L\($0 % 6)", input: $0 * 10, output: 0) })
    let root = l.tree(window: 3600, measure: .fresh, now: now)
    #expect(root.children.map(\.name) == ["p7", "p6", "p5", "p4", "other"])
    #expect(root.children[4].value == 60 && root.value == 280)
    #expect(root.children[4].children.map(\.name) == ["L3", "L2", "L1"])

    var m = TokenLedger()
    m.add((1...6).map { tok(5, layer: "L\($0)", model: "m\($0)", input: $0, output: 0) })
    let layers = m.tree(window: 3600, measure: .fresh, now: now).children[0].children
    #expect(layers.map(\.name) == ["L6", "L5", "L4", "other"] && layers[3].value == 6)
    #expect(layers[3].children.map(\.name) == ["m3", "m2", "m1"])

    var n = TokenLedger()
    n.add((1...4).map { tok(5, model: "m\($0)", input: $0, output: 0) })
    #expect(n.tree(window: 3600, measure: .fresh, now: now).children[0].children[0].children.map(\.name) == ["m4", "m3", "other"])
}

@Test func ledgerPrunesAfter24h() {
    var l = TokenLedger()
    l.add([tok(60), tok(86400 + 120)])
    l.prune(now: now)
    #expect(l.bucketCount == 1)
}

@Test func ledgerRoundTripsAndCorruptLoadsEmpty() throws {
    let dir = tempFolder()
    let file = dir.appendingPathComponent("tokens.json")
    var l = TokenLedger()
    l.add([tok(5), tok(70, layer: "Plan")])
    try l.save(to: file)
    #expect(TokenLedger.load(from: file) == l)
    try Data("{nope".utf8).write(to: file)
    #expect(TokenLedger.load(from: file).bucketCount == 0)
    #expect(TokenLedger.load(from: dir.appendingPathComponent("missing.json")).bucketCount == 0)
}
