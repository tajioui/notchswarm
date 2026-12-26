import Darwin
import Foundation

public struct ProcessLink: Equatable, Sendable {
    public var pid: Int32
    public var path: String
    public var tty: String?

    public init(pid: Int32, path: String, tty: String?) {
        self.pid = pid
        self.path = path
        self.tty = tty
    }
}

public enum ProcessTree {
    static let agentNames: Set<String> = ["claude", "codex", "antigravity", "agy"]

    /// The process and its ancestors, nearest first, stopping before launchd (max 20).
    public static func chain(from pid: Int32) -> [ProcessLink] {
        var links: [ProcessLink] = []
        var current = pid
        while links.count < 20, current > 1 {
            var info = kinfo_proc()
            var size = MemoryLayout<kinfo_proc>.stride
            var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, current]
            guard sysctl(&mib, 4, &info, &size, nil, 0) == 0, size > 0 else { break }
            var buffer = [CChar](repeating: 0, count: 4096)
            let length = proc_pidpath(current, &buffer, UInt32(buffer.count))
            let path = length > 0 ? String(cString: buffer) : ""
            var tty: String?
            let dev = info.kp_eproc.e_tdev
            if dev != -1, let name = devname(dev, S_IFCHR) {
                tty = "/dev/" + String(cString: name)
            }
            links.append(ProcessLink(pid: current, path: path, tty: tty))
            let parent = info.kp_eproc.e_ppid
            if parent == current { break }
            current = parent
        }
        return links
    }

    /// The agent process, its terminal, and the outermost app bundle above it.
    public static func pick(_ chain: [ProcessLink]) -> (tty: String?, appPath: String?, agentPID: Int32?) {
        func isAgent(_ link: ProcessLink) -> Bool { agentNames.contains((link.path as NSString).lastPathComponent) }
        func bundlePath(_ link: ProcessLink) -> String? {
            guard !isAgent(link), link.path.contains(".app/Contents/MacOS/"),
                  let range = link.path.range(of: ".app/") else { return nil }
            return String(link.path[..<range.lowerBound]) + ".app"
        }
        let start = chain.firstIndex(where: isAgent)
        let fromAgent = start.map { Array(chain[$0...]) } ?? chain
        let above = start.map { Array(chain[($0 + 1)...]) } ?? chain
        return (tty: fromAgent.first { $0.tty != nil }?.tty,
                appPath: above.lazy.compactMap(bundlePath).first,
                agentPID: start.map { chain[$0].pid })
    }
}
