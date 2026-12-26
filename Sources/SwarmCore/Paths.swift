import Foundation

/// Where Swarm keeps things. `$HOME` wins over the account's home, so a scratch home can be used for testing.
public enum Paths {
    public static var home: URL {
        if let h = ProcessInfo.processInfo.environment["HOME"], !h.isEmpty { return URL(fileURLWithPath: h, isDirectory: true) }
        return FileManager.default.homeDirectoryForCurrentUser
    }

    public static var support: URL { home.appendingPathComponent("Library/Application Support/Swarm", isDirectory: true) }

    /// The hook's stable path: it stays put when the app is moved or updated.
    public static var hookBinary: URL { support.appendingPathComponent("bin/swarm-hook") }
}

/// Copies the hook bundled in the app to its stable path.
public enum HookBinary {
    /// Copies `source` to `destination` when missing or different; returns the destination path.
    @discardableResult
    public static func ensureInstalled(from source: URL, to destination: URL) throws -> String {
        let fm = FileManager.default
        let new = try Data(contentsOf: source)
        if let old = try? Data(contentsOf: destination), old == new { return destination.path }
        try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        let tmp = destination.deletingLastPathComponent().appendingPathComponent(".swarm-hook.\(UUID().uuidString)")
        try new.write(to: tmp)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tmp.path)
        guard rename(tmp.path, destination.path) == 0 else {
            try? fm.removeItem(at: tmp)
            throw CocoaError(.fileWriteUnknown)
        }
        return destination.path
    }
}

public enum AgentDetection {
    /// Agents whose config folder exists: `~/.claude` for Claude Code, `~/.codex` for Codex.
    public static func detected(home: URL = Paths.home) -> [Agent] {
        Agent.allCases.filter { agent in
            let folder = switch agent {
            case .claude: ".claude"
            case .codex: ".codex"
            case .agy: ".gemini/antigravity-cli"
            }
            var dir: ObjCBool = false
            return FileManager.default.fileExists(atPath: home.appendingPathComponent(folder).path, isDirectory: &dir) && dir.boolValue
        }
    }
}
