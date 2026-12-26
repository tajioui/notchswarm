import SwiftUI
import SwarmCore

/// Hover: one row per session. Folder, agent, state in words, time in state, tool, subagents. Never prompt text.
struct PeekList: View {
    let overview: Overview
    var onPick: (SessionRecord) -> Void = { _ in }

    static let width: CGFloat = 430
    static let rowHeight: CGFloat = 30

    static func height(_ overview: Overview) -> CGFloat {
        CGFloat(overview.all.count) * rowHeight + 12
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(overview.all, id: \.key) { r in
                PeekRow(record: r).frame(height: Self.rowHeight)
                    .contentShape(Rectangle())
                    .onTapGesture { onPick(r) }
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
    }
}

struct PeekRow: View {
    let record: SessionRecord
    @State private var hover = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            HStack(spacing: 8) {
                SessionDot(record: record, orbit: false, react: false)
                Text(record.project).fontWeight(.semibold).foregroundColor(.white).lineLimit(1)
                Text(record.agent.label).foregroundColor(.white.opacity(0.45))
                Spacer(minLength: 8)
                Text(Self.words(record)).foregroundColor(Theme.color(record.phase)).lineLimit(1)
                if !record.subagents.isEmpty {
                    Text("+\(record.subagents.count)").foregroundColor(.white.opacity(0.55))
                }
                Text(Self.age(ctx.date.timeIntervalSince(record.since)))
                    .monospacedDigit().foregroundColor(.white.opacity(0.45))
                    .frame(width: 44, alignment: .trailing)
            }
            .font(.system(size: 12, design: .rounded))
            .padding(.horizontal, 8)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(hover ? 0.09 : 0)))
            .onHover { hover = $0 }
        }
    }

    static func words(_ r: SessionRecord) -> String {
        switch r.phase {
        case .thinking: "thinking"
        case .tool: r.tool.map { $0.components(separatedBy: "__").last ?? $0 } ?? "working"
        case .needsYou: "needs you"
        case .done: "done"
        case .failed: "failed"
        case .idle: "idle"
        }
    }

    static func age(_ s: TimeInterval) -> String {
        let s = max(0, Int(s))
        if s < 60 { return "\(s)s" }
        if s < 3600 { return "\(s / 60)m" }
        return "\(s / 3600)h"
    }
}
