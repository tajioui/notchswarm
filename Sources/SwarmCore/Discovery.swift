import Darwin
import Foundation

/// A running agent program, found by scanning processes (for sessions that haven't sent a hook event yet).
public struct AgentProcess: Equatable, Sendable {
    public var pid: Int32
    public var agent: Agent
    /// The process's own terminal; nil for daemons and headless runs.
    public var tty: String?
    public var cwd: String?
    public var started: Date
    public var appPath: String?
    /// Started by another agent (e.g. `claude -p` inside a session's shell): not a session of its own.
    public var underAnotherAgent: Bool

    public init(pid: Int32, agent: Agent, tty: String?, cwd: String?, started: Date, appPath: String?, underAnotherAgent: Bool) {
        self.pid = pid
        self.agent = agent
        self.tty = tty
        self.cwd = cwd
        self.started = started
        self.appPath = appPath
        self.underAnotherAgent = underAnotherAgent
    }
}

public enum ProcessScan {
    static func agent(forExecutable name: String) -> Agent? {
        switch name {
        case "claude": .claude
        case "codex": .codex
        case "antigravity", "agy": .agy
        default: nil
        }
    }

    /// Every running process whose executable is an agent.
    public static func agents() -> [AgentProcess] {
        let count = proc_listallpids(nil, 0)
        guard count > 0 else { return [] }
        var pids = [Int32](repeating: 0, count: Int(count) * 2 + 1024)
        let filled = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<Int32>.size))
        guard filled > 0 else { return [] }
        var out: [AgentProcess] = []
        for pid in pids.prefix(Int(filled)) where pid > 1 {
            guard let kind = agent(forExecutable: (ProcessTree.executablePath(pid) as NSString).lastPathComponent) else { continue }
            let chain = ProcessTree.chain(from: pid)
            guard let me = chain.first else { continue }
            let nested = chain.dropFirst().contains { agent(forExecutable: ($0.path as NSString).lastPathComponent) != nil }
            out.append(AgentProcess(pid: pid, agent: kind, tty: me.tty, cwd: cwd(of: pid), started: startTime(of: pid) ?? Date(),
                                    appPath: ProcessTree.pick(chain).appPath, underAnotherAgent: nested))
        }
        return out
    }

    public static func cwd(of pid: Int32) -> String? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        let path = withUnsafeBytes(of: info.pvi_cdir.vip_path) { raw in
            String(cString: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        }
        return path.isEmpty ? nil : path
    }

    static func startTime(of pid: Int32) -> Date? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0, size > 0 else { return nil }
        let t = info.kp_proc.p_un.__p_starttime
        return Date(timeIntervalSince1970: TimeInterval(t.tv_sec) + TimeInterval(t.tv_usec) / 1_000_000)
    }
}

extension SessionRecord {
    /// Found by the process scan rather than reported by a hook.
    public var isDiscovered: Bool { sessionID.hasPrefix("pid-") }
}

/// Idle placeholder sessions for agents running in a terminal that Swarm has no record of yet. A hook record with
/// the same agent process replaces its placeholder as soon as the session's first event arrives.
public func discoveredRecords(_ processes: [AgentProcess], known: [SessionRecord], firstSeen: [Int32: Date],
                              now: Date) -> [SessionRecord] {
    let knownPIDs = Set(known.compactMap(\.agentPID))
    return processes
        .filter { $0.tty != nil && !$0.underAnotherAgent && !knownPIDs.contains($0.pid) }
        .sorted { $0.started < $1.started }
        .map { p in
            var r = SessionRecord(agent: p.agent, sessionID: "pid-\(p.pid)", project: projectName(p.cwd), phase: .idle,
                                  created: p.started, since: firstSeen[p.pid] ?? now, updated: now)
            r.tty = p.tty
            r.agentPID = p.pid
            r.app = p.appPath.flatMap { Bundle(path: $0)?.bundleIdentifier }
            return r
        }
}
