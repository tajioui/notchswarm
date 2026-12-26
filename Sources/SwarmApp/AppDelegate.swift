import AppKit
import SwiftUI
import SwarmCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = SwarmModel()
    let panel = OverlayPanel()
    let canvas = CGSize(width: 760, height: 460)
    let slot = MenuBarSlot()
    let hotKey = GlobalHotKey()
    private var timers: [Timer] = []
    private(set) var notch: NotchInfo?
    private var nextProbe = Date.distantPast
    private var lastPreferred: Placement?

    func applicationWillTerminate(_ notification: Notification) {
        hotKey.unregister()
        model.saveTokens()
        model.tokens.flush()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let host = ClickThroughHost(rootView: NotchRoot(
            model: model, canvas: canvas,
            onPick: { [weak self] r in self?.jump(to: r) },
            onNotchClick: { [weak self] in
                guard let self else { return }
                if self.model.pickerOpen { self.model.pickerOpen = false; return }
                guard let r = self.model.overview.jumpTarget() else { return }
                self.jump(to: r)
            },
            onQuit: { NSApp.terminate(nil) }))
        host.onRightClick = { [weak self] in
            guard let self, !self.model.cardOpen else { return }
            self.model.pickerOpen.toggle()
            if self.model.pickerOpen { self.model.refreshConnected() }
        }
        panel.contentView = host
        NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { if self?.model.pickerOpen == true { self?.model.pickerOpen = false } }
        }
        place()
        panel.orderFrontRegardless()
        _ = try? Connector.refreshHook()
        model.refreshConnected()
        model.watch()
        model.onHotkeyToggle = { [weak self] on in self?.syncHotKey(enabled: on) }
        syncHotKey(enabled: model.prefs.hotkey)
        if !model.prefs.onboarded { model.startOnboarding() }
        timers.append(Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.model.tick()
                self?.updatePlacement()
            }
        })
        timers.append(Timer.scheduledTimer(withTimeInterval: 1.0 / 20.0, repeats: true) { [weak self] _ in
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

    func syncHotKey(enabled: Bool) {
        if enabled {
            hotKey.register { [weak self] in
                guard let self, let target = self.model.overview.jumpTarget() else { return }
                self.jump(to: target)
            }
        } else {
            hotKey.unregister()
        }
    }

    func jump(to r: SessionRecord) {
        model.markSeen(r)
        guard model.prefs.jump, !model.demo else { return }
        Jump.focus(r)
    }

    /// 20 times a second: fast-path exit when pointer is away from the top of the screen;
    /// hover over the notch band opens the peek list and makes the panel clickable.
    func pollPointer() {
        guard let info = notch else { return }
        let p = NSEvent.mouseLocation
        // Fast path: when cursor is below the top zone and no overlay state is active, do zero AppKit work.
        if !model.hovering && !model.faded && !model.pickerOpen && !model.cardOpen {
            if p.y < info.screen.frame.maxY - 140 { return }
        }
        var band = info.rect.insetBy(dx: -6, dy: 0)
        band.size.height += 2
        let slotRect = model.placement == .beside ? slot.frame() : nil
        let inBand = band.contains(p) || slotRect?.insetBy(dx: 0, dy: -1).contains(p) == true
        var islandRect: CGRect?
        if let under = model.underSize {
            islandRect = CGRect(x: info.rect.midX - under.width / 2 - 6, y: info.rect.maxY - under.height,
                                width: under.width + 12, height: under.height + 2)
        }
        let inPeek = (model.peekOpen || model.pickerOpen || model.cardOpen) && islandRect?.insetBy(dx: -8, dy: -8).contains(p) == true
        let hover = inBand || inPeek
        if hover != model.hovering { model.hovering = hover }
        if panel.ignoresMouseEvents == hover { panel.ignoresMouseEvents = !hover }
        let local: CGPoint? = hover ? CGPoint(x: p.x - panel.frame.minX, y: panel.frame.maxY - p.y) : nil
        if local != model.pointer { model.pointer = local }

        var near = false
        if let islandRect, islandRect.height > info.rect.height + 2, !hover, !model.pickerOpen, !model.cardOpen {
            let rows = CGRect(x: islandRect.minX, y: islandRect.minY, width: islandRect.width,
                              height: islandRect.height - info.rect.height - 2)
            near = p.y < info.rect.minY && rows.insetBy(dx: -48, dy: -48).contains(p)
        }
        if near != model.faded { model.faded = near }
    }
}
