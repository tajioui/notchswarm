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
                PeekList(overview: model.overview,
                         contexts: model.contexts,
                         hotkeyEnabled: model.prefs.hotkey,
                         onPick: onPick,
                         onDismiss: { model.markSeen($0) },
                         onDismissAll: { model.dismissAllDone() },
                         onSettings: { model.pickerOpen = true },
                         pointer: model.pointer,
                         sparks: model.flow.sessions)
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

/// Hover: one row per session. Folder, agent, state, time, tokens/min, plus an in-memory 1-line summary.
struct PeekList: View {
    let overview: Overview
    var contexts: [String: SessionContext] = [:]
    var hotkeyEnabled: Bool = true
    var onPick: (SessionRecord) -> Void = { _ in }
    var onDismiss: (SessionRecord) -> Void = { _ in }
    var onDismissAll: () -> Void = {}
    var onSettings: () -> Void = {}
    var pointer: CGPoint?
    var sparks: [String: [Int]] = [:]

    static let width: CGFloat = 468
    static let compactRowHeight: CGFloat = 30
    static let richRowHeight: CGFloat = 44

    static func rowHeight(for record: SessionRecord, contexts: [String: SessionContext]) -> CGFloat {
        contexts[record.key]?.line(for: record.phase) != nil ? richRowHeight : compactRowHeight
    }

    static func height(_ overview: Overview, contexts: [String: SessionContext] = [:]) -> CGFloat {
        let rows = overview.all.reduce(CGFloat(0)) { $0 + rowHeight(for: $1, contexts: contexts) }
        return min(rows, 340) + 12 + 24
    }

    private var duplicateProjects: Set<String> {
        var counts: [String: Int] = [:]
        for r in overview.all { counts[r.project, default: 0] += 1 }
        return Set(counts.filter { $0.value > 1 }.keys)
    }

    private var hasDismissable: Bool {
        overview.all.contains { $0.phase == .done || $0.phase == .failed }
    }

    var body: some View {
        let dupes = duplicateProjects
        VStack(spacing: 0) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    ForEach(overview.all, id: \.key) { r in
                        let ctx = contexts[r.key]
                        let line = ctx?.line(for: r.phase)
                        let tag = dupes.contains(r.project) ? shortTag(for: r, branch: ctx?.branch) : nil
                        PeekRow(record: r,
                                summary: line,
                                tag: tag,
                                pointer: pointer,
                                spark: sparks[r.key] ?? [],
                                onDismiss: (r.phase == .done || r.phase == .failed) ? { onDismiss(r) } : nil)
                            .frame(height: line != nil ? Self.richRowHeight : Self.compactRowHeight)
                            .contentShape(Rectangle())
                            .onTapGesture { onPick(r) }
                    }
                }
            }
            .frame(maxHeight: 340)

            HStack(spacing: 12) {
                if hotkeyEnabled {
                    Text("⌃⌥J next")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.35))
                }
                if hasDismissable {
                    Button(action: onDismissAll) {
                        Text("Clear done")
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, design: .rounded))
                    .foregroundColor(.white.opacity(0.55))
                }
                Spacer()
                Button(action: onSettings) {
                    Label("Looks & settings", systemImage: "gearshape").labelStyle(.titleAndIcon)
                }
                .buttonStyle(.plain)
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.45))
            }
            .frame(height: 24)
            .padding(.horizontal, 4)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
    }

    private func shortTag(for r: SessionRecord, branch: String?) -> String? {
        if let tty = r.tty?.replacingOccurrences(of: "/dev/tty", with: ""), !tty.isEmpty {
            return tty
        }
        if let branch, !branch.isEmpty { return branch }
        return nil
    }
}

struct PeekRow: View {
    let record: SessionRecord
    var summary: String? = nil
    var tag: String? = nil
    let pointer: CGPoint?
    var spark: [Int] = []
    var onDismiss: (() -> Void)? = nil
    @State private var hover = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    SessionDot(record: record, orbit: false, react: false)
                    Text(record.project).fontWeight(.semibold).foregroundColor(.white).lineLimit(1)
                    Text(record.agent.label).foregroundColor(.white.opacity(0.45)).lineLimit(1)
                    if let tag {
                        Text(tag)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(.white.opacity(0.35))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    Text(Self.words(record)).foregroundColor(Theme.color(record.phase)).lineLimit(1)
                    if !record.subagents.isEmpty {
                        Text("+\(record.subagents.count)").foregroundColor(.white.opacity(0.55))
                    }
                    Sparkline(values: spark).frame(width: 30, height: 11)
                    Text(Self.rate(spark)).monospacedDigit().foregroundColor(.white.opacity(0.45)).lineLimit(1)
                        .frame(width: 50, alignment: .trailing)
                    if let onDismiss, hover {
                        Button(action: onDismiss) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundColor(.white.opacity(0.65))
                        }
                        .buttonStyle(.plain)
                        .frame(width: 28, alignment: .trailing)
                    } else {
                        Text(Self.age(ctx.date.timeIntervalSince(record.since)))
                            .monospacedDigit().foregroundColor(.white.opacity(0.45))
                            .frame(width: 28, alignment: .trailing)
                    }
                }
                if let summary {
                    Text(summary)
                        .font(.system(size: 11, design: .rounded))
                        .foregroundColor(.white.opacity(record.phase == .done || record.phase == .failed ? 0.72 : 0.48))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .padding(.leading, 19)
                }
            }
            .font(.system(size: 12, design: .rounded))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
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
