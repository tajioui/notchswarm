import SwiftUI

/// Where each session's dot is drawn, so a moment can start exactly at its dot.
struct DotAnchorKey: PreferenceKey {
    static let defaultValue: [String: Anchor<CGPoint>] = [:]
    static func reduce(value: inout [String: Anchor<CGPoint>], nextValue: () -> [String: Anchor<CGPoint>]) {
        value.merge(nextValue()) { $1 }
    }
}

func easeOut(_ p: Double) -> Double { 1 - pow(1 - p, 3) }

/// One thin ring leaving a dot: done = green, failed = red. 0.8 s, eased out.
struct DotRing: View {
    let effect: Effect
    static let duration = 0.8

    var body: some View {
        TimelineView(.animation) { ctx in
            let p = min(max(ctx.date.timeIntervalSince(effect.start) / Self.duration, 0), 1)
            let color = Color(nsColor: effect.color)
            ZStack {
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)
                    .blur(radius: 3)
                    .scaleEffect(1 + 0.8 * easeOut(p))
                    .opacity(0.55 * (1 - easeOut(min(p * 2, 1))))
                Circle()
                    .stroke(color, lineWidth: 1.5 - 0.8 * p)
                    .frame(width: 6 + 20 * easeOut(p), height: 6 + 20 * easeOut(p))
                    .opacity(0.9 * pow(1 - p, 1.5))
            }
            .frame(width: 30, height: 30)
        }
        .allowsHitTesting(false)
    }
}

/// Rings for every recent moment, each at its session's dot (or at `fallback` when the look has no dots).
struct EffectsLayer: View {
    let effects: [Effect]
    let anchors: [String: Anchor<CGPoint>]
    let fallback: CGPoint

    var body: some View {
        GeometryReader { proxy in
            ForEach(effects) { e in
                DotRing(effect: e)
                    .position(e.key.flatMap { anchors[$0] }.map { proxy[$0] } ?? fallback)
            }
        }
        .allowsHitTesting(false)
    }
}
