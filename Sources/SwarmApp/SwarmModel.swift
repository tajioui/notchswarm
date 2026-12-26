import AppKit
import Combine
import SwarmCore

struct Banner: Equatable {
    var key: String
    var project: String
    var text: String
}

struct Effect: Identifiable {
    enum Kind { case ripple, flash }
    let id = UUID()
    let kind: Kind
    /// The session the moment belongs to.
    let key: String?
    let color: NSColor
    let start = Date()
}

@MainActor
final class SwarmModel: ObservableObject {
    @Published var overview: Overview = .empty
    @Published var prefs: Preferences {
        didSet { if prefs != oldValue { prefs.save(.standard) } }
    }
    @Published var demo = false {
        didSet { if demo { demoSim = DemoSim() }; reload() }
    }
    /// A look shown for a moment while the person points at it in the picker.
    @Published var previewLook: Look?
    @Published var placement: Placement = .under
    @Published var notch: CGSize = CGSize(width: 185, height: 32)
    /// Notch and menu bar slot in canvas coordinates (origin top-left of the overlay).
    @Published var notchLocal: CGRect = .zero
    @Published var slotLocal: CGRect?
    /// Under placement: the pointer is close to the strip, so it steps back.
    @Published var faded = false
    @Published var hovering = false
    @Published var banner: Banner?
    @Published var effects: [Effect] = []

    let store = SessionStore.standard
    private var demoSim = DemoSim()
    private var source: DispatchSourceFileSystemObject?
    private var ticks = 0
    private var loaded = false
    private var bannerUntil = Date.distantPast

    static let bannerHeight: CGFloat = 30
    static let bannerSeconds: TimeInterval = 4.5

    init() {
        prefs = Preferences.load(.standard)
    }

    var look: Look { previewLook ?? prefs.look }
    var peekOpen: Bool { hovering && prefs.peek && overview.visible }
    var showBanner: Bool { prefs.dropDown && banner != nil && !peekOpen }

    /// Height of the look's own row below the notch (Under placement), 0 when it has none.
    var lookRowHeight: CGFloat {
        guard placement == .under else { return 0 }
        switch look {
        case .swarm: return 22
        case .pips: return 14
        case .ears: return 18
        case .glow: return 0
        }
    }

    var lookRowWidth: CGFloat {
        switch look {
        case .swarm: DotRow.width(overview, orbit: true)
        case .pips: DotRow.width(overview, orbit: false)
        case .ears: notch.width + 40
        case .glow: 0
        }
    }

    /// Width the menu bar slot needs for this look (Beside placement); 0 = no slot.
    var slotWidth: CGFloat {
        guard overview.visible else { return 0 }
        switch look {
        case .swarm: return max(40, DotRow.width(overview, orbit: true) - 12)
        case .pips: return max(32, DotRow.width(overview, orbit: false) - 16)
        case .ears: return 64
        case .glow: return 0
        }
    }

    /// The black island below the notch, without its shoulders; nil when nothing hangs below the notch.
    var underSize: CGSize? {
        guard overview.visible else { return nil }
        if peekOpen { return CGSize(width: max(notch.width, PeekList.width), height: notch.height + PeekList.height(overview)) }
        let rows = lookRowHeight + (showBanner ? Self.bannerHeight : 0)
        guard rows > 0 else { return nil }
        let width = max(notch.width, lookRowHeight > 0 ? lookRowWidth : 0, showBanner ? 300 : 0)
        return CGSize(width: width, height: notch.height + rows)
    }

    func reload() {
        let records = demo ? demoSim.records : store.loadAll()
        let next = Overview(records: records, now: Date())
        if loaded { react(to: moments(from: overview, to: next)) }
        loaded = true
        if next != overview { overview = next }
    }

    private func react(to moments: [Moment]) {
        for m in moments {
            switch m.kind {
            case .needsYou:
                banner = Banner(key: m.sessionKey, project: m.project, text: m.text)
                bannerUntil = Date().addingTimeInterval(Self.bannerSeconds)
            case .done:
                if prefs.ripple { effects.append(Effect(kind: .ripple, key: m.sessionKey, color: NSColor(Theme.color(.done)))) }
            case .failed:
                effects.append(Effect(kind: .flash, key: m.sessionKey, color: NSColor(Theme.color(.failed))))
            }
        }
    }

    /// Once a second: advance the demo, fade done/failed, drop old moments, prune dead sessions every 5 s.
    func tick() {
        ticks += 1
        let now = Date()
        if demo { demoSim.step() }
        if ticks % 5 == 0 { store.prune(isAlive: SessionStore.processExists, now: now) }
        if banner != nil && bannerUntil < now { banner = nil }
        if effects.contains(where: { now.timeIntervalSince($0.start) > 1.2 }) {
            effects.removeAll { now.timeIntervalSince($0.start) > 1.2 }
        }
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
