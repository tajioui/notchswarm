import Foundation

/// How many session dots to draw at rest and how far apart, so the row stays within a given width.
public struct DotFit: Equatable, Sendable {
    public var count: Int
    public var gap: Double

    public init(count: Int, gap: Double) {
        self.count = count
        self.gap = gap
    }
}

/// The most dots (up to `maxDots`) that fit in `width` with at least `minGap` between them, spaced as widely as
/// fits up to `maxGap`. Dots that don't fit become a "+N" label of `label` width; `padding` is the row's own inset.
public func fitDots(total: Int, width: Double, minGap: Double, maxGap: Double, dot: Double = 12, label: Double = 22,
                    padding: Double = 28, maxDots: Int = Overview.maxDots) -> DotFit {
    let cap = min(total, maxDots)
    guard cap > 1 else { return DotFit(count: cap, gap: maxGap) }
    for n in stride(from: cap, through: 2, by: -1) {
        let room = width - padding - (total > n ? label : 0) - Double(n) * dot
        let gap = room / Double(n - 1)
        if gap >= minGap { return DotFit(count: n, gap: min(gap, maxGap)) }
    }
    return DotFit(count: 1, gap: maxGap)
}
