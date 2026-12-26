import Foundation
import Testing
@testable import SwarmCore

func scratchFile(_ contents: String) throws -> URL {
    let url = tempFolder().appendingPathComponent("swarm-hook-src")
    try Data(contents.utf8).write(to: url)
    return url
}

@Test func hookBinaryCopiesWhenMissing() throws {
    let src = try scratchFile("v1")
    let dest = tempFolder().appendingPathComponent("Swarm/bin/swarm-hook")
    let path = try HookBinary.ensureInstalled(from: src, to: dest)
    #expect(path == dest.path)
    #expect(try Data(contentsOf: dest) == Data("v1".utf8))
    #expect(FileManager.default.isExecutableFile(atPath: dest.path))
}

@Test func hookBinaryReplacesWhenDifferent() throws {
    let dest = tempFolder().appendingPathComponent("bin/swarm-hook")
    try HookBinary.ensureInstalled(from: scratchFile("v1"), to: dest)
    try HookBinary.ensureInstalled(from: scratchFile("v2"), to: dest)
    #expect(try Data(contentsOf: dest) == Data("v2".utf8))
}

@Test func hookBinaryLeavesSameFileAlone() throws {
    let src = try scratchFile("same")
    let dest = tempFolder().appendingPathComponent("bin/swarm-hook")
    try HookBinary.ensureInstalled(from: src, to: dest)
    let old = Date(timeIntervalSince1970: 1_000_000_000)
    try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: dest.path)
    try HookBinary.ensureInstalled(from: src, to: dest)
    let mtime = try FileManager.default.attributesOfItem(atPath: dest.path)[.modificationDate] as? Date
    #expect(mtime == old)
}

@Test func detectsAgentsByFolder() throws {
    let home = tempFolder()
    #expect(AgentDetection.detected(home: home).isEmpty)
    try FileManager.default.createDirectory(at: home.appendingPathComponent(".codex"), withIntermediateDirectories: true)
    #expect(AgentDetection.detected(home: home) == [.codex])
    try FileManager.default.createDirectory(at: home.appendingPathComponent(".claude"), withIntermediateDirectories: true)
    #expect(AgentDetection.detected(home: home) == [.claude, .codex])
}

@Test func previewShowsCommandAndEvents() {
    let text = HookInstaller.preview(agent: .codex, hookPath: "/a b/swarm-hook")
    #expect(text.contains("'/a b/swarm-hook' --agent codex"))
    #expect(text.contains("\"timeout\" : 5"))
    for event in HookInstaller.codexEvents { #expect(text.contains(event)) }
}

@Test func isInstalledReadsTheFile() throws {
    let file = tempFolder().appendingPathComponent("settings.json")
    #expect(!HookInstaller.isInstalled(configURL: file))
    try HookInstaller.install(agent: .claude, configURL: file, hookPath: hookPath)
    #expect(HookInstaller.isInstalled(configURL: file))
}
