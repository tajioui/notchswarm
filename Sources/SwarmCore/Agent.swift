/// The coding agents Swarm listens to.
public enum Agent: String, Codable, Sendable, CaseIterable {
    case claude, codex

    public var label: String {
        switch self {
        case .claude: "Claude"
        case .codex: "Codex"
        }
    }
}
