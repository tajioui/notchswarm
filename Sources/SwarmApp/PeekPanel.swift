import SwiftUI
import SwarmCore

/// Hover panel: Sessions and Flow tabs.
struct PeekPanel: View {
    @ObservedObject var model: SwarmModel
    var onPick: (SessionRecord) -> Void

    var body: some View {
        VStack(spacing: 0) {
            header.frame(height: SwarmModel.peekHeaderHeight)
            if model.peekTab == .flow {
                FlowView(model: model)
            } else {
                PeekList(overview: model.overview, onPick: onPick, onSettings: { model.pickerOpen = true },
                         pointer: model.pointer, sparks: model.flow.sessions)
            }
        }
    }

    var header: some View {
        HStack(spacing: 4) {
            Tab(title: "Sessions", on: model.peekTab == .sessions, pointer: model.pointer) { model.peekTab = .sessions }
            Tab(title: "Flow", on: model.peekTab == .flow, pointer: model.pointer) { model.peekTab = .flow }
            Spacer()
            if model.peekTab == .flow {
                Tab(title: "1h", on: model.flowWindow <= 3600, pointer: model.pointer) { model.flowWindow = 3600 }
                Tab(title: "24h", on: model.flowWindow > 3600, pointer: model.pointer) { model.flowWindow = 86400 }
                Divider().frame(height: 12).overlay(Color.white.opacity(0.2)).padding(.horizontal, 4)
                Tab(title: "fresh", on: model.flowMeasure == .fresh, pointer: model.pointer) { model.flowMeasure = .fresh }
                Tab(title: "+ cache", on: model.flowMeasure == .all, pointer: model.pointer) { model.flowMeasure = .all }
            }
        }
        .padding(.horizontal, 14)
    }
}

/// A small text tab; the panel never becomes key, so hover comes from the pointer poll.
struct Tab: View {
    let title: String
    let on: Bool
    let pointer: CGPoint?
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Text(title)
            .font(.system(size: 11, weight: on ? .semibold : .regular, design: .rounded))
            .foregroundColor(.white.opacity(on ? 0.95 : hover ? 0.75 : 0.45))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(Color.white.opacity(on ? 0.14 : hover ? 0.07 : 0)))
            .contentShape(Capsule())
            .onTapGesture(perform: action)
            .pointerHover(pointer) { hover = $0 }
    }
}

/// Hover: one row per session. Folder, agent, state in words, time in state, tool, subagents. Never prompt text.
struct PeekList: View {
    let overview: Overview
    var onPick: (SessionRecord) -> Void = { _ in }
    var onSettings: () -> Void = {}
    var pointer: CGPoint?
    var sparks: [String: [Int]] = [:]

    static let width: CGFloat = 430
    static let rowHeight: CGFloat = 30

    static func height(_ overview: Overview) -> CGFloat {
        CGFloat(overview.all.count) * rowHeight + 12 + 22
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(overview.all, id: \.key) { r in
                PeekRow(record: r, pointer: pointer, spark: sparks[r.key] ?? []).frame(height: Self.rowHeight)
                    .contentShape(Rectangle())
                    .onTapGesture { onPick(r) }
            }
            HStack {
                Spacer()
                Button(action: onSettings) {
                    Label("Looks & settings", systemImage: "gearshape").labelStyle(.titleAndIcon)
                }
                .buttonStyle(.plain)
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.45))
            }
            .frame(height: 22)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
    }
}

struct PeekRow: View {
    let record: SessionRecord
    let pointer: CGPoint?
    var spark: [Int] = []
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
                Sparkline(values: spark).frame(width: 34, height: 12)
                Text(Self.rate(spark)).monospacedDigit().foregroundColor(.white.opacity(0.45)).lineLimit(1)
                    .frame(width: 56, alignment: .trailing)
                Text(Self.age(ctx.date.timeIntervalSince(record.since)))
                    .monospacedDigit().foregroundColor(.white.opacity(0.45))
                    .frame(width: 30, alignment: .trailing)
            }
            .font(.system(size: 12, design: .rounded))
            .padding(.horizontal, 8)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(hover ? 0.09 : 0)))
            .pointerHover(pointer) { hover = $0 }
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

    /// Tokens per minute over the last five full minutes.
    static func rate(_ spark: [Int]) -> String {
        let full = spark.dropLast().suffix(5)
        let perMinute = full.isEmpty ? 0 : full.reduce(0, +) / full.count
        return perMinute == 0 ? "–" : "\(TokenText.short(perMinute))/m"
    }

    static func age(_ s: TimeInterval) -> String {
        let s = max(0, Int(s))
        if s < 60 { return "\(s)s" }
        if s < 3600 { return "\(s / 60)m" }
        return "\(s / 3600)h"
    }
}
