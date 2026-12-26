import SwiftUI
import SwarmCore

/// The Flow tab: tokens in the window, then trickle bars from projects to agents to models.
struct FlowView: View {
    @ObservedObject var model: SwarmModel
    @State private var hovered: [String]?

    static let height: CGFloat = 156
    static let rowHeight: CGFloat = 18
    static let rowGap: CGFloat = 3
    static let barsWidth: CGFloat = 406

    var body: some View {
        let flow = model.flow
        let blocks = trickleLayout(flow.tree, width: Self.barsWidth)
        VStack(alignment: .leading, spacing: 8) {
            headline(flow)
            if blocks.isEmpty {
                Text(model.flowWindow > 3600 ? "No tokens in the last 24 hours yet." : "No tokens in the last hour yet.")
                    .font(.system(size: 11)).foregroundColor(.white.opacity(0.45))
                    .frame(width: Self.barsWidth, height: Self.rowHeight * 3 + Self.rowGap * 2, alignment: .center)
            } else {
                bars(blocks, active: flow.active)
            }
            legend(blocks)
            detail(blocks, total: flow.total)
        }
        .frame(width: Self.barsWidth, height: Self.height - 12, alignment: .top)
        .padding(.horizontal, 12)
    }

    @ViewBuilder func headline(_ flow: FlowSnapshot) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 8) {
            Text(TokenText.short(flow.total)).font(.system(size: 24, weight: .semibold, design: .rounded))
                .foregroundColor(.white).monospacedDigit()
            Text("\(model.flowMeasure == .fresh ? "fresh tokens" : "tokens incl. cache") · \(model.flowWindow > 3600 ? "24 hours" : "last hour")")
                .font(.system(size: 11)).foregroundColor(.white.opacity(0.5))
            Spacer(minLength: 8)
            Sparkline(values: flow.series).frame(width: 150, height: 22)
        }
        .frame(height: 30)
    }

    func bars(_ blocks: [TrickleBlock], active: Set<[String]>) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(blocks, id: \.path) { b in
                block(b).offset(x: b.x, y: CGFloat(b.row) * (Self.rowHeight + Self.rowGap))
            }
            Particles(blocks: blocks.filter { $0.row == 2 && active.contains($0.path) }, rowHeight: Self.rowHeight, gap: Self.rowGap)
                .allowsHitTesting(false)
        }
        .frame(width: Self.barsWidth, height: Self.rowHeight * 3 + Self.rowGap * 2, alignment: .topLeading)
    }

    func fill(_ b: TrickleBlock) -> Color {
        b.row == 1 ? Theme.color(TypePalette.slot(forLayer: b.path[1])) : Color.white.opacity(b.row == 0 ? 0.20 : 0.11)
    }

    func label(_ b: TrickleBlock) -> String {
        switch b.row {
        case 0: b.path[0]
        case 1: TokenText.layer(b.path[1])
        default: TokenText.model(b.path[2])
        }
    }

    func block(_ b: TrickleBlock) -> some View {
        let lit = hovered.map { b.path.starts(with: $0) || $0.starts(with: b.path) } ?? true
        let text = label(b)
        let fits = CGFloat(text.count) * 6.2 + 10 < b.width
        let ink: Color = b.row == 1 && TypePalette.slot(forLayer: b.path[1]) == .agent ? .black : .white
        return RoundedRectangle(cornerRadius: 4)
            .fill(fill(b))
            .opacity(lit ? 1 : 0.28)
            .overlay(alignment: .leading) {
                if fits {
                    Text(text).font(.system(size: 10, weight: .medium, design: .rounded)).lineLimit(1)
                        .foregroundColor(ink.opacity(lit ? 0.92 : 0.4)).padding(.leading, 5)
                }
            }
            .frame(width: max(b.width, 1), height: Self.rowHeight)
            .pointerHover(model.pointer) { inside in
                if inside { hovered = b.path } else if hovered == b.path { hovered = nil }
            }
    }

    /// Swatches for the agent kinds that carry a colour, so the orbit's colours read the same here.
    @ViewBuilder func legend(_ blocks: [TrickleBlock]) -> some View {
        let order: [(TypePalette.Slot, String)] = [(.explore, "Explore"), (.plan, "Plan"), (.general, "general"),
                                                   (.otherSubagent, "other subagents"), (.agent, "Claude · Codex · Antigravity")]
        let present = Set(blocks.filter { $0.row == 1 }.map { TypePalette.slot(forLayer: $0.path[1]) })
        HStack(spacing: 10) {
            ForEach(order.filter { present.contains($0.0) }, id: \.1) { slot, name in
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2).fill(Theme.color(slot)).frame(width: 8, height: 8)
                    Text(name)
                }
            }
        }
        .font(.system(size: 10)).foregroundColor(.white.opacity(0.55))
        .frame(height: 14)
    }

    @ViewBuilder func detail(_ blocks: [TrickleBlock], total: Int) -> some View {
        if let path = hovered, let b = blocks.first(where: { $0.path == path }), total > 0 {
            let names = b.path.enumerated().map { i, n in i == 1 ? TokenText.layer(n) : i == 2 ? TokenText.model(n) : n }
            Text("\(names.joined(separator: " › "))   \(TokenText.short(b.value)) · \(Int((Double(b.value) / Double(total) * 100).rounded()))%")
                .font(.system(size: 11, design: .rounded)).foregroundColor(.white.opacity(0.85)).monospacedDigit()
                .frame(height: 16)
        } else {
            Text(blocks.isEmpty ? " " : "Point at a block for its numbers.")
                .font(.system(size: 11)).foregroundColor(.white.opacity(0.35)).frame(height: 16)
        }
    }
}

/// Small dots falling through the rows above each model block that used tokens in the last two minutes.
struct Particles: View {
    let blocks: [TrickleBlock]
    let rowHeight: CGFloat
    let gap: CGFloat

    var body: some View {
        TimelineView(.animation(paused: blocks.isEmpty)) { ctx in
            Canvas { g, size in
                let t = ctx.date.timeIntervalSinceReferenceDate
                for (i, b) in blocks.enumerated() {
                    for k in 0..<2 {
                        let phase = (t / 1.6 + Double(i) * 0.37 + Double(k) * 0.5).truncatingRemainder(dividingBy: 1)
                        let x = b.x + b.width * (0.3 + 0.4 * Double(k))
                        let y = phase * Double(size.height)
                        let fade = sin(Double.pi * phase)
                        g.fill(Path(ellipseIn: CGRect(x: x - 1, y: y - 1, width: 2, height: 2)),
                               with: .color(.white.opacity(0.55 * fade)))
                    }
                }
            }
        }
    }
}
