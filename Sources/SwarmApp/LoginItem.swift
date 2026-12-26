import ServiceManagement

/// Open Swarm at login (SMAppService, no helper app).
enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    /// Makes the system match the preference; returns false when macOS refused.
    @discardableResult
    static func set(_ on: Bool) -> Bool {
        do {
            if on && !isEnabled { try SMAppService.mainApp.register() }
            if !on && isEnabled { try SMAppService.mainApp.unregister() }
            return true
        } catch {
            return false
        }
    }
}
