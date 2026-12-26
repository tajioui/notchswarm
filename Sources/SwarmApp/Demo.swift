import Foundation
import SwarmCore

/// Fake sessions for first run, the picker, and trying looks with no agents running.
struct DemoSim {
    private(set) var records: [SessionRecord]
    private var lastNeedsYou = Date()

    init(now: Date = Date()) {
        let names = ["api", "web", "docs", "infra", "mobile"]
        records = names.enumerated().map { i, name in
            SessionRecord(agent: i == 3 ? .codex : i == 4 ? .agy : .claude, sessionID: "demo-\(name)", project: name,
                          phase: i % 2 == 0 ? .thinking : .tool, created: now.addingTimeInterval(Double(i)),
                          since: now, updated: now, tool: i % 2 == 0 ? nil : "Bash",
                          subagents: i == 0 ? ["d0", "d1"] : [], subagentTypes: i == 0 ? Self.types(2) : [:])
        }
        lastNeedsYou = now.addingTimeInterval(-12)
    }

    /// Demo subagents cycle through the built-in types and one custom agent.
    static func types(_ n: Int) -> [String: String] {
        let kinds = ["Explore", "Plan", "general-purpose", "reviewer"]
        return Dictionary(uniqueKeysWithValues: (0..<n).map { ("d\($0)", kinds[$0 % kinds.count]) })
    }

    mutating func step(now: Date = Date()) {
        for i in records.indices {
            let age = now.timeIntervalSince(records[i].since)
            let r = Double.random(in: 0..<1)
            func set(_ p: Phase, tool: String? = nil) {
                records[i].phase = p
                records[i].since = now
                records[i].tool = tool
            }
            switch records[i].phase {
            case .idle where r < 0.10: set(.thinking)
            case .thinking:
                if r < 0.30 { set(.tool, tool: ["Bash", "Edit", "Read", "Grep"].randomElement()) }
                else if r < 0.36 && age > 4 { set(.done); records[i].subagents = []; records[i].subagentTypes = [:] }
                else if r < 0.40, records[i].agent == .claude {
                    let n = Int.random(in: 0...4)
                    records[i].subagents = (0..<n).map { "d\($0)" }
                    records[i].subagentTypes = Self.types(n)
                }
            case .tool where r < 0.4: set(.thinking)
            case .needsYou where age > 9: set(.thinking)
            case .done where age > 9, .failed where age > 9: set(.idle)
            default: break
            }
            records[i].updated = now
        }
        if now.timeIntervalSince(lastNeedsYou) > 15,
           let i = records.indices.filter({ records[$0].phase.isWorking }).randomElement() {
            records[i].phase = .needsYou
            records[i].since = now
            lastNeedsYou = now
        }
    }
}
