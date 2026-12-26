import Foundation

public enum Look: String, CaseIterable, Codable, Sendable {
    case swarm, pips, ears, glow

    public var title: String { rawValue.capitalized }
}

public enum Placement: String, CaseIterable, Codable, Sendable {
    case auto, beside, under

    public var title: String { rawValue.capitalized }
}

/// The person's choices. Missing or unreadable values fall back to the defaults.
public struct Preferences: Codable, Equatable, Sendable {
    public var look: Look = .swarm
    public var placement: Placement = .auto
    public var dropDown = true
    public var ripple = true
    public var heat = false
    public var peek = true
    public var jump = true
    public var stickyDone = true
    public var hotkey = true
    public var launchAtLogin = true
    public var onboarded = false

    static let key = "preferences"

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Preferences()
        look = (try? c.decodeIfPresent(Look.self, forKey: .look)) ?? d.look
        placement = (try? c.decodeIfPresent(Placement.self, forKey: .placement)) ?? d.placement
        dropDown = (try? c.decodeIfPresent(Bool.self, forKey: .dropDown)) ?? d.dropDown
        ripple = (try? c.decodeIfPresent(Bool.self, forKey: .ripple)) ?? d.ripple
        heat = (try? c.decodeIfPresent(Bool.self, forKey: .heat)) ?? d.heat
        peek = (try? c.decodeIfPresent(Bool.self, forKey: .peek)) ?? d.peek
        jump = (try? c.decodeIfPresent(Bool.self, forKey: .jump)) ?? d.jump
        stickyDone = (try? c.decodeIfPresent(Bool.self, forKey: .stickyDone)) ?? d.stickyDone
        hotkey = (try? c.decodeIfPresent(Bool.self, forKey: .hotkey)) ?? d.hotkey
        launchAtLogin = (try? c.decodeIfPresent(Bool.self, forKey: .launchAtLogin)) ?? d.launchAtLogin
        onboarded = (try? c.decodeIfPresent(Bool.self, forKey: .onboarded)) ?? d.onboarded
    }

    public static func load(_ defaults: UserDefaults) -> Preferences {
        guard let data = defaults.data(forKey: key),
              let p = try? JSONDecoder().decode(Preferences.self, from: data) else { return Preferences() }
        return p
    }

    public func save(_ defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }
}

/// Where to draw: beside the notch only when the menu bar slot is free; otherwise under it.
public func resolvePlacement(_ preferred: Placement, slotUsable: Bool, hasNotch: Bool) -> Placement {
    guard hasNotch, preferred != .under else { return .under }
    return slotUsable ? .beside : .under
}
