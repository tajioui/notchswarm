import SwiftUI

/// Flush with the top of the screen, concave shoulders, rounded bottom: reads as the notch itself.
struct NotchShape: Shape {
    var top: CGFloat = 6
    var bottom: CGFloat = 10

    var animatableData: CGFloat {
        get { bottom }
        set { bottom = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let t = top
        let b = min(bottom, rect.height / 2)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.minX + t, y: rect.minY + t), control: CGPoint(x: rect.minX + t, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX + t, y: rect.maxY - b))
        p.addQuadCurve(to: CGPoint(x: rect.minX + t + b, y: rect.maxY), control: CGPoint(x: rect.minX + t, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - t - b, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX - t, y: rect.maxY - b), control: CGPoint(x: rect.maxX - t, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - t, y: rect.minY + t))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.maxX - t, y: rect.minY))
        p.closeSubpath()
        return p
    }
}

/// A notch-wide band at menu bar height that steps out to a wider body below it,
/// so whatever hangs from the notch never covers the menu bar beside it.
struct IslandShape: Shape {
    /// Width and height of the notch band.
    var band: CGSize
    var top: CGFloat = 6
    var bottom: CGFloat = 10

    var animatableData: CGFloat {
        get { bottom }
        set { bottom = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let t = top
        let bodyL = rect.minX + t, bodyR = rect.maxX - t
        let bandL = max(bodyL, rect.midX - band.width / 2), bandR = min(bodyR, rect.midX + band.width / 2)
        let y = rect.minY + band.height
        let step = min(bandL - bodyL, 8, max(rect.maxY - y, 0) / 2)
        let b = min(bottom, (rect.maxY - max(y, rect.minY + t)) / 2)
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        var p = Path()
        p.move(to: pt(bandL - t, rect.minY))
        p.addQuadCurve(to: pt(bandL, rect.minY + t), control: pt(bandL, rect.minY))
        if step > 0.5 {
            p.addLine(to: pt(bandL, y - step))
            p.addQuadCurve(to: pt(bandL - step, y), control: pt(bandL, y))
            p.addLine(to: pt(bodyL + step, y))
            p.addQuadCurve(to: pt(bodyL, y + step), control: pt(bodyL, y))
        }
        p.addLine(to: pt(bodyL, rect.maxY - b))
        p.addQuadCurve(to: pt(bodyL + b, rect.maxY), control: pt(bodyL, rect.maxY))
        p.addLine(to: pt(bodyR - b, rect.maxY))
        p.addQuadCurve(to: pt(bodyR, rect.maxY - b), control: pt(bodyR, rect.maxY))
        if step > 0.5 {
            p.addLine(to: pt(bodyR, y + step))
            p.addQuadCurve(to: pt(bodyR - step, y), control: pt(bodyR, y))
            p.addLine(to: pt(bandR + step, y))
            p.addQuadCurve(to: pt(bandR, y - step), control: pt(bandR, y))
        }
        p.addLine(to: pt(bandR, rect.minY + t))
        p.addQuadCurve(to: pt(bandR + t, rect.minY), control: pt(bandR, rect.minY))
        p.closeSubpath()
        return p
    }
}
