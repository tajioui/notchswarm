/// The coding agents Swarm listens to.
public enum Agent: String, Codable, Sendable, CaseIterable {
    case claude, codex, agy

    /// Short name for session rows.
    public var label: String {
        switch self {
        case .claude: "Claude"
        case .codex: "Codex"
        case .agy: "Antigravity"
        }
    }

    /// Product name for setup screens.
    public var productName: String {
        switch self {
        case .claude: "Claude Code"
        case .codex: "Codex"
        case .agy: "Antigravity"
        }
    }
}
