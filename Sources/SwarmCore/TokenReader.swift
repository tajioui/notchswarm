import Foundation

/// Tokens one model call used, attributed to a session, project, agent layer and model. Numbers and names only.
public struct TokenEntry: Equatable, Sendable, Codable {
    public var time: Date
    public var sessionKey: String
    public var project: String
    /// "lead", a subagent type (or "subagent" when unknown), "codex" or "antigravity".
    public var layer: String
    public var model: String
    /// Input not served from cache.
    public var input: Int
    public var output: Int
    public var cacheRead: Int
    public var cacheWrite: Int

    public init(time: Date, sessionKey: String, project: String, layer: String, model: String,
                input: Int, output: Int, cacheRead: Int, cacheWrite: Int) {
        self.time = time
        self.sessionKey = sessionKey
        self.project = project
        self.layer = layer
        self.model = model
        self.input = input
        self.output = output
        self.cacheRead = cacheRead
        self.cacheWrite = cacheWrite
    }
}

/// Reads token counts from the agents' own transcripts, incrementally: each call returns only what was
/// appended since the last call. Lines without token numbers are skipped before parsing; no text is kept.
public final class TokenReader {
    struct Totals: Equatable, Codable { var input = 0, cached = 0, cacheWrite = 0, output = 0, total = 0 }

    public struct FileState: Equatable, Codable {
        var offset: UInt64 = 0
        var codexTotals: Totals?
        var codexModel = "?"
    }

    /// What the reader has already consumed; saved with the ledger so a relaunch doesn't count anything twice.
    public struct State: Equatable, Codable {
        public internal(set) var files: [String: FileState] = [:]
        /// Message ids already counted, per session (Claude repeats a message's usage once per content block).
        var seen: [String: Set<String>] = [:]
        public init() {}
    }

    public var state = State()
    private var files: [String: FileState] {
        get { state.files }
        set { state.files = newValue }
    }
    private var seen: [String: Set<String>] {
        get { state.seen }
        set { state.seen = newValue }
    }

    public init() {}

    public func read(_ r: SessionRecord) -> [TokenEntry] {
        guard let path = r.transcriptPath else { return [] }
        switch r.agent {
        case .claude:
            var out = readLines(path) { self.claudeEntry($0, r, layer: "lead") }
            let subagents = URL(fileURLWithPath: path).deletingPathExtension().appendingPathComponent("subagents")
            let names = (try? FileManager.default.contentsOfDirectory(atPath: subagents.path)) ?? []
            for name in names.sorted() where name.hasPrefix("agent-") && name.hasSuffix(".jsonl") {
                let file = subagents.appendingPathComponent(name)
                let layer = Self.subagentType(meta: file.deletingPathExtension().appendingPathExtension("meta.json"))
                out += readLines(file.path) { self.claudeEntry($0, r, layer: layer) }
            }
            return out
        case .codex:
            return readLines(path) { self.codexEntry($0, r, path: path) }
        case .agy:
            return readLines(path) { Self.agyEntry($0, r) }
        }
    }

    /// Drops what is kept for sessions that are gone: their files' positions and seen message ids.
    public func forget(except records: [SessionRecord]) {
        let paths = Set(records.compactMap(\.transcriptPath))
        let folders = paths.map { URL(fileURLWithPath: $0).deletingPathExtension().path + "/" }
        files = files.filter { path, _ in paths.contains(path) || folders.contains { path.hasPrefix($0) } }
        let keys = Set(records.map(\.key))
        seen = seen.filter { keys.contains($0.key) }
    }

    static func subagentType(meta: URL) -> String {
        guard let data = try? Data(contentsOf: meta),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = object["agentType"] as? String, !type.isEmpty else { return "subagent" }
        return type
    }

    /// Parses complete lines appended since the last read that contain one of the token markers.
    private func readLines(_ path: String, _ parse: ([String: Any]) -> TokenEntry?) -> [TokenEntry] {
        guard let handle = FileHandle(forReadingAtPath: path) else { return [] }
        defer { try? handle.close() }
        var state = files[path] ?? FileState()
        let size = (try? handle.seekToEnd()) ?? 0
        if size < state.offset { state.offset = 0 }
        try? handle.seek(toOffset: state.offset)
        guard let data = try? handle.readToEnd(), let lastNewline = data.lastIndex(of: 0x0A) else {
            files[path] = state
            return []
        }
        let complete = data[data.startIndex...lastNewline]
        state.offset += UInt64(complete.count)
        files[path] = state
        var out: [TokenEntry] = []
        for slice in complete.split(separator: 0x0A) {
            guard Self.mightCarryTokens(slice),
                  let object = try? JSONSerialization.jsonObject(with: Data(slice)) as? [String: Any],
                  let entry = parse(object) else { continue }
            out.append(entry)
        }
        return out
    }

    private static let markers = ["\"usage\"", "\"token_count\"", "\"turn_context\"", "\"input_tokens\""].map { Data($0.utf8) }

    static func mightCarryTokens(_ line: Data.SubSequence) -> Bool {
        markers.contains { line.range(of: $0) != nil }
    }

    static func int(_ object: [String: Any]?, _ key: String) -> Int {
        (object?[key] as? NSNumber)?.intValue ?? 0
    }

    private static let fractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let whole = ISO8601DateFormatter()

    static func date(_ value: Any?) -> Date? {
        guard let text = value as? String else { return nil }
        return fractional.date(from: text) ?? whole.date(from: text)
    }

    private func claudeEntry(_ o: [String: Any], _ r: SessionRecord, layer: String) -> TokenEntry? {
        guard let message = o["message"] as? [String: Any], let usage = message["usage"] as? [String: Any],
              let time = Self.date(o["timestamp"]) else { return nil }
        if let id = message["id"] as? String {
            guard seen[r.key, default: []].insert(id).inserted else { return nil }
        }
        return TokenEntry(time: time, sessionKey: r.key, project: r.project, layer: layer,
                          model: message["model"] as? String ?? "?",
                          input: Self.int(usage, "input_tokens"), output: Self.int(usage, "output_tokens"),
                          cacheRead: Self.int(usage, "cache_read_input_tokens"),
                          cacheWrite: Self.int(usage, "cache_creation_input_tokens"))
    }

    /// Codex logs running totals; each entry is the difference to the previous total. Its input includes cache hits.
    private func codexEntry(_ o: [String: Any], _ r: SessionRecord, path: String) -> TokenEntry? {
        let payload = o["payload"] as? [String: Any]
        if o["type"] as? String == "turn_context" {
            if let model = payload?["model"] as? String { files[path]?.codexModel = model }
            return nil
        }
        guard payload?["type"] as? String == "token_count",
              let info = payload?["info"] as? [String: Any], let usage = info["total_token_usage"] as? [String: Any],
              let time = Self.date(o["timestamp"]) else { return nil }
        let now = Totals(input: Self.int(usage, "input_tokens"), cached: Self.int(usage, "cached_input_tokens"),
                         cacheWrite: Self.int(usage, "cache_write_input_tokens"), output: Self.int(usage, "output_tokens"),
                         total: Self.int(usage, "total_tokens"))
        let before = files[path]?.codexTotals ?? Totals()
        files[path]?.codexTotals = now
        // A total that went down means a new count started (e.g. after compaction): count it whole.
        let base = now.total < before.total ? Totals() : before
        let cached = max(now.cached - base.cached, 0)
        let input = max(now.input - base.input, 0)
        let entry = TokenEntry(time: time, sessionKey: r.key, project: r.project, layer: "codex",
                               model: files[path]?.codexModel ?? "?", input: max(input - cached, 0),
                               output: max(now.output - base.output, 0), cacheRead: cached,
                               cacheWrite: max(now.cacheWrite - base.cacheWrite, 0))
        return entry.input + entry.output + entry.cacheRead + entry.cacheWrite == 0 ? nil : entry
    }

    static func agyEntry(_ o: [String: Any], _ r: SessionRecord) -> TokenEntry? {
        guard o["input_tokens"] != nil, let time = date(o["created_at"]) else { return nil }
        return TokenEntry(time: time, sessionKey: r.key, project: r.project, layer: "antigravity",
                          model: o["model"] as? String ?? "?", input: int(o, "input_tokens"),
                          output: int(o, "output_tokens"), cacheRead: int(o, "cache_read_tokens"), cacheWrite: 0)
    }
}
