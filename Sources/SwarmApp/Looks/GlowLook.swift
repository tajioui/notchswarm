import SwiftUI
import SwarmCore

/// Glow: no dots, just a soft light under the notch in the colour of the most urgent session.
struct GlowLook: View {
    let phase: Phase
    let size: CGSize
    let band: CGSize

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0 / 15.0)) { ctx in
            let b = wave(ctx.date.timeIntervalSinceReferenceDate, max(Theme.pulse(phase), 0.8))
            let color = Theme.color(phase)
            ZStack(alignment: .top) {
                IslandShape(band: CGSize(width: band.width + 4, height: band.height), bottom: 10)
                    .stroke(color, lineWidth: 2.5)
                    .frame(width: size.width + 16, height: size.height + 2)
                    .blur(radius: 4)
                    .opacity(0.30 + 0.55 * b)
                Ellipse()
                    .fill(color)
                    .frame(width: size.width * 0.8, height: 16)
                    .blur(radius: 14)
                    .opacity(0.25 + 0.5 * b)
                    .offset(y: size.height - 6)
            }
        }
        .allowsHitTesting(false)
    }
}
