import SwiftUI
import SwarmCore

/// One session: a dot coloured by phase, breathing at the phase's speed, subagents orbiting it.
/// Uses a static circle when settled (0% CPU) and a 15 fps Canvas when animating (no SwiftUI layout churn).
struct SessionDot: View {
    let record: SessionRecord
    var orbit = true
    var heat = false
    var size: CGFloat = 6
    /// Pop when done, shake when failed, in the first moments after the change.
    var react = true

    private var satellites: Int {
        orbit && record.phase != .idle ? min(record.subagents.count, 6) : 0
    }

    private var needsAnimation: Bool {
        if Theme.pulse(record.phase) > 0 || satellites > 0 { return true }
        if react && (record.phase == .done || record.phase == .failed) {
            return Date().timeIntervalSince(record.since) < 0.6
        }
        return false
    }

    var body: some View {
        if needsAnimation {
            TimelineView(.periodic(from: .now, by: 1.0 / 15.0)) { ctx in
                Canvas { g, canvasSize in
                    draw(in: &g, size: canvasSize, now: ctx.date)
                }
            }
            .frame(width: 20, height: 20)
            .frame(width: 12, height: 12)
        } else {
            let color = Theme.color(record.phase)
            let opacity = record.phase == .idle ? 0.4 : 1.0
            Circle()
                .fill(color)
                .frame(width: size, height: size)
                .opacity(opacity)
                .frame(width: 12, height: 12)
        }
    }

    private func draw(in g: inout GraphicsContext, size canvasSize: CGSize, now: Date) {
        let cx = canvasSize.width / 2
        let cy = canvasSize.height / 2
        let t = now.timeIntervalSinceReferenceDate
        let waited = now.timeIntervalSince(record.since)
        let k = min(max(waited / 25.0, 0), 1.0)
        let hot = heat && record.phase == .needsYou
        let color = hot ? Color(red: 1.0, green: 0.70 - 0.48 * k, blue: 0.16 + 0.06 * k) : Theme.color(record.phase)
        let d = hot ? size + 4 * CGFloat(k) : size
        let speed = hot ? 4 + 8 * k : Theme.pulse(record.phase)
        let opacity = speed == 0 ? (record.phase == .idle ? 0.4 : 1.0) : 0.45 + 0.55 * wave(t, speed)
        let count = satellites
        let fresh = react ? min(max(waited / 0.45, 0), 1) : 1
        let pop = record.phase == .done && fresh < 1 ? 1 + 0.6 * sin(Double.pi * fresh) : 1
        let shake = record.phase == .failed && fresh < 1 ? CGFloat(sin(fresh * Double.pi * 6) * 2.5 * (1 - fresh)) : 0

        for n in 0..<count {
            let a = t * 2.4 + Double(n) * 2 * Double.pi / Double(count)
            let type = record.subagentTypes[record.subagents[n]]
            let sx = cx + CGFloat(cos(a) * 8)
            let sy = cy + CGFloat(sin(a) * 8)
            let rect = CGRect(x: sx - 1.75, y: sy - 1.75, width: 3.5, height: 3.5)
            g.fill(Path(ellipseIn: rect), with: .color(Theme.color(TypePalette.slot(forSubagentType: type))))
        }

        let diameter = d * CGFloat(pop)
        let rect = CGRect(x: cx + shake - diameter / 2, y: cy - diameter / 2, width: diameter, height: diameter)
        g.fill(Path(ellipseIn: rect), with: .color(color.opacity(opacity)))
    }
}

struct PulseDot: View {
    let color: Color
    let speed: Double
    var size: CGFloat = 7

    var body: some View {
        if speed == 0 {
            Circle().fill(color).frame(width: size, height: size)
        } else {
            TimelineView(.periodic(from: .now, by: 1.0 / 15.0)) { ctx in
                Canvas { g, canvasSize in
                    let o = 0.35 + 0.65 * wave(ctx.date.timeIntervalSinceReferenceDate, speed)
                    let rect = CGRect(x: (canvasSize.width - size) / 2, y: (canvasSize.height - size) / 2,
                                      width: size, height: size)
                    g.fill(Path(ellipseIn: rect), with: .color(color.opacity(o)))
                }
            }
            .frame(width: size, height: size)
        }
    }
}
