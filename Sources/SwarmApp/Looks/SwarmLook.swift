import SwiftUI
import SwarmCore

/// The row of session dots (with orbits for Swarm, without for Pips) and the "+N" overflow label.
struct DotRow: View {
    let overview: Overview
    var orbit = true
    var heat = false

    var body: some View {
        HStack(spacing: orbit ? 12 : 4) {
            ForEach(overview.sessions, id: \.sessionID) { SessionDot(record: $0, orbit: orbit, heat: heat) }
            if overview.overflow > 0 {
                Text("+\(overview.overflow)")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundColor(.white.opacity(0.6))
            }
        }
    }

    static func width(_ overview: Overview, orbit: Bool) -> CGFloat {
        let n = CGFloat(overview.sessions.count)
        let dots = n * 12 + max(n - 1, 0) * (orbit ? 12 : 4)
        return dots + (overview.overflow > 0 ? 22 : 0) + 28
    }
}

/// Under placement: the notch grows a slim strip below it holding the dots.
struct UnderStrip<Content: View>: View {
    let notch: CGSize
    let width: CGFloat
    let height: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: notch.height)
            content.frame(height: height)
        }
        .padding(.horizontal, 6)
        .frame(width: max(width, notch.width) + 12, height: notch.height + height)
        .background(NotchShape().fill(Color.black))
    }
}
