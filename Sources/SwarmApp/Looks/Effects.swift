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
        TimelineView(.periodic(from: .now, by: 1.0 / 30.0)) { ctx in
            Canvas { g, size in
                let p = min(max(ctx.date.timeIntervalSince(effect.start) / Self.duration, 0), 1)
                let color = Color(nsColor: effect.color)
                let cx = size.width / 2
                let cy = size.height / 2
                let glowR = (4 * (1 + 0.8 * easeOut(p)))
                let glowRect = CGRect(x: cx - glowR, y: cy - glowR, width: glowR * 2, height: glowR * 2)
                g.fill(Path(ellipseIn: glowRect), with: .color(color.opacity(0.45 * (1 - easeOut(min(p * 2, 1))))))
                let ringD = 6 + 20 * easeOut(p)
                let ringRect = CGRect(x: cx - ringD / 2, y: cy - ringD / 2, width: ringD, height: ringD)
                g.stroke(Path(ellipseIn: ringRect),
                         with: .color(color.opacity(0.9 * pow(1 - p, 1.5))),
                         lineWidth: max(0.5, 1.5 - 0.8 * p))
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
