import AppKit
import Combine
import SwarmCore

@MainActor
final class SwarmModel: ObservableObject {
    @Published var overview: Overview = .empty
    @Published var prefs: Preferences {
        didSet { if prefs != oldValue { prefs.save(.standard) } }
    }
    @Published var hovering = false
    @Published var demo = false {
        didSet { if demo { demoSim = DemoSim() }; reload() }
    }
    @Published var placement: Placement = .under
    @Published var notch: CGSize = CGSize(width: 185, height: 32)
    /// Notch and menu bar slot in canvas coordinates (origin top-left of the overlay).
    @Published var notchLocal: CGRect = .zero
    @Published var slotLocal: CGRect?
    /// Under placement: the pointer is close to the strip, so it steps back.
    @Published var faded = false

    let store = SessionStore.standard
    private var demoSim = DemoSim()
    private var source: DispatchSourceFileSystemObject?
    private var ticks = 0

    init() {
        prefs = Preferences.load(.standard)
    }

    func reload() {
        let records = demo ? demoSim.records : store.loadAll()
        let next = Overview(records: records, now: Date())
        if next != overview { overview = next }
    }

    /// Once a second: advance the demo, fade done/failed, prune dead sessions every 5 s.
    func tick() {
        ticks += 1
        if demo { demoSim.step() }
        if ticks % 5 == 0 { store.prune(isAlive: SessionStore.processExists, now: Date()) }
        reload()
    }

    /// Reloads whenever a session file is added, replaced or removed.
    func watch() {
        try? FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        let fd = open(store.directory.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .delete, .rename],
                                                            queue: .main)
        src.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.reload() } }
        src.setCancelHandler { close(fd) }
        src.resume()
        source = src
        reload()
    }
}
