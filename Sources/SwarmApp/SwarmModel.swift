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

enum PeekTab { case sessions, flow }

/// What the Flow tab and the session sparklines draw, computed once a tick from the ledger.
struct FlowSnapshot: Equatable {
    var tree = FlowNode(name: "all", value: 0, children: [])
    /// Paths (project, layer, model) that used tokens in the last two minutes.
    var active: Set<[String]> = []
    var total = 0
    /// The window's tokens over time, oldest first.
    var series: [Int] = []
    /// Per session: tokens per minute over the last 10 minutes.
    var sessions: [String: [Int]] = [:]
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
            if prefs.stickyDone != oldValue.stickyDone { reload() }
            if prefs.hotkey != oldValue.hotkey { onHotkeyToggle?(prefs.hotkey) }
        }
    }
    var onHotkeyToggle: ((Bool) -> Void)?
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
    @Published var peekTab: PeekTab = .sessions
    @Published var flowWindow: TimeInterval = 3600 { didSet { refreshFlow() } }
    @Published var flowMeasure: TokenMeasure = .fresh { didSet { refreshFlow() } }
    @Published var flow = FlowSnapshot()
    /// In-memory 1-line transcript context per session key (never written to disk).
    @Published var contexts: [String: SessionContext] = [:]

    let store = SessionStore.standard
    lazy var tokens = TokenWorker(file: store.directory.deletingLastPathComponent().appendingPathComponent("tokens.json"))
    private var ledger = TokenLedger()
    private var records: [SessionRecord] = []
    /// Timestamps when a finished/failed session was jumped to or dismissed by the user.
    private var seen: [String: Date] = [:]
    /// Agent processes found by the last scan, and when each was first seen.
    private var scanned: [AgentProcess] = []
    private var firstSeen: [Int32: Date] = [:]
    private var lastSave = Date()
    private var demoSim = DemoSim()
    private var tileSim = DemoSim()
    private var source: DispatchSourceFileSystemObject?
    private var ticks = 0
    private var loaded = false
    private var storeDirty = true
    private var bannerUntil = Date.distantPast

    static let bannerHeight: CGFloat = 30
    static let bannerSeconds: TimeInterval = 4.5

    init() {
        prefs = Preferences.load(.standard)
        ledger = tokens.load()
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
    /// The hover list opens whenever sessions exist, idle ones included (they have no dot at rest).
    var peekOpen: Bool { hovering && prefs.peek && !overview.all.isEmpty && !pickerOpen && !cardOpen }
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
        case .swarm: DotRow.width(shown, orbit: true, gap: shownGap)
        case .pips: DotRow.width(shown, orbit: false)
        case .ears: notch.width + 40
        case .glow: 0
        }
    }

    /// Space between Swarm dots for the real sessions (the picker's demo row keeps the default).
    @Published private(set) var dotGap: CGFloat = 12
    var shownGap: CGFloat? { pickerOpen && !overview.visible ? nil : dotGap }

    /// Under the notch, Swarm's row stays within the notch: dots move closer, and the least urgent fold into "+N".
    func dotFit(total: Int) -> DotFit {
        guard placement == .under, look == .swarm else { return DotFit(count: min(total, Overview.maxDots), gap: 12) }
        return fitDots(total: total, width: Double(notch.width), minGap: 8, maxGap: 12)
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
        if peekOpen { return CGSize(width: max(notch.width, PeekList.width), height: notch.height + peekHeight) }
        guard overview.visible else { return nil }
        let rows = lookRowHeight + (showBanner ? Self.bannerHeight : 0)
        guard rows > 0 else { return nil }
        let width = max(notch.width, lookRowHeight > 0 ? lookRowWidth : 0, showBanner ? 300 : 0)
        return CGSize(width: width, height: notch.height + rows)
    }

    func markSeen(_ r: SessionRecord) {
        guard r.phase == .done || r.phase == .failed else { return }
        seen[r.key] = Date()
        reload()
    }

    func dismissAllDone() {
        let now = Date()
        for r in overview.all where r.phase == .done || r.phase == .failed {
            seen[r.key] = now
        }
        reload()
    }

    func reload(fromDisk: Bool = false) {
        if fromDisk || storeDirty {
            let loadedRecords = store.loadAll()
            let superseded = SessionStore.supersededAgyKeys(in: loadedRecords)
            self.records = loadedRecords.filter { !superseded.contains($0.key) }
            storeDirty = false
        }
        // Sessions that haven't sent a hook event yet (e.g. idle since before Connect) still get a dot.
        let now = Date()
        let placeholders = discoveredRecords(scanned, known: records, firstSeen: firstSeen, now: now)
        let all = demo ? demoSim.records : records + placeholders
        let sticky = demo ? false : prefs.stickyDone
        let seenMap = demo ? [:] : seen
        let fit = dotFit(total: all.filter { displayPhase($0, now: now, stickyDone: sticky, seenAt: seenMap[$0.key]) != .idle }.count)
        if CGFloat(fit.gap) != dotGap { dotGap = CGFloat(fit.gap) }
        let next = Overview(records: all, now: now, limit: fit.count, stickyDone: sticky, seen: seenMap)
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
        if ticks % 5 == 0 {
            if store.prune(isAlive: SessionStore.processExists, now: now) > 0 { storeDirty = true }
            let liveKeys = Set(records.map(\.key))
            seen = seen.filter { liveKeys.contains($0.key) }
        }
        if ticks % 5 == 1 { scan(now: now) }
        if banner != nil && bannerUntil < now { banner = nil }
        if ticks % 2 == 0 { readTokens(now: now) }
        if effects.contains(where: { now.timeIntervalSince($0.start) > 1.2 }) {
            effects.removeAll { now.timeIntervalSince($0.start) > 1.2 }
        }
        reload(fromDisk: ticks % 5 == 0)
    }

    static let peekHeaderHeight: CGFloat = 26

    var peekHeight: CGFloat {
        Self.peekHeaderHeight + (peekTab == .flow ? FlowView.height : PeekList.height(overview, contexts: contexts))
    }

    private func readTokens(now: Date) {
        tokens.read(records) { [weak self] entries, newContexts in
            guard let self else { return }
            if newContexts != self.contexts { self.contexts = newContexts }
            if !entries.isEmpty {
                self.ledger.add(entries)
            }
            self.ledger.prune(now: Date())
            self.refreshFlow()
            if Date().timeIntervalSince(self.lastSave) > 30 { self.saveTokens() }
        }
    }

    func saveTokens() {
        lastSave = Date()
        tokens.save(ledger, keeping: records)
    }

    func refreshFlow() {
        let now = Date()
        var next = FlowSnapshot()
        next.tree = ledger.tree(window: flowWindow, measure: flowMeasure, now: now)
        next.total = next.tree.value
        let minutes = ledger.perMinute(window: flowWindow, measure: flowMeasure, now: now)
        next.series = minutes.count > 60 ? stride(from: 0, to: minutes.count, by: 30).map { minutes[$0..<min($0 + 30, minutes.count)].reduce(0, +) } : minutes
        var active: Set<[String]> = []
        for p in ledger.tree(window: 120, measure: .all, now: now).children {
            for l in p.children { for m in l.children { active.insert([p.name, l.name, m.name]) } }
        }
        next.active = active
        for r in overview.all { next.sessions[r.key] = ledger.perMinute(window: 600, measure: flowMeasure, now: now, sessionKey: r.key) }
        if next != flow { flow = next }
    }

    /// Finds running agent programs off the main thread; the ones without a hook record show as idle placeholders.
    func scan(now: Date = Date()) {
        tokens.scanAgents { [weak self] found in
            guard let self else { return }
            let changed = found != self.scanned
            self.scanned = found
            let pids = Set(found.map(\.pid))
            self.firstSeen = self.firstSeen.filter { pids.contains($0.key) }
            for pid in pids where self.firstSeen[pid] == nil { self.firstSeen[pid] = now }
            if changed { self.reload() }
        }
    }

    /// Reloads whenever a session file is added, replaced or removed.
    func watch() {
        try? FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        let fd = open(store.directory.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .delete, .rename],
                                                            queue: .main)
        src.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                self?.storeDirty = true
                self?.reload(fromDisk: true)
            }
        }
        src.setCancelHandler { close(fd) }
        src.resume()
        source = src
        scan()
        reload(fromDisk: true)
    }
}
