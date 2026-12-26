import AppKit
import SwarmCore

/// Brings a session's terminal tab (or at least its app) to the front.
enum Jump {
    /// AppleScript runs here, one at a time, so a busy terminal never blocks the notch.
    private static let queue = DispatchQueue(label: "org.tajioui.swarm.jump")

    static func focus(_ r: SessionRecord) {
        guard let bundleID = r.app else { return }
        let script = r.tty.flatMap { JumpScript.source(bundleID: bundleID, tty: $0) }
        queue.async {
            let running = !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
            if running, let script {
                var error: NSDictionary?
                NSAppleScript(source: script)?.executeAndReturnError(&error)
                if error == nil { return }
            }
            bringForward(bundleID)
        }
    }

    private static func bringForward(_ bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: config)
    }
}
