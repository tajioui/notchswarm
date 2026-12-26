import AppKit

/// An empty menu bar item that claims the free space right of the notch. macOS places it
/// next to the notch; when there is no room it ends up behind the notch or hidden (probes.md).
@MainActor
final class MenuBarSlot {
    private var item: NSStatusItem?
    private var lastChange = Date.distantPast
    private(set) var length: CGFloat = 0

    var exists: Bool { item != nil }

    /// Creates the item or changes its length, at most once every 2 s so icons don't jitter.
    @discardableResult
    func setLength(_ value: CGFloat, force: Bool = false) -> Bool {
        if item == nil {
            let it = NSStatusBar.system.statusItem(withLength: value)
            it.button?.title = ""
            it.autosaveName = "SwarmSlot"
            item = it
            length = value
            lastChange = Date()
            return true
        }
        guard value != length, force || Date().timeIntervalSince(lastChange) >= 2 else { return false }
        item?.length = value
        length = value
        lastChange = Date()
        return true
    }

    func remove() {
        if let item { NSStatusBar.system.removeStatusItem(item) }
        item = nil
        length = 0
    }

    func frame() -> CGRect? { item?.button?.window?.frame }

    /// The slot is ours to draw in when it sits fully right of the notch, on the same row, close to it.
    func isUsable(notch: CGRect) -> Bool {
        guard let f = frame(), f.width > 0 else { return false }
        return f.minX >= notch.maxX - 0.5 && f.minY >= notch.minY - 1 && f.minX - notch.maxX <= 40
    }
}
