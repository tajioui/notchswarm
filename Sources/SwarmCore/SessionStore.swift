import Foundation

/// One JSON file per session in a folder, updated under a per-session file lock.
public struct SessionStore: Sendable {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// `~/Library/Application Support/Swarm/sessions`, or `SWARM_STATE_DIR` when set.
    public static var standard: SessionStore {
        if let dir = ProcessInfo.processInfo.environment["SWARM_STATE_DIR"], !dir.isEmpty {
            return SessionStore(directory: URL(fileURLWithPath: dir, isDirectory: true))
        }
        return SessionStore(directory: Paths.support.appendingPathComponent("sessions", isDirectory: true))
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .secondsSince1970
        e.outputFormatting = [.sortedKeys]
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        return d
    }()

    public func fileURL(agent: Agent, sessionID: String) -> URL {
        let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        let safe = String(sessionID.map { allowed.contains($0) ? $0 : "_" })
        return directory.appendingPathComponent("\(agent.rawValue)-\(safe).json")
    }

    /// Reads the session, applies `body`, writes the result atomically, or deletes the session when `body` returns nil.
    public func update(agent: Agent, sessionID: String, _ body: (SessionRecord?) -> SessionRecord?) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = fileURL(agent: agent, sessionID: sessionID)
        let lockPath = file.path + ".lock"
        let fd = open(lockPath, O_CREAT | O_RDWR, 0o600)
        guard fd >= 0 else { throw CocoaError(.fileWriteNoPermission) }
        defer { close(fd) }
        guard flock(fd, LOCK_EX) == 0 else { throw CocoaError(.fileLocking) }
        defer { flock(fd, LOCK_UN) }

        let old = (try? Data(contentsOf: file)).flatMap { try? Self.decoder.decode(SessionRecord.self, from: $0) }
        guard let new = body(old) else {
            unlink(file.path)
            unlink(lockPath)
            return
        }
        let data = try Self.encoder.encode(new)
        let tmp = directory.appendingPathComponent(".\(file.lastPathComponent).\(getpid()).\(UUID().uuidString).tmp")
        try data.write(to: tmp)
        guard rename(tmp.path, file.path) == 0 else {
            unlink(tmp.path)
            throw CocoaError(.fileWriteUnknown)
        }
    }

    /// Every readable session; unreadable files are skipped.
    public func loadAll() -> [SessionRecord] {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else { return [] }
        return names.filter { $0.hasSuffix(".json") && !$0.hasPrefix(".") }.compactMap { name in
            let url = directory.appendingPathComponent(name)
            return (try? Data(contentsOf: url)).flatMap { try? Self.decoder.decode(SessionRecord.self, from: $0) }
        }
    }

    /// Removes sessions whose agent process is gone, superseded Antigravity conversations on the same PID/TTY,
    /// or sessions that have no pid and saw no event for 6 hours.
    @discardableResult
    public func prune(isAlive: (Int32) -> Bool, now: Date) -> Int {
        let currentAll = loadAll()
        let superseded = Self.supersededAgyKeys(in: currentAll)
        func stale(_ r: SessionRecord) -> Bool {
            if superseded.contains(r.key) { return true }
            if let pid = r.agentPID { return !isAlive(pid) }
            return now.timeIntervalSince(r.updated) > 6 * 3600
        }
        var removed = 0
        for r in currentAll where stale(r) {
            var gone = false
            try? update(agent: r.agent, sessionID: r.sessionID) { current in
                guard let current, !stale(current) else { gone = true; return nil }
                return current
            }
            if gone { removed += 1 }
        }
        return removed
    }

    /// Antigravity runs multiple conversations sequentially in one CLI process and has no SessionEnd hook.
    /// Older finished/idle Antigravity sessions sharing a PID (or TTY) with a newer one are superseded.
    public static func supersededAgyKeys(in records: [SessionRecord]) -> Set<String> {
        var groups: [String: [SessionRecord]] = [:]
        for r in records where r.agent == .agy {
            let groupKey: String?
            if let pid = r.agentPID {
                groupKey = "pid:\(pid)"
            } else if let tty = r.tty {
                groupKey = "tty:\(tty)"
            } else {
                groupKey = nil
            }
            if let groupKey { groups[groupKey, default: []].append(r) }
        }
        var drop: Set<String> = []
        for list in groups.values where list.count > 1 {
            guard let newest = list.max(by: { ($0.updated, $0.created) < ($1.updated, $1.created) }) else { continue }
            for r in list where r.key != newest.key {
                if !r.phase.isWorking && r.phase != .needsYou {
                    drop.insert(r.key)
                }
            }
        }
        return drop
    }

    /// True when a process with this pid exists.
    public static func processExists(_ pid: Int32) -> Bool {
        kill(pid, 0) == 0 || errno == EPERM
    }
}
