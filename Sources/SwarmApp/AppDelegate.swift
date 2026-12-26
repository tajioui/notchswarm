import AppKit
import SwiftUI
import SwarmCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = SwarmModel()
    let panel = OverlayPanel()
    let canvas = CGSize(width: 760, height: 460)
    let slot = MenuBarSlot()
    private var timers: [Timer] = []
    private(set) var notch: NotchInfo?
    private var nextProbe = Date.distantPast
    private var lastPreferred: Placement?

    func applicationDidFinishLaunching(_ notification: Notification) {
        panel.contentView = ClickThroughHost(rootView: NotchRoot(model: model, canvas: canvas))
        place()
        panel.orderFrontRegardless()
        model.watch()
        timers.append(Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.model.tick()
                self?.updatePlacement()
            }
        })
        timers.append(Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pollPointer() }
        })
        updatePlacement()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.place() }
        }
    }

    func place() {
        let info = findNotch()
        notch = info
        model.notch = info.rect.size
        let origin = NSPoint(x: info.rect.midX - canvas.width / 2, y: info.screen.frame.maxY - canvas.height)
        panel.setFrame(NSRect(origin: origin, size: canvas), display: true)
        model.notchLocal = CGRect(x: info.rect.minX - origin.x, y: 0, width: info.rect.width, height: info.rect.height)
        nextProbe = .distantPast
        updatePlacement()
    }

    /// Screen rect → overlay-local rect (top-left origin).
    func local(_ r: CGRect) -> CGRect {
        let f = panel.frame
        return CGRect(x: r.minX - f.minX, y: f.maxY - r.maxY, width: r.width, height: r.height)
    }

    /// Beside when the slot next to the notch is free, otherwise Under (spec: Placement).
    func updatePlacement() {
        guard let info = notch else { return }
        let preferred = model.prefs.placement
        if preferred != lastPreferred { nextProbe = .distantPast; lastPreferred = preferred }
        guard preferred != .under, info.hasNotch, model.look != .glow else {
            slot.remove()
            model.placement = .under
            model.slotLocal = nil
            return
        }
        let want = model.slotWidth
        if model.placement == .under && !slot.exists {
            guard want > 0, Date() >= nextProbe else { return }
            nextProbe = Date().addingTimeInterval(60)
            slot.setLength(want, force: true)
        } else {
            slot.setLength(want)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.slot.exists else { return }
                if self.slot.length == 0 { return }
                let usable = self.slot.isUsable(notch: info.rect)
                self.model.placement = resolvePlacement(preferred, slotUsable: usable, hasNotch: true)
                if usable, let f = self.slot.frame() {
                    self.model.slotLocal = self.local(f)
                } else {
                    self.slot.remove()
                    self.model.slotLocal = nil
                }
            }
        }
    }

    /// What hangs below the notch fades when the pointer comes within 48 pt below it.
    func pollPointer() {
        guard let info = notch, let under = model.underSize, under.height > info.rect.height else {
            if model.faded { model.faded = false }
            return
        }
        let p = NSEvent.mouseLocation
        let rows = under.height - info.rect.height
        let strip = CGRect(x: info.rect.midX - under.width / 2 - 6, y: info.rect.minY - rows, width: under.width + 12, height: rows)
        let near = p.y < info.rect.minY && strip.insetBy(dx: -48, dy: -48).contains(p)
        if near != model.faded { model.faded = near }
    }
}
