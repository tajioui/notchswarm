import Foundation

public enum InstallerError: Error, Equatable {
    /// The config file exists but isn't a JSON object Swarm can safely edit.
    case unparseable
}

/// Adds and removes Swarm's hook in Claude Code's settings.json and Codex's hooks.json.
/// Only entries whose command contains `marker` are ever touched.
public enum HookInstaller {
    public static let marker = "swarm-hook"

    public static let claudeEvents = [
        "SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "PostToolUseFailure", "PermissionRequest",
        "Notification", "SubagentStart", "SubagentStop", "Stop", "StopFailure", "Interrupt", "PreCompact", "SessionEnd",
    ]

    public static let codexEvents = [
        "SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "PermissionRequest",
        "SubagentStart", "SubagentStop", "Stop", "Interrupt", "SessionEnd",
    ]

    public static let agyEvents = ["SessionStart", "PreInvocation", "PostInvocation", "PreToolUse", "PostToolUse", "Stop"]

    /// Antigravity keeps hooks in named groups at the top level; this is Swarm's.
    public static let agyGroup = "swarm"

    public static func events(for agent: Agent) -> [String] {
        switch agent {
        case .claude: claudeEvents
        case .codex: codexEvents
        case .agy: agyEvents
        }
    }

    /// Where each agent keeps its user-level hooks.
    public static func configURL(for agent: Agent, home: URL = Paths.home) -> URL {
        switch agent {
        case .claude: home.appendingPathComponent(".claude/settings.json")
        case .codex: home.appendingPathComponent(".codex/hooks.json")
        case .agy: home.appendingPathComponent(".gemini/config/hooks.json")
        }
    }

    /// The shell command written into the config: single-quoted path plus the agent flag.
    public static func command(hookPath: String, agent: Agent) -> String {
        "'" + hookPath.replacingOccurrences(of: "'", with: "'\\''") + "' --agent \(agent.rawValue)"
    }

    static func parse(_ data: Data) throws -> [String: Any] {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw InstallerError.unparseable
        }
        if let hooks = object["hooks"] {
            guard let hooks = hooks as? [String: Any], hooks.values.allSatisfy({ $0 is [Any] }) else {
                throw InstallerError.unparseable
            }
        }
        return object
    }

    static func serialize(_ object: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    }

    static func isOurs(_ hook: Any) -> Bool {
        ((hook as? [String: Any])?["command"] as? String)?.contains(marker) == true
    }

    static func groupHasOurs(_ group: Any) -> Bool {
        ((group as? [String: Any])?["hooks"] as? [Any])?.contains(where: isOurs) == true
    }

    /// Antigravity's group: flat handler lists for invocation/session events, matcher objects for tool events.
    static func agyGroupObject(hookPath: String) -> [String: Any] {
        let handler: [String: Any] = ["type": "command", "command": command(hookPath: hookPath, agent: .agy), "timeout": 5]
        var group: [String: Any] = [:]
        for event in agyEvents {
            group[event] = event.hasSuffix("ToolUse") ? [["matcher": ".*", "hooks": [handler]] as [String: Any]] : [handler]
        }
        return group
    }

    public static func merged(_ json: Data, agent: Agent, hookPath: String) throws -> Data {
        var object = try parse(json)
        if agent == .agy {
            object[agyGroup] = agyGroupObject(hookPath: hookPath)
            return try serialize(object)
        }
        var hooks = object["hooks"] as? [String: Any] ?? [:]
        let entry: [String: Any] = ["matcher": "*", "hooks": [
            ["type": "command", "command": command(hookPath: hookPath, agent: agent), "timeout": 5] as [String: Any],
        ]]
        for event in events(for: agent) {
            var groups = hooks[event] as? [Any] ?? []
            if !groups.contains(where: groupHasOurs) { groups.append(entry) }
            hooks[event] = groups
        }
        object["hooks"] = hooks
        return try serialize(object)
    }

    public static func removed(_ json: Data) throws -> Data {
        var object = try parse(json)
        if let group = object[agyGroup], containsMarker(group) { object[agyGroup] = nil }
        guard var hooks = object["hooks"] as? [String: Any] else { return try serialize(object) }
        for (event, value) in hooks {
            let groups = (value as? [Any] ?? []).compactMap { group -> Any? in
                guard var g = group as? [String: Any], let list = g["hooks"] as? [Any] else { return group }
                guard list.contains(where: isOurs) else { return group }
                let rest = list.filter { !isOurs($0) }
                if rest.isEmpty { return nil }
                g["hooks"] = rest
                return g
            }
            hooks[event] = groups.isEmpty ? nil : groups
        }
        object["hooks"] = hooks
        return try serialize(object)
    }

    static func containsMarker(_ value: Any) -> Bool {
        guard let data = try? JSONSerialization.data(withJSONObject: value) else { return false }
        return String(data: data, encoding: .utf8)?.contains(marker) == true
    }

    public static func isInstalled(_ json: Data) -> Bool {
        guard let object = try? parse(json) else { return false }
        if let group = object[agyGroup], containsMarker(group) { return true }
        guard let hooks = object["hooks"] as? [String: Any] else { return false }
        return hooks.values.contains { ($0 as? [Any])?.contains(where: groupHasOurs) == true }
    }

    /// Backs up the existing file, then adds Swarm's hooks. Returns the backup, or nil when the file was created
    /// or already had them.
    @discardableResult
    public static func install(agent: Agent, configURL: URL, hookPath: String) throws -> URL? {
        let file = configURL.resolvingSymlinksInPath()
        guard FileManager.default.fileExists(atPath: file.path) else {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try merged(Data("{}".utf8), agent: agent, hookPath: hookPath).write(to: file, options: .atomic)
            return nil
        }
        let original = try Data(contentsOf: file)
        let updated = try merged(original, agent: agent, hookPath: hookPath)
        // Already connected: nothing to change, nothing to back up.
        if NSDictionary(dictionary: try parse(updated)) == NSDictionary(dictionary: try parse(original)) { return nil }
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyyMMdd-HHmmss"
        stamp.locale = Locale(identifier: "en_US_POSIX")
        let backup = file.deletingLastPathComponent()
            .appendingPathComponent("\(file.lastPathComponent).swarm-backup-\(stamp.string(from: Date()))")
        try original.write(to: backup, options: .atomic)
        try updated.write(to: file, options: .atomic)
        return backup
    }

    /// Removes Swarm's hooks. A missing file is left alone.
    public static func uninstall(configURL: URL) throws {
        let file = configURL.resolvingSymlinksInPath()
        guard let original = try? Data(contentsOf: file) else { return }
        try removed(original).write(to: file, options: .atomic)
    }
}

extension HookInstaller {
    /// What Connect adds, shown before anything is written: the one group and the events it goes under.
    public static func preview(agent: Agent, hookPath: String) -> String {
        if agent == .agy {
            let json = (try? JSONSerialization.data(withJSONObject: [agyGroup: agyGroupObject(hookPath: hookPath)],
                                                    options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]))
                .flatMap { String(data: $0, encoding: .utf8) } ?? ""
            return json + "\n\nadded as one group named \"\(agyGroup)\""
        }
        let group: [String: Any] = ["matcher": "*", "hooks": [
            ["type": "command", "command": command(hookPath: hookPath, agent: agent), "timeout": 5] as [String: Any],
        ]]
        let json = (try? JSONSerialization.data(withJSONObject: group, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]))
            .flatMap { String(data: $0, encoding: .utf8) } ?? ""
        return json + "\n\nadded once under each of: " + events(for: agent).joined(separator: ", ")
    }

    public static func isInstalled(configURL: URL) -> Bool {
        (try? Data(contentsOf: configURL.resolvingSymlinksInPath())).map(isInstalled) ?? false
    }
}
