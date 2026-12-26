import AppKit

struct NotchInfo {
    let screen: NSScreen
    /// The notch in screen coordinates (or a 200 pt fallback pill at the top centre).
    let rect: CGRect
    let hasNotch: Bool
}

@MainActor
func findNotch() -> NotchInfo {
    let screen = NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens[0]
    let f = screen.frame
    if screen.safeAreaInsets.top > 0, let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea {
        let h = screen.safeAreaInsets.top
        return NotchInfo(screen: screen, rect: CGRect(x: f.minX + l.width, y: f.maxY - h, width: f.width - l.width - r.width, height: h),
                         hasNotch: true)
    }
    let h = NSStatusBar.system.thickness
    return NotchInfo(screen: screen, rect: CGRect(x: f.midX - 100, y: f.maxY - h, width: 200, height: h), hasNotch: false)
}
