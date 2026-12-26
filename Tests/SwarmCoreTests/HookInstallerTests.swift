import Foundation
import Testing
@testable import SwarmCore

let hookPath = "/Users/someone/Library/Application Support/Swarm/bin/swarm-hook"

func object(_ data: Data) -> NSDictionary { try! JSONSerialization.jsonObject(with: data) as! NSDictionary }

func ourHooks(_ data: Data, _ event: String) -> [[String: Any]] {
    let hooks = object(data)["hooks"] as! [String: Any]
    let groups = hooks[event] as? [[String: Any]] ?? []
    return groups.flatMap { ($0["hooks"] as? [[String: Any]]) ?? [] }
        .filter { ($0["command"] as? String)?.contains(HookInstaller.marker) == true }
}

func tempFolder() -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("swarm-install-\(UUID().uuidString)")
    try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

@Test func mergeAddsOneGroupPerEvent() throws {
    let merged = try HookInstaller.merged(fixture("claude-settings"), agent: .claude, hookPath: hookPath)
    #expect(HookInstaller.claudeEvents.count == 14)
    for event in HookInstaller.claudeEvents {
        let ours = ourHooks(merged, event)
        #expect(ours.count == 1)
        #expect(ours.first?["timeout"] as? Int == 5)
        #expect(ours.first?["command"] as? String == HookInstaller.command(hookPath: hookPath, agent: .claude))
    }
}

@Test func codexMergeUsesCodexEvents() throws {
    let merged = try HookInstaller.merged(fixture("codex-hooks"), agent: .codex, hookPath: hookPath)
    #expect(HookInstaller.codexEvents.count == 10)
    for event in HookInstaller.codexEvents { #expect(ourHooks(merged, event).count == 1) }
    #expect(ourHooks(merged, "Notification").isEmpty)
}

@Test func mergeKeepsEverythingElse() throws {
    for name in ["claude-settings", "codex-hooks"] {
        let original = fixture(name)
        let roundTrip = try HookInstaller.removed(HookInstaller.merged(original, agent: .claude, hookPath: hookPath))
        #expect(object(roundTrip) == object(original))
    }
}

@Test func mergeIsIdempotent() throws {
    let once = try HookInstaller.merged(fixture("claude-settings"), agent: .claude, hookPath: hookPath)
    let twice = try HookInstaller.merged(once, agent: .claude, hookPath: hookPath)
    #expect(object(twice) == object(once))
}

@Test func refusesUnparseableConfig() throws {
    for bad in ["{ // comment\n}", "", "[1, 2]", "{\"hooks\": [1]}"] {
        let dir = tempFolder()
        let file = dir.appendingPathComponent("settings.json")
        try Data(bad.utf8).write(to: file)
        #expect(throws: InstallerError.unparseable) {
            try HookInstaller.install(agent: .claude, configURL: file, hookPath: hookPath)
        }
        #expect(try Data(contentsOf: file) == Data(bad.utf8))
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path) == ["settings.json"])
    }
}

@Test func createsMissingConfig() throws {
    let file = tempFolder().appendingPathComponent("new/hooks.json")
    let backup = try HookInstaller.install(agent: .codex, configURL: file, hookPath: hookPath)
    #expect(backup == nil)
    #expect(HookInstaller.isInstalled(try Data(contentsOf: file)))
}

@Test func backupWrittenBeforeChange() throws {
    let file = tempFolder().appendingPathComponent("settings.json")
    let original = fixture("claude-settings")
    try original.write(to: file)
    let backup = try #require(try HookInstaller.install(agent: .claude, configURL: file, hookPath: hookPath))
    #expect(backup.lastPathComponent.hasPrefix("settings.json.swarm-backup-"))
    #expect(try Data(contentsOf: backup) == original)
    #expect(HookInstaller.isInstalled(try Data(contentsOf: file)))
}

@Test func uninstallRemovesOnlyOurs() throws {
    let file = tempFolder().appendingPathComponent("settings.json")
    try fixture("claude-settings").write(to: file)
    _ = try HookInstaller.install(agent: .claude, configURL: file, hookPath: hookPath)
    try HookInstaller.uninstall(configURL: file)
    let after = try Data(contentsOf: file)
    #expect(!HookInstaller.isInstalled(after))
    #expect(object(after) == object(fixture("claude-settings")))
}

@Test func installFollowsSymlink() throws {
    let dir = tempFolder()
    let real = dir.appendingPathComponent("dotfiles-settings.json")
    let link = dir.appendingPathComponent("settings.json")
    try fixture("claude-settings").write(to: real)
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
    _ = try HookInstaller.install(agent: .claude, configURL: link, hookPath: hookPath)
    #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link.path) == real.path)
    #expect(HookInstaller.isInstalled(try Data(contentsOf: real)))
}

@Test func quotesPathWithSpaces() {
    #expect(HookInstaller.command(hookPath: "/a b/swarm-hook", agent: .codex) == "'/a b/swarm-hook' --agent codex")
    #expect(HookInstaller.command(hookPath: "/it's/swarm-hook", agent: .claude) == "'/it'\\''s/swarm-hook' --agent claude")
}

@Test func installTwiceWritesOneBackup() throws {
    let dir = tempFolder()
    let file = dir.appendingPathComponent("settings.json")
    try fixture("claude-settings").write(to: file)
    #expect(try HookInstaller.install(agent: .claude, configURL: file, hookPath: hookPath) != nil)
    #expect(try HookInstaller.install(agent: .claude, configURL: file, hookPath: hookPath) == nil)
    let backups = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.contains("swarm-backup") }
    #expect(backups.count == 1)
}
