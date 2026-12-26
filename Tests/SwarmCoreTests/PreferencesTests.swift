import Foundation
import Testing
@testable import SwarmCore

func scratchDefaults() -> UserDefaults {
    let name = "swarm-test-\(UUID().uuidString)"
    let d = UserDefaults(suiteName: name)!
    d.removePersistentDomain(forName: name)
    return d
}

@Test func preferencesDefaults() {
    let p = Preferences()
    #expect(p.look == .swarm && p.placement == .auto && !p.heat && !p.onboarded)
    #expect(p.dropDown && p.ripple && p.peek && p.jump && p.launchAtLogin)
}

@Test func preferencesRoundTripAndCorruptFallsBack() {
    let d = scratchDefaults()
    var p = Preferences()
    p.look = .glow
    p.heat = true
    p.save(d)
    #expect(Preferences.load(d) == p)
    d.set(Data("garbage".utf8), forKey: "preferences")
    #expect(Preferences.load(d) == Preferences())
}

@Test func preferencesPartialJSONKeepsDefaults() {
    let d = scratchDefaults()
    d.set(Data("{\"look\":\"pips\"}".utf8), forKey: "preferences")
    var expected = Preferences()
    expected.look = .pips
    #expect(Preferences.load(d) == expected)
}

@Test func placementResolution() {
    #expect(resolvePlacement(.auto, slotUsable: true, hasNotch: true) == .beside)
    #expect(resolvePlacement(.auto, slotUsable: false, hasNotch: true) == .under)
    #expect(resolvePlacement(.beside, slotUsable: false, hasNotch: true) == .under)
    #expect(resolvePlacement(.beside, slotUsable: true, hasNotch: true) == .beside)
    #expect(resolvePlacement(.under, slotUsable: true, hasNotch: true) == .under)
    #expect(resolvePlacement(.auto, slotUsable: true, hasNotch: false) == .under)
}
