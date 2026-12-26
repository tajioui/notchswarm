import Foundation
import Testing
@testable import SwarmCore

func line(_ o: [String: Any]) -> String {
    String(data: try! JSONSerialization.data(withJSONObject: o, options: [.sortedKeys]), encoding: .utf8)! + "\n"
}

func claudeRow(id: String, input: Int, output: Int, read: Int = 0, write: Int = 0, model: String = "claude-x",
               ts: String = "2026-12-26T16:00:00.500Z") -> String {
    line(["type": "assistant", "timestamp": ts, "sessionId": "s1",
          "message": ["id": id, "model": model, "role": "assistant", "content": [["type": "text", "text": "secret reply"]],
                      "usage": ["input_tokens": input, "output_tokens": output, "cache_read_input_tokens": read,
                                "cache_creation_input_tokens": write]]])
}

func codexTokens(input: Int, cached: Int, output: Int, ts: String = "2026-12-26T16:00:01.000Z") -> String {
    line(["type": "event_msg", "timestamp": ts,
          "payload": ["type": "token_count",
                      "info": ["total_token_usage": ["input_tokens": input, "cached_input_tokens": cached,
                                                     "cache_write_input_tokens": 0, "output_tokens": output,
                                                     "reasoning_output_tokens": 0, "total_tokens": input + output]]]])
}

func record(_ agent: Agent, transcript: URL?, project: String = "webapp") -> SessionRecord {
    var r = SessionRecord(agent: agent, sessionID: "s1", project: project, created: t0, since: t0, updated: t0)
    r.transcriptPath = transcript?.path
    return r
}

func write(_ text: String, to url: URL, append: Bool = false) {
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    if append, let h = try? FileHandle(forWritingTo: url) {
        h.seekToEndOfFile()
        h.write(Data(text.utf8))
        try? h.close()
    } else {
        try! Data(text.utf8).write(to: url)
    }
}

@Test func decodeReadsTranscriptPath() throws {
    #expect(HookEvent.decode(fixture("claude-UserPromptSubmit"), agent: .claude)?.transcriptPath != nil)
    #expect(HookEvent.decode(fixture("agy-PreToolUse"), agent: .agy)?.transcriptPath?.hasSuffix("transcript_full.jsonl") == true)
}

@Test func recordKeepsFirstTranscriptPath() {
    var a = ev("SessionStart"); a.transcriptPath = "/t/main.jsonl"
    var b = ev("PreToolUse", tool: "Bash", agentID: "a1"); b.transcriptPath = "/t/sub.jsonl"
    var c = ev("Stop"); c.transcriptPath = "/t/other.jsonl"
    #expect(run([a, b, c])?.transcriptPath == "/t/main.jsonl")
    #expect(run([b, a])?.transcriptPath == "/t/main.jsonl")
}

@Test func claudeUsageDedupesByMessageID() {
    let file = tempFolder().appendingPathComponent("s1.jsonl")
    write(claudeRow(id: "m1", input: 10, output: 5, read: 100, write: 7) + claudeRow(id: "m1", input: 10, output: 5, read: 100, write: 7)
          + line(["type": "user", "message": ["role": "user", "content": "secret prompt"]]) + claudeRow(id: "m2", input: 3, output: 2), to: file)
    let e = TokenReader().read(record(.claude, transcript: file))
    #expect(e.count == 2)
    #expect(e[0] == TokenEntry(time: Date(timeIntervalSince1970: 1_798_300_800.5), sessionKey: "claude-s1", project: "webapp",
                               layer: "lead", model: "claude-x", input: 10, output: 5, cacheRead: 100, cacheWrite: 7))
    #expect(e[1].input == 3 && e[1].output == 2)
}

@Test func claudeSubagentTokensUseMetaType() {
    let dir = tempFolder()
    let main = dir.appendingPathComponent("s1.jsonl")
    write(claudeRow(id: "m1", input: 1, output: 1), to: main)
    write(claudeRow(id: "m9", input: 40, output: 4, model: "claude-small"), to: dir.appendingPathComponent("s1/subagents/agent-a1.jsonl"))
    write(#"{"agentType":"Explore","model":"claude-small"}"#, to: dir.appendingPathComponent("s1/subagents/agent-a1.meta.json"))
    write(claudeRow(id: "m8", input: 2, output: 2), to: dir.appendingPathComponent("s1/subagents/agent-a2.jsonl"))
    let e = TokenReader().read(record(.claude, transcript: main))
    #expect(Set(e.map { "\($0.layer):\($0.model):\($0.input)" }) == ["lead:claude-x:1", "Explore:claude-small:40", "subagent:claude-x:2"])
}

@Test func codexTokenCountDeltas() {
    let file = tempFolder().appendingPathComponent("rollout.jsonl")
    write(line(["type": "turn_context", "timestamp": "2026-12-26T16:00:00.000Z", "payload": ["model": "gpt-x", "cwd": "/x"]])
          + codexTokens(input: 100, cached: 10, output: 5)
          + line(["type": "event_msg", "timestamp": "2026-12-26T16:00:01.500Z", "payload": ["type": "token_count", "info": NSNull()]])
          + codexTokens(input: 250, cached: 60, output: 20) + codexTokens(input: 250, cached: 60, output: 20), to: file)
    let e = TokenReader().read(record(.codex, transcript: file))
    #expect(e.map { [$0.input, $0.output, $0.cacheRead] } == [[90, 5, 10], [100, 15, 50]])
    #expect(e.allSatisfy { $0.layer == "codex" && $0.model == "gpt-x" && $0.sessionKey == "codex-s1" })
}

@Test func agyStepTokens() {
    let file = tempFolder().appendingPathComponent("transcript_full.jsonl")
    write(line(["type": "USER_INPUT", "step_index": 0, "created_at": "2026-12-26T16:00:00Z", "source": "USER"])
          + line(["type": "PLANNER_RESPONSE", "step_index": 1, "created_at": "2026-12-26T16:00:02Z", "model": "gemini-x",
                  "input_tokens": 10291, "output_tokens": 117, "cache_read_tokens": 0, "thinking": "secret"])
          + line(["type": "PLANNER_RESPONSE", "step_index": 3, "created_at": "2026-12-26T16:00:05Z", "model": "gemini-x",
                  "input_tokens": 2358, "output_tokens": 27, "cache_read_tokens": 8084]), to: file)
    let e = TokenReader().read(record(.agy, transcript: file))
    #expect(e.map { [$0.input, $0.output, $0.cacheRead] } == [[10291, 117, 0], [2358, 27, 8084]])
    #expect(e[0].layer == "antigravity" && e[0].model == "gemini-x" && e[0].time == Date(timeIntervalSince1970: 1_798_300_802))
}

@Test func readerIsIncremental() {
    let file = tempFolder().appendingPathComponent("s1.jsonl")
    write(claudeRow(id: "m1", input: 1, output: 1), to: file)
    let reader = TokenReader()
    #expect(reader.read(record(.claude, transcript: file)).count == 1)
    #expect(reader.read(record(.claude, transcript: file)).isEmpty)
    write(claudeRow(id: "m2", input: 2, output: 2), to: file, append: true)
    #expect(reader.read(record(.claude, transcript: file)).map(\.input) == [2])
}

@Test func readerWaitsForPartialLine() {
    let file = tempFolder().appendingPathComponent("s1.jsonl")
    let row = claudeRow(id: "m1", input: 7, output: 1)
    let cut = row.index(row.startIndex, offsetBy: 40)
    write(String(row[..<cut]), to: file)
    let reader = TokenReader()
    #expect(reader.read(record(.claude, transcript: file)).isEmpty)
    write(String(row[cut...]), to: file, append: true)
    #expect(reader.read(record(.claude, transcript: file)).map(\.input) == [7])
    #expect(reader.read(record(.claude, transcript: file)).isEmpty)
}

@Test func readerSkipsGarbageLines() {
    let file = tempFolder().appendingPathComponent("s1.jsonl")
    write("not json\n{\"usage\": 5}\n[1,2]\n" + claudeRow(id: "m1", input: 4, output: 4), to: file)
    #expect(TokenReader().read(record(.claude, transcript: file)).map(\.input) == [4])
}

@Test func readerIgnoresMissingFile() {
    #expect(TokenReader().read(record(.claude, transcript: nil)).isEmpty)
    #expect(TokenReader().read(record(.codex, transcript: tempFolder().appendingPathComponent("none.jsonl"))).isEmpty)
}

@Test func readerStateRoundTrips() throws {
    let file = tempFolder().appendingPathComponent("s1.jsonl")
    write(claudeRow(id: "m1", input: 1, output: 1), to: file)
    let first = TokenReader()
    #expect(first.read(record(.claude, transcript: file)).count == 1)
    let saved = try JSONEncoder().encode(first.state)
    let second = TokenReader()
    second.state = try JSONDecoder().decode(TokenReader.State.self, from: saved)
    #expect(second.read(record(.claude, transcript: file)).isEmpty)
    write(claudeRow(id: "m2", input: 5, output: 1), to: file, append: true)
    #expect(second.read(record(.claude, transcript: file)).map(\.input) == [5])
}

@Test func readerStateKeepsCodexTotals() throws {
    let file = tempFolder().appendingPathComponent("rollout.jsonl")
    write(codexTokens(input: 100, cached: 0, output: 10), to: file)
    let first = TokenReader()
    _ = first.read(record(.codex, transcript: file))
    let second = TokenReader()
    second.state = try JSONDecoder().decode(TokenReader.State.self, from: JSONEncoder().encode(first.state))
    write(codexTokens(input: 130, cached: 0, output: 12), to: file, append: true)
    #expect(second.read(record(.codex, transcript: file)).map { [$0.input, $0.output] } == [[30, 2]])
}

@Test func readerForgetsEndedSessions() {
    let dir = tempFolder()
    let a = dir.appendingPathComponent("a.jsonl"), b = dir.appendingPathComponent("ab.jsonl")
    write(claudeRow(id: "m1", input: 1, output: 1), to: a)
    write(claudeRow(id: "m2", input: 2, output: 2), to: dir.appendingPathComponent("a/subagents/agent-x.jsonl"))
    write(claudeRow(id: "m3", input: 3, output: 3), to: b)
    let reader = TokenReader()
    let ra = record(.claude, transcript: a)
    var rb = record(.claude, transcript: b); rb.sessionID = "s2"
    _ = reader.read(ra); _ = reader.read(rb)
    reader.forget(except: [ra])
    #expect(reader.state.files.count == 2 && reader.state.files.keys.allSatisfy { !$0.hasSuffix("ab.jsonl") })
    #expect(reader.read(rb).map(\.input) == [3])
}
