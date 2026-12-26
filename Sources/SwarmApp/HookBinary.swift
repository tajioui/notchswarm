import Foundation
import SwarmCore

/// Connects and disconnects agents: copies the hook to its stable path, then edits each agent's config.
@MainActor
enum Connector {
    static var bundledHook: URL { Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/swarm-hook") }

    /// Keeps the hook at its stable path current; called on every launch.
    @discardableResult
    static func refreshHook() throws -> String {
        try HookBinary.ensureInstalled(from: bundledHook, to: Paths.hookBinary)
    }

    static func status() -> [Agent: Bool] {
        Dictionary(uniqueKeysWithValues: AgentDetection.detected().map {
            ($0, HookInstaller.isInstalled(configURL: HookInstaller.configURL(for: $0)))
        })
    }

    /// Returns a sentence for the person when something couldn't be done; nil when all went well.
    static func connect(_ agents: [Agent]) -> String? {
        let path: String
        do { path = try refreshHook() } catch { return "Couldn't copy swarm-hook to Application Support. Nothing was changed." }
        for agent in agents {
            let url = HookInstaller.configURL(for: agent)
            do {
                try HookInstaller.install(agent: agent, configURL: url, hookPath: path)
            } catch InstallerError.unparseable {
                return "Couldn't read \(tilde(url)) (it isn't plain JSON). It was left as it is."
            } catch {
                return "Couldn't write \(tilde(url)). It was left as it is."
            }
        }
        return nil
    }

    static func disconnect(_ agents: [Agent]) -> String? {
        for agent in agents {
            let url = HookInstaller.configURL(for: agent)
            do { try HookInstaller.uninstall(configURL: url) } catch { return "Couldn't change \(tilde(url))." }
        }
        return nil
    }

    static func tilde(_ url: URL) -> String {
        url.path.replacingOccurrences(of: Paths.home.path, with: "~")
    }
}
