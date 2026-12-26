import SwiftUI
import SwarmCore

/// The row of session dots (with orbits for Swarm, without for Pips) and the "+N" overflow label.
struct DotRow: View {
    let overview: Overview
    var orbit = true
    var heat = false
    var react = true
    /// Space between dots; tightens when many sessions share the notch.
    var gap: CGFloat? = nil

    var body: some View {
        HStack(spacing: gap ?? (orbit ? 12 : 4)) {
            ForEach(overview.sessions, id: \.key) { r in
                SessionDot(record: r, orbit: orbit, heat: heat, react: react)
                    .anchorPreference(key: DotAnchorKey.self, value: .center) { [r.key: $0] }
            }
            if overview.overflow > 0 {
                Text("+\(overview.overflow)")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundColor(.white.opacity(0.6))
            }
        }
    }

    static func width(_ overview: Overview, orbit: Bool, gap: CGFloat? = nil) -> CGFloat {
        let n = CGFloat(overview.sessions.count)
        let dots = n * 12 + max(n - 1, 0) * (gap ?? (orbit ? 12 : 4))
        return dots + (overview.overflow > 0 ? 22 : 0) + 28
    }
}
