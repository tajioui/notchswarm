// Called by Claude Code and Codex on every hook event. Reads the event JSON from stdin,
// keeps a few fields, updates one session file, prints nothing and always exits 0.
import Foundation
import SwarmCore

let arguments = CommandLine.arguments
var agent = Agent.claude
if let i = arguments.firstIndex(of: "--agent"), i + 1 < arguments.count, let named = Agent(rawValue: arguments[i + 1]) {
    agent = named
}

// Antigravity counts empty output as a failed hook; `{}` means "no decision".
if agent == .agy { FileHandle.standardOutput.write(Data("{}".utf8)) }

let input = FileHandle.standardInput.readDataToEndOfFile()
guard let event = HookEvent.decode(input, agent: agent) else { exit(0) }

let now = Date()
let found = ProcessTree.pick(ProcessTree.chain(from: getppid()))
let bundleID = found.appPath.flatMap { Bundle(path: $0)?.bundleIdentifier }

try? SessionStore.standard.update(agent: agent, sessionID: event.sessionID) { old in
    guard var r = reduce(old, event, now: now) else { return nil }
    if r.tty == nil { r.tty = found.tty }
    if r.app == nil { r.app = bundleID }
    if r.agentPID == nil { r.agentPID = found.agentPID }
    return r
}
exit(0)
