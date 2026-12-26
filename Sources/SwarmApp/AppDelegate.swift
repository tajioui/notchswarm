import AppKit
import SwiftUI
import SwarmCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = SwarmModel()
    let panel = OverlayPanel()
    let canvas = CGSize(width: 760, height: 460)
    private var timers: [Timer] = []
    private(set) var notch: NotchInfo?

    func applicationDidFinishLaunching(_ notification: Notification) {
        panel.contentView = ClickThroughHost(rootView: NotchRoot(model: model, canvas: canvas))
        place()
        panel.orderFrontRegardless()
        model.watch()
        timers.append(Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.model.tick() }
        })
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.place() }
        }
    }

    func place() {
        let info = findNotch()
        notch = info
        model.notch = info.rect.size
        panel.setFrame(NSRect(x: info.rect.midX - canvas.width / 2, y: info.screen.frame.maxY - canvas.height,
                              width: canvas.width, height: canvas.height), display: true)
    }
}
