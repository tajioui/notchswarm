import Foundation

/// Short, in-memory-only context extracted from a session's transcript for the hover list.
/// Never written to Swarm's session or token files.
public struct SessionContext: Equatable, Sendable {
    public var title: String?
    public var prompt: String?
    public var reply: String?
    public var branch: String?

    public init(title: String? = nil, prompt: String? = nil, reply: String? = nil, branch: String? = nil) {
        self.title = title
        self.prompt = prompt
        self.reply = reply
        self.branch = branch
    }

    /// One-line summary suited to the session's current phase.
    public func line(for phase: Phase) -> String? {
        switch phase {
        case .done, .failed:
            return reply ?? prompt ?? title
        default:
            return prompt ?? title ?? reply
        }
    }

    /// Reads the tail of a transcript file and returns the latest prompt, reply, title and git branch.
    public static func read(from record: SessionRecord, maxTailBytes: Int = 131_072) -> SessionContext? {
        guard let path = record.transcriptPath else { return nil }
        return read(path: path, agent: record.agent, maxTailBytes: maxTailBytes)
    }

    public static func read(path: String, agent: Agent, maxTailBytes: Int = 131_072) -> SessionContext? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        guard size > 0 else { return nil }

        var ctx = SessionContext()
        let tailOffset = size > UInt64(maxTailBytes) ? size - UInt64(maxTailBytes) : 0
        try? handle.seek(toOffset: tailOffset)
        if let data = try? handle.readToEnd() {
            var slice = data[...]
            // When starting mid-file, discard the partial first line.
            if tailOffset > 0, let nl = slice.firstIndex(of: 0x0A) {
                slice = slice[slice.index(after: nl)...]
            }
            parseLines(slice, agent: agent, into: &ctx)
        }

        // If the tail didn't have a title or prompt (e.g. a very long tool run), peek at the head.
        if tailOffset > 0 && ctx.title == nil && ctx.prompt == nil {
            try? handle.seek(toOffset: 0)
            if let head = try? handle.read(upToCount: min(Int(tailOffset), 32_768)) {
                var headCtx = SessionContext()
                parseLines(head[...], agent: agent, into: &headCtx)
                ctx.title = ctx.title ?? headCtx.title
                ctx.prompt = ctx.prompt ?? headCtx.prompt
                ctx.branch = ctx.branch ?? headCtx.branch
            }
        }

        return (ctx.title != nil || ctx.prompt != nil || ctx.reply != nil || ctx.branch != nil) ? ctx : nil
    }

    private static func parseLines(_ data: Data.SubSequence, agent: Agent, into ctx: inout SessionContext) {
        for raw in data.split(separator: 0x0A) {
            guard !raw.isEmpty,
                  let obj = try? JSONSerialization.jsonObject(with: Data(raw)) as? [String: Any] else { continue }
            switch agent {
            case .claude: parseClaude(obj, into: &ctx)
            case .codex: parseCodex(obj, into: &ctx)
            case .agy: parseAgy(obj, into: &ctx)
            }
        }
    }

    private static func parseClaude(_ obj: [String: Any], into ctx: inout SessionContext) {
        if let branch = obj["gitBranch"] as? String, !branch.isEmpty, branch != "HEAD" {
            ctx.branch = branch
        }
        guard let type = obj["type"] as? String else { return }
        if type == "ai-title", let title = clean(obj["aiTitle"] as? String, limit: 64) {
            ctx.title = title
            return
        }
        if (obj["isSidechain"] as? Bool) == true { return }
        guard let message = obj["message"] as? [String: Any] else { return }
        if type == "user" {
            if let text = extractClaudeText(message["content"]),
               !isSystemNoise(text),
               let cleaned = clean(text, limit: 72) {
                ctx.prompt = cleaned
            }
        } else if type == "assistant" {
            if let text = extractClaudeText(message["content"]),
               let cleaned = clean(text, limit: 78) {
                ctx.reply = cleaned
            }
        }
    }

    private static func extractClaudeText(_ content: Any?) -> String? {
        if let s = content as? String { return s }
        guard let blocks = content as? [[String: Any]] else { return nil }
        for b in blocks where (b["type"] as? String) == "text" {
            if let t = b["text"] as? String, !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return t
            }
        }
        return nil
    }

    private static func parseCodex(_ obj: [String: Any], into ctx: inout SessionContext) {
        guard let topType = obj["type"] as? String, let payload = obj["payload"] as? [String: Any] else { return }
        let pType = payload["type"] as? String
        if topType == "event_msg" {
            if pType == "user_message", let msg = clean(payload["message"] as? String, limit: 72) {
                ctx.prompt = msg
            } else if pType == "task_complete", let msg = clean(payload["last_agent_message"] as? String, limit: 78) {
                ctx.reply = msg
            }
        } else if topType == "response_item", pType == "message", let role = payload["role"] as? String {
            guard let items = payload["content"] as? [[String: Any]] else { return }
            let text = items.compactMap { $0["text"] as? String }.first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            if role == "user", let text, !isSystemNoise(text), let cleaned = clean(text, limit: 72) {
                ctx.prompt = cleaned
            } else if role == "assistant", let text, let cleaned = clean(text, limit: 78) {
                ctx.reply = cleaned
            }
        }
    }

    private static func parseAgy(_ obj: [String: Any], into ctx: inout SessionContext) {
        guard let type = obj["type"] as? String else { return }
        if type == "USER_INPUT", let raw = obj["content"] as? String {
            let body = extractTag("USER_REQUEST", in: raw) ?? raw
            if let cleaned = clean(body, limit: 72) { ctx.prompt = cleaned }
        } else if type == "PLANNER_RESPONSE" {
            let raw = (obj["response"] as? String) ?? (obj["content"] as? String)
            if let cleaned = clean(raw, limit: 78) { ctx.reply = cleaned }
        }
    }

    static func extractTag(_ tag: String, in text: String) -> String? {
        let open = "<\(tag)>", close = "</\(tag)>"
        guard let start = text.range(of: open)?.upperBound,
              let end = text.range(of: close, range: start..<text.endIndex)?.lowerBound else { return nil }
        return String(text[start..<end])
    }

    private static func isSystemNoise(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefixes = ["<system-reminder>", "<command-name>", "<local-command", "<task-notification>",
                        "# AGENTS.md", "<environment_context>", "<permissions"]
        return prefixes.contains { trimmed.hasPrefix($0) }
    }

    static func clean(_ raw: String?, limit: Int) -> String? {
        guard let raw else { return nil }
        // Take the first meaningful non-heading/non-fence line, stripping lightweight markdown markers.
        let lines = raw.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !$0.hasPrefix("```") && !$0.hasPrefix("---") }
        guard var line = lines.first else { return nil }
        // Strip leading markdown bullets/headings.
        while line.hasPrefix("#") || line.hasPrefix("-") || line.hasPrefix("*") || line.hasPrefix(">") {
            line = String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
        }
        line = line.replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "`", with: "")
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        guard !line.isEmpty else { return nil }
        if line.count <= limit { return line }
        return String(line.prefix(limit - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }
}
