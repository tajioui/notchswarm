import Foundation

/// Which tokens count: fresh input + output, or everything including cache reads and writes.
public enum TokenMeasure: String, Codable, Sendable {
    case fresh, all
}

/// One level of the token flow: a project, an agent layer or a model, with its children.
public struct FlowNode: Equatable, Sendable {
    public var name: String
    public var value: Int
    public var children: [FlowNode]

    public init(name: String, value: Int, children: [FlowNode]) {
        self.name = name
        self.value = value
        self.children = children
    }
}

/// Token counts in minute buckets for the last 24 hours. Holds numbers, project, layer and model names only.
public struct TokenLedger: Codable, Equatable, Sendable {
    struct Bucket: Codable, Equatable, Sendable {
        var minute: Int
        var sessionKey: String
        var project: String
        var layer: String
        var model: String
        var input = 0, output = 0, cacheRead = 0, cacheWrite = 0

        func value(_ measure: TokenMeasure) -> Int {
            measure == .fresh ? input + output : input + output + cacheRead + cacheWrite
        }
    }

    public static let keep: TimeInterval = 86400
    /// Most children shown per level (projects, layers per project, models per layer); the rest fold into "other".
    public static let fold = [5, 4, 3]

    private var buckets: [String: Bucket] = [:]

    public init() {}

    public var bucketCount: Int { buckets.count }

    static func minute(_ date: Date) -> Int { Int((date.timeIntervalSince1970 / 60).rounded(.down)) }

    public mutating func add(_ entries: [TokenEntry]) {
        for e in entries {
            let m = Self.minute(e.time)
            let key = "\(m)|\(e.sessionKey)|\(e.project)|\(e.layer)|\(e.model)"
            var b = buckets[key] ?? Bucket(minute: m, sessionKey: e.sessionKey, project: e.project, layer: e.layer, model: e.model)
            b.input += e.input
            b.output += e.output
            b.cacheRead += e.cacheRead
            b.cacheWrite += e.cacheWrite
            buckets[key] = b
        }
    }

    public mutating func prune(now: Date) {
        let oldest = Self.minute(now.addingTimeInterval(-Self.keep))
        buckets = buckets.filter { $0.value.minute > oldest }
    }

    /// Buckets whose minute overlaps the window ending at `now`.
    private func inWindow(_ window: TimeInterval, now: Date) -> [Bucket] {
        let current = Self.minute(now)
        let count = max(Int((window / 60).rounded(.up)), 1)
        return buckets.values.filter { $0.minute > current - count && $0.minute <= current }
    }

    public func total(window: TimeInterval, measure: TokenMeasure, now: Date) -> Int {
        inWindow(window, now: now).reduce(0) { $0 + $1.value(measure) }
    }

    /// One value per minute, oldest first; the last is the current minute.
    public func perMinute(window: TimeInterval, measure: TokenMeasure, now: Date, sessionKey: String? = nil) -> [Int] {
        let current = Self.minute(now)
        let count = max(Int((window / 60).rounded(.up)), 1)
        var series = Array(repeating: 0, count: count)
        for b in inWindow(window, now: now) where sessionKey == nil || b.sessionKey == sessionKey {
            series[count - 1 - (current - b.minute)] += b.value(measure)
        }
        return series
    }

    /// Projects → agent layers → models, largest first, folded per level, zero values dropped.
    public func tree(window: TimeInterval, measure: TokenMeasure, now: Date) -> FlowNode {
        var nested: [String: [String: [String: Int]]] = [:]
        for b in inWindow(window, now: now) {
            let v = b.value(measure)
            guard v > 0 else { continue }
            nested[b.project, default: [:]][b.layer, default: [:]][b.model, default: 0] += v
        }
        let projects = nested.map { project, layers in
            FlowNode(name: project, value: 0, children: layers.map { layer, models in
                FlowNode(name: layer, value: 0, children: models.map { FlowNode(name: $0.key, value: $0.value, children: []) })
            })
        }
        return Self.shape(FlowNode(name: "all", value: 0, children: projects), depth: 0)
    }

    /// Sums values bottom-up, sorts children by value (name breaks ties), folds the tail into "other".
    static func shape(_ node: FlowNode, depth: Int) -> FlowNode {
        guard !node.children.isEmpty else { return node }
        var kids = node.children.map { shape($0, depth: depth + 1) }
        kids.sort { $0.value != $1.value ? $0.value > $1.value : $0.name < $1.name }
        let limit = depth < fold.count ? fold[depth] : Int.max
        if kids.count > limit {
            let tail = kids[(limit - 1)...]
            kids = Array(kids[..<(limit - 1)]) + [shape(merge(Array(tail), name: "other"), depth: depth + 1)]
        }
        return FlowNode(name: node.name, value: kids.reduce(0) { $0 + $1.value }, children: kids)
    }

    /// Merges nodes into one named node: leaf values add up, children with the same name merge recursively.
    static func merge(_ nodes: [FlowNode], name: String) -> FlowNode {
        let leaves = nodes.filter { $0.children.isEmpty }.reduce(0) { $0 + $1.value }
        let groups = Dictionary(grouping: nodes.flatMap(\.children), by: \.name)
        return FlowNode(name: name, value: leaves, children: groups.map { merge($0.value, name: $0.key) })
    }

    public func save(to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        try encoder.encode(self).write(to: url, options: .atomic)
    }

    public static func load(from url: URL) -> TokenLedger {
        guard let data = try? Data(contentsOf: url), let ledger = try? JSONDecoder().decode(TokenLedger.self, from: data) else {
            return TokenLedger()
        }
        return ledger
    }
}
