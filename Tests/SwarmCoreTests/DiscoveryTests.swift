import Foundation
import Testing
@testable import SwarmCore

func proc(_ pid: Int32, _ agent: Agent = .claude, tty: String? = "/dev/ttys004", cwd: String? = "/Users/someone/code/webapp",
          nested: Bool = false, started: Double = -3600) -> AgentProcess {
    AgentProcess(pid: pid, agent: agent, tty: tty, cwd: cwd, started: t0.addingTimeInterval(started),
                 appPath: "/Applications/Ghostty.app", underAnotherAgent: nested)
}

@Test func discoveredSkipsKnownHeadlessAndNested() {
    var known = SessionRecord(agent: .claude, sessionID: "real", project: "web", created: t0, since: t0, updated: t0)
    known.agentPID = 12
    let found = discoveredRecords([proc(10), proc(11, tty: nil), proc(12), proc(13, nested: true)], known: [known], firstSeen: [:], now: t0)
    #expect(found.map(\.agentPID) == [10])
}

@Test func discoveredRecordFields() throws {
    let found = discoveredRecords([proc(10, .codex, started: -7200), proc(20, .agy, cwd: nil)], known: [],
                                  firstSeen: [10: t0.addingTimeInterval(-30)], now: t0)
    let r = try #require(found.first)
    #expect(r.agent == .codex && r.sessionID == "pid-10" && r.project == "webapp" && r.phase == .idle)
    #expect(r.tty == "/dev/ttys004" && r.agentPID == 10 && r.created == t0.addingTimeInterval(-7200))
    #expect(r.since == t0.addingTimeInterval(-30) && r.isDiscovered)
    #expect(found[1].project == "?" && found[1].since == t0 && found[1].agent == .agy)
}

@Test func scanFindsRunningAgent() throws {
    let dir = tempFolder()
    let fake = dir.appendingPathComponent("claude")
    // A copy of swarm-hook named "claude": it waits on stdin, so it stays alive while the pipe is open.
    // (macOS kills copies of system binaries such as /bin/sleep.)
    try FileManager.default.copyItem(at: productsDirectory.appendingPathComponent("swarm-hook"), to: fake)
    let p = Process()
    p.executableURL = fake
    p.environment = ["SWARM_STATE_DIR": dir.appendingPathComponent("state").path]
    let stdin = Pipe()
    p.standardInput = stdin
    p.currentDirectoryURL = dir
    try p.run()
    defer { p.terminate() }
    usleep(200_000)
    let found = try #require(ProcessScan.agents().first { $0.pid == p.processIdentifier })
    // Nested exactly when this test run itself sits under an agent (e.g. run from a Claude Code session).
    let underAgent = ProcessTree.chain(from: getpid()).contains { ProcessScan.agent(forExecutable: ($0.path as NSString).lastPathComponent) != nil }
    #expect(found.agent == .claude && found.tty == nil && found.underAnotherAgent == underAgent)
    #expect(found.cwd.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path } == dir.resolvingSymlinksInPath().path)
    #expect(abs(found.started.timeIntervalSinceNow) < 5)
}

@Test func scanFindsAgentWhoseBinaryWasReplaced() throws {
    let dir = tempFolder()
    let fake = dir.appendingPathComponent("codex")
    try FileManager.default.copyItem(at: productsDirectory.appendingPathComponent("swarm-hook"), to: fake)
    let p = Process()
    p.executableURL = fake
    p.environment = ["SWARM_STATE_DIR": dir.appendingPathComponent("state").path]
    let stdin = Pipe()
    p.standardInput = stdin
    try p.run()
    defer { p.terminate() }
    usleep(200_000)
    // An update replaced the binary while the session runs: the kernel can no longer give its path.
    try FileManager.default.removeItem(at: fake)
    let found = try #require(ProcessScan.agents().first { $0.pid == p.processIdentifier })
    #expect(found.agent == .codex)
    #expect(ProcessTree.chain(from: p.processIdentifier).first?.path.hasSuffix("codex") == true)
}
