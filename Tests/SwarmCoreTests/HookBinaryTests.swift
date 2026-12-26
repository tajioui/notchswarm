import Foundation
import Testing
@testable import SwarmCore

/// Folder holding the built products of this test run (debug).
var productsDirectory: URL { Bundle.module.bundleURL.deletingLastPathComponent() }

struct HookRun { var status: Int32; var stdout: Data; var stderr: Data }

func runHook(_ binary: URL, stdin: Data, stateDir: URL, agent: String = "claude") throws -> HookRun {
    let p = Process()
    p.executableURL = binary
    p.arguments = ["--agent", agent]
    p.environment = ["SWARM_STATE_DIR": stateDir.path]
    let input = Pipe(), output = Pipe(), errors = Pipe()
    p.standardInput = input
    p.standardOutput = output
    p.standardError = errors
    try p.run()
    input.fileHandleForWriting.write(stdin)
    try input.fileHandleForWriting.close()
    p.waitUntilExit()
    return HookRun(status: p.terminationStatus, stdout: output.fileHandleForReading.readDataToEndOfFile(),
                   stderr: errors.fileHandleForReading.readDataToEndOfFile())
}

func freshStateDir() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("swarm-hook-\(UUID().uuidString)/new/sessions")
}

@Test func hookCreatesMissingFolder() throws {
    let dir = freshStateDir()
    let r = try runHook(productsDirectory.appendingPathComponent("swarm-hook"), stdin: fixture("claude-UserPromptSubmit"), stateDir: dir)
    #expect(r.status == 0 && r.stdout.isEmpty && r.stderr.isEmpty)
    let file = dir.appendingPathComponent("claude-s1.json")
    let saved = try String(contentsOf: file, encoding: .utf8)
    #expect(saved.contains("\"thinking\""))
    #expect(!saved.contains("secret"))
}

@Test func hookIgnoresBadInput() throws {
    let inputs = [Data(), Data("garbage".utf8), Data(repeating: UInt8(ascii: "a"), count: 2_000_000),
                  Data("{\"hook_event_name\":\"Stop\"}".utf8)]
    for input in inputs {
        let dir = freshStateDir()
        let r = try runHook(productsDirectory.appendingPathComponent("swarm-hook"), stdin: input, stateDir: dir)
        #expect(r.status == 0 && r.stdout.isEmpty && r.stderr.isEmpty)
        let files = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        #expect(files.filter { $0.hasSuffix(".json") }.isEmpty)
    }
}

/// Release binary from `swift build -c release`; skipped when it hasn't been built.
let releaseHook = productsDirectory.deletingLastPathComponent().appendingPathComponent("release/swarm-hook")

@Test(.enabled(if: ProcessInfo.processInfo.environment["CI"] == nil
                && FileManager.default.isExecutableFile(atPath: releaseHook.path)))
func hookLatency() throws {
    let dir = freshStateDir()
    let input = fixture("claude-PreToolUse-subagent")
    var times: [Double] = []
    for _ in 0..<100 {
        let start = Date()
        _ = try runHook(releaseHook, stdin: input, stateDir: dir)
        times.append(Date().timeIntervalSince(start) * 1000)
    }
    let median = times.sorted()[50]
    print("swarm-hook median \(String(format: "%.1f", median)) ms")
    #expect(median < 15)
}
