import Foundation
import Testing
@testable import SwarmCore

func tempStore() -> SessionStore {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("swarm-test-\(UUID().uuidString)/sessions")
    return SessionStore(directory: dir)
}

func record(_ id: String, phase: Phase = .thinking, updated: Date = Date(), pid: Int32? = nil) -> SessionRecord {
    SessionRecord(agent: .claude, sessionID: id, project: "p", phase: phase, created: updated, since: updated,
                  updated: updated, agentPID: pid)
}

@Test func fileNameIsSanitised() {
    let store = tempStore()
    let url = store.fileURL(agent: .claude, sessionID: "../x y")
    #expect(url.lastPathComponent == "claude-.._x_y.json")
    #expect(url.deletingLastPathComponent().standardizedFileURL.path == store.directory.standardizedFileURL.path)
}

@Test func updateWritesAndRemoves() throws {
    let store = tempStore()
    try store.update(agent: .claude, sessionID: "s1") { _ in record("s1") }
    let file = store.fileURL(agent: .claude, sessionID: "s1")
    #expect(FileManager.default.fileExists(atPath: file.path))
    #expect(store.loadAll().map(\.sessionID) == ["s1"])
    try store.update(agent: .claude, sessionID: "s1") { _ in nil }
    #expect(!FileManager.default.fileExists(atPath: file.path))
    #expect(!FileManager.default.fileExists(atPath: file.path + ".lock"))
}

@Test func updatePassesPreviousRecord() throws {
    let store = tempStore()
    try store.update(agent: .claude, sessionID: "s1") { _ in record("s1", phase: .tool) }
    var seen: Phase?
    try store.update(agent: .claude, sessionID: "s1") { old in seen = old?.phase; return old }
    #expect(seen == .tool)
}

@Test func concurrentUpdatesAreNotLost() throws {
    let store = tempStore()
    try store.update(agent: .claude, sessionID: "s1") { _ in record("s1") }
    DispatchQueue.concurrentPerform(iterations: 50) { i in
        try? store.update(agent: .claude, sessionID: "s1") { old in
            var r = old!
            r.subagents = (r.subagents + ["a\(i)"]).sorted()
            return r
        }
    }
    #expect(store.loadAll().first?.subagents.count == 50)
}

@Test func loadAllSkipsCorruptFiles() throws {
    let store = tempStore()
    try store.update(agent: .claude, sessionID: "s1") { _ in record("s1") }
    try Data("not json".utf8).write(to: store.directory.appendingPathComponent("claude-bad.json"))
    #expect(store.loadAll().count == 1)
}

@Test func loadAllOnMissingFolderIsEmpty() { #expect(tempStore().loadAll().isEmpty) }

@Test func pruneRemovesDeadPids() throws {
    let store = tempStore()
    let now = Date()
    try store.update(agent: .claude, sessionID: "dead") { _ in record("dead", pid: 999_999) }
    try store.update(agent: .claude, sessionID: "alive") { _ in record("alive", pid: 42) }
    try store.update(agent: .claude, sessionID: "old") { _ in record("old", updated: now.addingTimeInterval(-7 * 3600)) }
    try store.update(agent: .claude, sessionID: "recent") { _ in record("recent", updated: now.addingTimeInterval(-5 * 3600)) }
    let removed = store.prune(isAlive: { $0 == 42 }, now: now)
    #expect(removed == 2)
    #expect(Set(store.loadAll().map(\.sessionID)) == ["alive", "recent"])
}
