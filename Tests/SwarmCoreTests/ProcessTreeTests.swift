import Foundation
import Testing
@testable import SwarmCore

let claudePath = "/Users/u/.local/share/claude/versions/bundles/x/claude.app/Contents/MacOS/claude"

@Test func pickFindsAgentTtyAndAppAboveAgent() {
    let chain = [ProcessLink(pid: 10, path: "/bin/sh", tty: "/dev/ttys004"),
                 ProcessLink(pid: 9, path: claudePath, tty: "/dev/ttys004"),
                 ProcessLink(pid: 8, path: "/bin/zsh", tty: "/dev/ttys004"),
                 ProcessLink(pid: 7, path: "/Applications/Ghostty.app/Contents/MacOS/ghostty", tty: nil)]
    let p = ProcessTree.pick(chain)
    #expect(p.agentPID == 9 && p.tty == "/dev/ttys004" && p.appPath == "/Applications/Ghostty.app")
}

@Test func pickWithoutAgentStillFindsApp() {
    let chain = [ProcessLink(pid: 5, path: "/bin/zsh", tty: "/dev/ttys001"),
                 ProcessLink(pid: 4, path: "/Applications/Utilities/Terminal.app/Contents/MacOS/Terminal", tty: nil)]
    let p = ProcessTree.pick(chain)
    #expect(p.agentPID == nil && p.tty == "/dev/ttys001")
    #expect(p.appPath == "/Applications/Utilities/Terminal.app")
}

@Test func pickNestedHeadlessAgentSkipsOuterAgentBundle() {
    // Observed in probes.md: headless claude started from inside an interactive claude in Ghostty.
    let chain = [ProcessLink(pid: 22265, path: claudePath, tty: nil),
                 ProcessLink(pid: 22254, path: "/bin/zsh", tty: nil),
                 ProcessLink(pid: 1613, path: claudePath, tty: "/dev/ttys006"),
                 ProcessLink(pid: 1233, path: "/bin/zsh", tty: "/dev/ttys006"),
                 ProcessLink(pid: 1230, path: "/usr/bin/login", tty: "/dev/ttys006"),
                 ProcessLink(pid: 687, path: "/Applications/Ghostty.app/Contents/MacOS/ghostty", tty: nil)]
    let p = ProcessTree.pick(chain)
    #expect(p.agentPID == 22265 && p.tty == "/dev/ttys006" && p.appPath == "/Applications/Ghostty.app")
}

@Test func pickUsesOutermostBundle() {
    let chain = [ProcessLink(pid: 3, path: "/opt/homebrew/bin/codex", tty: "/dev/ttys009"),
                 ProcessLink(pid: 2, path: "/Applications/Visual Studio Code.app/Contents/Frameworks/Code Helper (Plugin).app/Contents/MacOS/Code Helper (Plugin)", tty: nil)]
    let p = ProcessTree.pick(chain)
    #expect(p.agentPID == 3 && p.appPath == "/Applications/Visual Studio Code.app")
}

@Test func chainStartsAtGivenPid() {
    let chain = ProcessTree.chain(from: getpid())
    #expect(chain.first?.pid == getpid())
    #expect(!(chain.first?.path.isEmpty ?? true))
    #expect(chain.count >= 2)
}
