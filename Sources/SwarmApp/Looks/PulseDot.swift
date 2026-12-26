import SwiftUI
import SwarmCore

/// One session: a dot coloured by phase, breathing at the phase's speed, subagents orbiting it.
struct SessionDot: View {
    let record: SessionRecord
    var orbit = true
    var heat = false
    var size: CGFloat = 6
    /// Pop when done, shake when failed, in the first moments after the change.
    var react = true

    var body: some View {
        TimelineView(.animation) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let waited = ctx.date.timeIntervalSince(record.since)
            let k = min(waited / 25.0, 1.0)
            let hot = heat && record.phase == .needsYou
            let color = hot ? Color(red: 1.0, green: 0.70 - 0.48 * k, blue: 0.16 + 0.06 * k) : Theme.color(record.phase)
            let d = hot ? size + 4 * CGFloat(k) : size
            let speed = hot ? 4 + 8 * k : Theme.pulse(record.phase)
            let opacity = speed == 0 ? (record.phase == .idle ? 0.4 : 1.0) : 0.45 + 0.55 * wave(t, speed)
            let satellites = orbit && record.phase != .idle ? min(record.subagents.count, 6) : 0
            let fresh = react ? min(max(waited / 0.45, 0), 1) : 1
            let pop = record.phase == .done && fresh < 1 ? 1 + 0.6 * sin(Double.pi * fresh) : 1
            let shake = record.phase == .failed && fresh < 1 ? CGFloat(sin(fresh * Double.pi * 6) * 2.5 * (1 - fresh)) : 0
            ZStack {
                ForEach(0..<satellites, id: \.self) { n in
                    let a = t * 2.4 + Double(n) * 2 * Double.pi / Double(satellites)
                    let type = record.subagentTypes[record.subagents[n]]
                    Circle().fill(Theme.color(TypePalette.slot(forSubagentType: type)))
                        .frame(width: 3.5, height: 3.5)
                        .offset(x: CGFloat(cos(a) * 8), y: CGFloat(sin(a) * 8))
                }
                Circle().fill(color).frame(width: d, height: d).opacity(opacity)
                    .scaleEffect(pop)
                    .offset(x: shake)
            }
            .frame(width: 12, height: 12)
        }
    }
}

struct PulseDot: View {
    let color: Color
    let speed: Double
    var size: CGFloat = 7

    var body: some View {
        TimelineView(.animation) { ctx in
            let o = speed == 0 ? 1.0 : 0.35 + 0.65 * wave(ctx.date.timeIntervalSinceReferenceDate, speed)
            Circle().fill(color).frame(width: size, height: size).opacity(o)
        }
    }
}
