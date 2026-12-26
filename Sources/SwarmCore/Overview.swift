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

/// Seconds a done or failed session keeps its colour before fading to idle when `stickyDone` is off.
public let settleSeconds: TimeInterval = 8
/// Safety expiry for sticky done/failed sessions so abandoned tabs don't stay lit forever.
public let stickyDoneExpiry: TimeInterval = 4 * 3600

/// The phase to draw: done and failed fade to idle once acknowledged (`seenAt >= since`) or after the timeout.
public func displayPhase(_ r: SessionRecord, now: Date, stickyDone: Bool = false, seenAt: Date? = nil) -> Phase {
    guard r.phase == .done || r.phase == .failed else { return r.phase }
    if let seenAt, seenAt >= r.since { return .idle }
    let timeout = stickyDone ? stickyDoneExpiry : settleSeconds
    if now.timeIntervalSince(r.since) > timeout { return .idle }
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
    public init(records: [SessionRecord], now: Date, limit: Int = Overview.maxDots,
                stickyDone: Bool = false, seen: [String: Date] = [:]) {
        let faded = records.map { r -> SessionRecord in
            var r = r
            r.phase = displayPhase(r, now: now, stickyDone: stickyDone, seenAt: seen[r.key])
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

    /// The earliest session in a given phase (e.g. oldest unseen `.failed` or `.done`).
    public func oldest(_ phase: Phase) -> SessionRecord? {
        all.filter { $0.phase == phase }.min { $0.since < $1.since }
    }
}

extension Overview {
    /// Where a click on the notch or the jump hotkey goes:
    /// waiting on you → failed → finished (unseen) → most recently active session.
    public func jumpTarget() -> SessionRecord? {
        oldestNeedsYou()
            ?? oldest(.failed)
            ?? oldest(.done)
            ?? all.filter { $0.phase != .idle }.max { $0.since < $1.since }
    }
}
