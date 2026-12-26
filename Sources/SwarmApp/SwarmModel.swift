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
        didSet {
            guard prefs != oldValue else { return }
            prefs.save(.standard)
            if prefs.onboarded, prefs.launchAtLogin != oldValue.launchAtLogin || !oldValue.onboarded {
                LoginItem.set(prefs.launchAtLogin)
            }
        }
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
    /// The pointer in canvas coordinates while it is over something clickable; nil otherwise.
    @Published var pointer: CGPoint?
    @Published var pickerOpen = false {
        didSet {
            if !pickerOpen { previewLook = nil }
            if pickerOpen && !oldValue { tileSim = DemoSim(); tileOverview = Overview(records: tileSim.records, now: Date()) }
        }
    }
    /// Fake sessions for the picker's tiles and preview when nothing is running.
    @Published var tileOverview: Overview = .empty
    @Published var onboarding: OnboardingStep?
    @Published var showWhatAdds = false
    @Published var connectError: String?
    @Published var connected: [Agent: Bool] = [:]
    @Published var banner: Banner?
    @Published var effects: [Effect] = []

    let store = SessionStore.standard
    private var demoSim = DemoSim()
    private var tileSim = DemoSim()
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
    var cardOpen: Bool { onboarding == .ask || onboarding == .connected }

    func refreshConnected() { connected = Connector.status() }

    /// First run: demo for a few seconds, then the card.
    func startOnboarding() {
        onboarding = .demo
        demo = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            MainActor.assumeIsolated { if self?.onboarding == .demo { self?.onboarding = .ask } }
        }
    }

    func connectAll() {
        connectError = Connector.connect(AgentDetection.detected())
        refreshConnected()
        if connectError == nil { onboarding = .connected; showWhatAdds = false }
    }

    func disconnectAll() {
        connectError = Connector.disconnect(AgentDetection.detected())
        refreshConnected()
        onboarding = .ask
    }

    func finishOnboarding() {
        onboarding = nil
        demo = false
        prefs.onboarded = true
    }
    /// What the looks draw: the real sessions, or the picker's fake ones when nothing is running.
    var shown: Overview { pickerOpen && !overview.visible ? tileOverview : overview }
    var peekOpen: Bool { hovering && prefs.peek && overview.visible && !pickerOpen && !cardOpen }
    var showBanner: Bool { prefs.dropDown && banner != nil && !peekOpen && !pickerOpen && !cardOpen }

    /// Height of the look's own row below the notch (Under placement), 0 when it has none.
    var lookRowHeight: CGFloat {
        guard placement == .under else { return 0 }
        // In the picker the preview row keeps one height so the card doesn't jump between tiles.
        if pickerOpen || cardOpen { return 22 }
        switch look {
        case .swarm: return 22
        case .pips: return 14
        case .ears: return 18
        case .glow: return 0
        }
    }

    var lookRowWidth: CGFloat {
        switch look {
        case .swarm: DotRow.width(shown, orbit: true)
        case .pips: DotRow.width(shown, orbit: false)
        case .ears: notch.width + 40
        case .glow: 0
        }
    }

    /// Width the menu bar slot needs for this look (Beside placement); 0 = no slot.
    var slotWidth: CGFloat {
        guard shown.visible else { return 0 }
        switch look {
        case .swarm: return max(40, DotRow.width(shown, orbit: true) - 12)
        case .pips: return max(32, DotRow.width(shown, orbit: false) - 16)
        case .ears: return 64
        case .glow: return 0
        }
    }

    /// The black island below the notch, without its shoulders; nil when nothing hangs below the notch.
    var underSize: CGSize? {
        if cardOpen {
            return CGSize(width: OnboardingCard.width, height: notch.height + lookRowHeight + OnboardingCard.height(self))
        }
        if pickerOpen {
            return CGSize(width: PickerCard.width, height: notch.height + lookRowHeight + PickerCard.height)
        }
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
        if let b = banner, !next.isWaiting(key: b.key) { banner = nil }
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
        if pickerOpen && !overview.visible {
            tileSim.step(now: now)
            tileOverview = Overview(records: tileSim.records, now: now)
        }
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
