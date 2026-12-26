/// One block of the trickle bars: row 0 projects, row 1 agent layers, row 2 models.
public struct TrickleBlock: Equatable, Sendable {
    public var row: Int
    /// Names from the project down, e.g. ["webapp", "Explore", "haiku"].
    public var path: [String]
    public var x: Double
    public var width: Double
    public var value: Int
}

/// Lays a flow tree out as nested bars: each node's width is its share of its parent's, children sit inside
/// their parent's span, siblings keep `gap` between them unless the parent is too narrow for gaps.
public func trickleLayout(_ root: FlowNode, width: Double, gap: Double = 2) -> [TrickleBlock] {
    var out: [TrickleBlock] = []
    func place(_ node: FlowNode, path: [String], row: Int, x: Double, span: Double) {
        let kids = node.children.filter { $0.value > 0 }
        let total = kids.reduce(0) { $0 + $1.value }
        guard total > 0, row < 3 else { return }
        let gaps = Double(kids.count - 1)
        let g = span > gap * gaps * 2 ? gap : 0
        let available = span - g * gaps
        var cursor = x
        for kid in kids {
            let w = available * Double(kid.value) / Double(total)
            let p = path + [kid.name]
            out.append(TrickleBlock(row: row, path: p, x: cursor, width: w, value: kid.value))
            place(kid, path: p, row: row + 1, x: cursor, span: w)
            cursor += w + g
        }
    }
    place(root, path: [], row: 0, x: 0, span: width)
    return out.sorted { $0.row != $1.row ? $0.row < $1.row : $0.x < $1.x }
}
