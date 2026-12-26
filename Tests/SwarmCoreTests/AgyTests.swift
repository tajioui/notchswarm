import Foundation
import Testing
@testable import SwarmCore

func agyEvent(_ name: String, conversation: String = "c1", root: String = "c1", tool: String? = nil,
              error: String = "", reason: String? = nil, fullyIdle: Bool? = nil) -> HookEvent {
    var o: [String: Any] = ["conversationId": conversation, "rootConversationId": root, "hookEventName": name,
                            "cwd": "/Users/someone/code/webapp", "error": error]
    if let tool { o["toolCall"] = ["id": "t", "name": tool, "args": [:]] }
    if let reason { o["terminationReason"] = reason }
    if let fullyIdle { o["fullyIdle"] = fullyIdle }
    return HookEvent.decode(try! JSONSerialization.data(withJSONObject: o), agent: .agy)!
}

func runAgy(_ names: [HookEvent], from start: SessionRecord? = nil) -> SessionRecord? {
    var r = start
    for (i, e) in names.enumerated() { r = reduce(r, e, now: t0.addingTimeInterval(Double(i))) }
    return r
}

@Test func decodeAgyEvent() throws {
    let e = try #require(HookEvent.decode(fixture("agy-PreToolUse"), agent: .agy))
    #expect(e.agent == .agy && e.sessionID == "c1" && e.name == "PreToolUse")
    #expect(e.toolName == "run_command" && e.cwd == "/Users/someone/code/webapp" && e.agentID == nil)
    #expect(Agent.agy.label == "Antigravity")
}

@Test func agyDecodeDropsPromptAndResult() throws {
    let e = try #require(HookEvent.decode(fixture("agy-PostToolUse-error"), agent: .agy))
    #expect(!"\(e)".contains("secret"))
    #expect(e.failed && e.cwd == "/Users/someone/code/webapp")
}

@Test func agyPreInvocationMeansThinking() {
    let r = runAgy([agyEvent("SessionStart"), agyEvent("PreInvocation")])
    #expect(r?.phase == .thinking && r?.agent == .agy)
}

@Test func agyToolEvents() {
    let r = runAgy([agyEvent("PreInvocation"), agyEvent("PreToolUse", tool: "run_command")])
    #expect(r?.phase == .tool && r?.tool == "run_command")
    #expect(runAgy([agyEvent("PreToolUse", tool: "x"), agyEvent("PostToolUse", tool: "x")])?.phase == .thinking)
    #expect(runAgy([agyEvent("PreInvocation"), agyEvent("PostInvocation")])?.phase == .thinking)
}

@Test func agyToolErrorCountsAsFailure() {
    let fail = agyEvent("PostToolUse", tool: "x", error: "exit status 1")
    #expect(runAgy([fail])?.failures == 1)
    #expect(runAgy([fail, fail, fail])?.phase == .failed)
}

@Test func agyStopReasons() {
    #expect(runAgy([agyEvent("PreInvocation"), agyEvent("Stop", reason: "NO_TOOL_CALL", fullyIdle: true)])?.phase == .done)
    #expect(runAgy([agyEvent("PreInvocation"), agyEvent("Stop", reason: "ERROR", fullyIdle: true)])?.phase == .failed)
    #expect(runAgy([agyEvent("PreInvocation"), agyEvent("Stop", reason: "USER_CANCELED", fullyIdle: true)])?.phase == .idle)
    #expect(runAgy([agyEvent("PreInvocation"), agyEvent("Stop", reason: "NO_TOOL_CALL", fullyIdle: false)])?.phase == .thinking)
}

@Test func agySubagentOrbitsRoot() throws {
    let e = try #require(HookEvent.decode(fixture("agy-subagent-PreInvocation"), agent: .agy))
    #expect(e.sessionID == "c1" && e.agentID == "sub9")
    let r = runAgy([agyEvent("PreInvocation"), e])
    #expect(r?.subagents == ["sub9"] && r?.phase == .thinking)
}

@Test func agySubagentStopKeepsRootWorking() {
    let r = runAgy([agyEvent("PreInvocation"), agyEvent("PreInvocation", conversation: "sub9"),
                    agyEvent("Stop", conversation: "sub9", reason: "NO_TOOL_CALL", fullyIdle: true)])
    #expect(r?.phase == .thinking && r?.subagents == [])
}

@Test func pickFindsAntigravityAgent() {
    let chain = [ProcessLink(pid: 50, path: "/opt/homebrew/Caskroom/antigravity-cli/1.5.30,1/antigravity", tty: "/dev/ttys005"),
                 ProcessLink(pid: 49, path: "/bin/zsh", tty: "/dev/ttys005"),
                 ProcessLink(pid: 40, path: "/Applications/Ghostty.app/Contents/MacOS/ghostty", tty: nil)]
    let p = ProcessTree.pick(chain)
    #expect(p.agentPID == 50 && p.tty == "/dev/ttys005" && p.appPath == "/Applications/Ghostty.app")
}

func agyGroup(_ data: Data) -> [String: Any]? { object(data)["swarm"] as? [String: Any] }

@Test func agyInstallAddsSwarmGroup() throws {
    let merged = try HookInstaller.merged(Data("{}".utf8), agent: .agy, hookPath: hookPath)
    let group = try #require(agyGroup(merged))
    #expect(Set(group.keys) == Set(HookInstaller.events(for: .agy)))
    let flat = try #require((group["Stop"] as? [[String: Any]])?.first)
    #expect(flat["command"] as? String == HookInstaller.command(hookPath: hookPath, agent: .agy) && flat["timeout"] as? Int == 5)
    let tool = try #require((group["PreToolUse"] as? [[String: Any]])?.first)
    #expect(tool["matcher"] as? String == ".*" && (tool["hooks"] as? [[String: Any]])?.count == 1)
    #expect(HookInstaller.isInstalled(merged))
}

@Test func agyInstallKeepsOtherGroups() throws {
    let mine = Data(#"{"my-linter":{"PostToolUse":[{"matcher":"run_command","hooks":[{"type":"command","command":"./lint.sh"}]}]}}"#.utf8)
    let merged = try HookInstaller.merged(mine, agent: .agy, hookPath: hookPath)
    #expect(object(merged)["my-linter"] as? NSDictionary == object(mine)["my-linter"] as? NSDictionary)
    #expect(object(try HookInstaller.removed(merged)) == object(mine))
}

@Test func agyUninstallRemovesOnlySwarm() throws {
    let file = tempFolder().appendingPathComponent("config/hooks.json")
    try HookInstaller.install(agent: .agy, configURL: file, hookPath: hookPath)
    try HookInstaller.uninstall(configURL: file)
    #expect(object(try Data(contentsOf: file)).count == 0)
}

@Test func agyInstallIsIdempotent() throws {
    let once = try HookInstaller.merged(Data("{}".utf8), agent: .agy, hookPath: hookPath)
    #expect(object(try HookInstaller.merged(once, agent: .agy, hookPath: hookPath)) == object(once))
}

@Test func detectsAgy() throws {
    let home = tempFolder()
    try FileManager.default.createDirectory(at: home.appendingPathComponent(".gemini/antigravity-cli"), withIntermediateDirectories: true)
    #expect(AgentDetection.detected(home: home) == [.agy])
    #expect(HookInstaller.configURL(for: .agy, home: home).path.hasSuffix(".gemini/config/hooks.json"))
}

@Test func hookPrintsBracesForAgy() throws {
    for input in [fixture("agy-PreToolUse"), Data("garbage".utf8)] {
        let r = try runHook(productsDirectory.appendingPathComponent("swarm-hook"), stdin: input, stateDir: freshStateDir(), agent: "agy")
        #expect(r.status == 0 && String(data: r.stdout, encoding: .utf8) == "{}" && r.stderr.isEmpty)
    }
}
