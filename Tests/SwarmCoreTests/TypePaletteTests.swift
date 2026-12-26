import Foundation
import Testing
@testable import SwarmCore

func sub(_ name: String, id: String, type: String? = nil) -> HookEvent {
    HookEvent(agent: .claude, sessionID: "s1", name: name, cwd: "/Users/someone/code/webapp", toolName: name == "PreToolUse" ? "Bash" : nil,
              agentID: id, agentType: type)
}

@Test func decodeReadsAgentType() throws {
    let e = try #require(HookEvent.decode(fixture("claude-PreToolUse-subagent"), agent: .claude))
    #expect(e.agentType == "Explore" && e.agentID == "a433")
}

@Test func subagentStartStoresType() {
    let r = run([ev("UserPromptSubmit"), sub("SubagentStart", id: "a1", type: "Explore"), sub("SubagentStart", id: "a2", type: "Plan")])
    #expect(r?.subagentTypes == ["a1": "Explore", "a2": "Plan"])
}

@Test func subagentEventStoresType() {
    let r = run([ev("UserPromptSubmit"), sub("PreToolUse", id: "a1", type: "general-purpose")])
    #expect(r?.subagents == ["a1"] && r?.subagentTypes["a1"] == "general-purpose")
}

@Test func subagentStopDropsType() {
    let r = run([ev("UserPromptSubmit"), sub("SubagentStart", id: "a1", type: "Explore"), sub("SubagentStop", id: "a1", type: "Explore")])
    #expect(r?.subagents == [] && r?.subagentTypes == [:])
}

@Test func stopClearsTypes() {
    let r = run([ev("UserPromptSubmit"), sub("SubagentStart", id: "a1", type: "Explore"), ev("Stop")])
    #expect(r?.subagentTypes == [:])
}

@Test func recordDecodesWithoutNewFields() throws {
    let old = #"{"agent":"claude","sessionID":"s1","project":"webapp","phase":"tool","created":1800000000,"since":1800000000,"updated":1800000001,"tool":"Bash","subagents":["a1"],"failures":0}"#
    let d = JSONDecoder()
    d.dateDecodingStrategy = .secondsSince1970
    let r = try d.decode(SessionRecord.self, from: Data(old.utf8))
    #expect(r.subagents == ["a1"] && r.subagentTypes == [:] && r.phase == .tool && r.tty == nil)
}

@Test func paletteFixedSlots() {
    #expect(TypePalette.slot(forSubagentType: "Explore") == .explore)
    #expect(TypePalette.slot(forSubagentType: "Plan") == .plan)
    #expect(TypePalette.slot(forSubagentType: "general-purpose") == .general)
    #expect(TypePalette.slot(forSubagentType: "web-fetch") == .otherSubagent)
    #expect(TypePalette.slot(forSubagentType: nil) == .otherSubagent)
}

@Test func paletteLayers() {
    for layer in ["lead", "codex", "antigravity"] { #expect(TypePalette.slot(forLayer: layer) == .agent) }
    #expect(TypePalette.slot(forLayer: "Plan") == .plan)
    #expect(TypePalette.slot(forLayer: "my-reviewer") == .otherSubagent)
}
