import Foundation

public enum MomentKind: Equatable, Sendable {
    case needsYou, done, failed
}

/// Something worth a brief animation: a session started waiting on you, finished, or failed.
public struct Moment: Equatable, Sendable {
    public var kind: MomentKind
    /// "<agent>-<sessionID>", to find the session again.
    public var sessionKey: String
    public var project: String
    /// One line for the drop-down banner.
    public var text: String

    public init(kind: MomentKind, sessionKey: String, project: String, text: String) {
        self.kind = kind
        self.sessionKey = sessionKey
        self.project = project
        self.text = text
    }
}

extension SessionRecord {
    public var key: String { "\(agent.rawValue)-\(sessionID)" }
}

/// The moments between two frames: sessions that changed into needs you, done or failed.
public func moments(from old: Overview, to new: Overview) -> [Moment] {
    let before = Dictionary(old.all.map { ($0.key, $0.phase) }, uniquingKeysWith: { a, _ in a })
    return new.all.compactMap { r in
        guard before[r.key] != r.phase else { return nil }
        switch r.phase {
        case .needsYou:
            let tool = r.tool.map { $0.components(separatedBy: "__").last ?? $0 }
            return Moment(kind: .needsYou, sessionKey: r.key, project: r.project,
                          text: tool.map { "asks to use \($0)" } ?? "wants your answer")
        case .done:
            return Moment(kind: .done, sessionKey: r.key, project: r.project, text: "done")
        case .failed:
            return Moment(kind: .failed, sessionKey: r.key, project: r.project, text: "failed")
        default:
            return nil
        }
    }
}

extension Overview {
    /// True while the session still waits on the person; a drop-down about it is stale otherwise.
    public func isWaiting(key: String) -> Bool {
        all.contains { $0.key == key && $0.phase == .needsYou }
    }
}
