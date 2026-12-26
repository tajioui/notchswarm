import Foundation

extension Phase {
    /// Higher = more urgent.
    public var rank: Int {
        switch self {
        case .needsYou: 5
        case .failed: 4
        case .tool: 3
        case .thinking: 2
        case .done: 1
        case .idle: 0
        }
    }

    public var isWorking: Bool { self == .thinking || self == .tool }
}

/// Seconds a done or failed session keeps its colour before fading to idle.
public let settleSeconds: TimeInterval = 8

/// The phase to draw: done and failed fade to idle after `settleSeconds`.
public func displayPhase(_ r: SessionRecord, now: Date) -> Phase {
    if (r.phase == .done || r.phase == .failed) && now.timeIntervalSince(r.since) > settleSeconds { return .idle }
    return r.phase
}

/// Everything the notch needs to draw one frame.
public struct Overview: Equatable, Sendable {
    public static let maxDots = 8

    /// Shown sessions: the ones that aren't idle (at most `limit`), in creation order, phases already faded.
    /// Idle sessions stay in `all` (the hover list) but leave the notch.
    public var sessions: [SessionRecord]
    public var visible: Bool
    public var working: Int
    public var needsYou: Int
    public var done: Int
    public var top: Phase
    /// Sessions that aren't idle.
    public var active: Int
    /// Active sessions that didn't fit.
    public var overflow: Int
    /// Every session, shown or not, in creation order, phases already faded.
    public private(set) var all: [SessionRecord]

    public static let empty = Overview(records: [], now: Date())

    /// `limit`: the most dots to show (fewer when the notch is narrow); the rest count as overflow.
    public init(records: [SessionRecord], now: Date, limit: Int = Overview.maxDots) {
        let faded = records.map { r -> SessionRecord in
            var r = r
            r.phase = displayPhase(r, now: now)
            return r
        }
        let byCreation = faded.sorted { ($0.created, $0.sessionID) < ($1.created, $1.sessionID) }
        // Keep the most urgent sessions when there are too many, then show them in creation order.
        let kept = Set(byCreation.enumerated()
            .filter { $0.element.phase != .idle }
            .sorted { ($0.element.phase.rank, -$0.offset) > ($1.element.phase.rank, -$1.offset) }
            .prefix(max(0, min(limit, Self.maxDots))).map(\.offset))
        all = byCreation
        sessions = byCreation.enumerated().filter { kept.contains($0.offset) }.map(\.element)
        active = byCreation.filter { $0.phase != .idle }.count
        overflow = active - sessions.count
        visible = faded.contains { $0.phase != .idle }
        working = faded.filter { $0.phase.isWorking }.count
        needsYou = faded.filter { $0.phase == .needsYou }.count
        done = faded.filter { $0.phase == .done }.count
        top = faded.map(\.phase).max { $0.rank < $1.rank } ?? .idle
    }

    /// The session that has waited on the person the longest.
    public func oldestNeedsYou() -> SessionRecord? {
        all.filter { $0.phase == .needsYou }.min { $0.since < $1.since }
    }
}

extension Overview {
    /// Where a click on the notch goes: the session waiting longest, else the one that changed last.
    public func jumpTarget() -> SessionRecord? {
        oldestNeedsYou() ?? all.filter { $0.phase != .idle }.max { $0.since < $1.since }
    }
}
