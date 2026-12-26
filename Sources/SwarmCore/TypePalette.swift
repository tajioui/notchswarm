/// Which colour an agent kind wears, in the orbit and in the flow chart.
///
/// Only three hues pass the colour-vision checks when any two can sit side by side (validated on black,
/// 26.12.2026), so only the three built-in Claude Code subagent types get a hue. Custom types fold into one
/// dim neutral, and the agents themselves (lead, Codex, Antigravity) share a light neutral; labels name them.
public enum TypePalette {
    public enum Slot: Equatable, Sendable {
        case explore, plan, general, otherSubagent, agent
    }

    /// Flow-chart layer names for the agents themselves.
    public static let agentLayers: Set<String> = ["lead", "codex", "antigravity"]

    public static func slot(forSubagentType type: String?) -> Slot {
        switch type {
        case "Explore": .explore
        case "Plan": .plan
        case "general-purpose": .general
        default: .otherSubagent
        }
    }

    public static func slot(forLayer layer: String) -> Slot {
        agentLayers.contains(layer) ? .agent : slot(forSubagentType: layer)
    }
}
