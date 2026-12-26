import SwiftUI

/// Tiny column chart of token counts; the last (still running) bucket is drawn dimmer.
struct Sparkline: View {
    let values: [Int]
    var color: Color = .white

    var body: some View {
        Canvas { ctx, size in
            guard !values.isEmpty else { return }
            let top = Double(max(values.max() ?? 0, 1))
            let step = size.width / CGFloat(values.count)
            let bar = max(step - (step > 2.5 ? 1 : 0.5), 0.5)
            for (i, v) in values.enumerated() where v > 0 {
                let h = max(CGFloat(Double(v) / top) * size.height, 1)
                let rect = CGRect(x: CGFloat(i) * step, y: size.height - h, width: bar, height: h)
                ctx.fill(Path(rect), with: .color(color.opacity(i == values.count - 1 ? 0.35 : 0.7)))
            }
            ctx.fill(Path(CGRect(x: 0, y: size.height - 0.5, width: size.width, height: 0.5)), with: .color(color.opacity(0.15)))
        }
    }
}

enum TokenText {
    /// 512 → "512", 42_300 → "42.3k", 1_240_000 → "1.24M".
    static func short(_ n: Int) -> String {
        switch n {
        case ..<1000: return "\(n)"
        case ..<100_000: return String(format: "%.1fk", Double(n) / 1000)
        case ..<1_000_000: return "\(n / 1000)k"
        case ..<100_000_000: return String(format: "%.2fM", Double(n) / 1_000_000)
        default: return String(format: "%.1fB", Double(n) / 1_000_000_000)
        }
    }

    static func layer(_ name: String) -> String {
        switch name {
        case "lead": "Claude"
        case "codex": "Codex"
        case "antigravity": "Antigravity"
        case "general-purpose": "general"
        default: name
        }
    }

    static func model(_ name: String) -> String {
        name.hasPrefix("claude-") ? String(name.dropFirst(7)) : name
    }
}
