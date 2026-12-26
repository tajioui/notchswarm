import SwiftUI
import SwarmCore

/// The row drawn for a look: Swarm = dots with orbiting subagents, Pips = small plain dots, Ears = counts.
struct LookRow: View {
    let look: Look
    let overview: Overview
    var heat = false
    var spread = false
    var react = true
    var gap: CGFloat? = nil

    var body: some View {
        switch look {
        case .swarm: DotRow(overview: overview, orbit: true, heat: heat, react: react, gap: gap)
        case .pips: DotRow(overview: overview, orbit: false, heat: heat, react: react).scaleEffect(0.8)
        case .ears: EarsCounts(overview: overview, spread: spread)
        case .glow: EmptyView()
        }
    }
}

/// The drop-down line when a session starts waiting on you.
struct BannerRow: View {
    let banner: Banner

    var body: some View {
        HStack(spacing: 7) {
            PulseDot(color: Theme.color(.needsYou), speed: Theme.pulse(.needsYou), size: 7)
            Text(banner.project).fontWeight(.semibold).foregroundColor(.white)
            Text(banner.text).foregroundColor(.white.opacity(0.72))
        }
        .lineLimit(1)
        .font(.system(size: 12, design: .rounded))
        .padding(.horizontal, 12)
    }
}
