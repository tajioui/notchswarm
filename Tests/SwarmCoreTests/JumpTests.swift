import Foundation
import Testing
@testable import SwarmCore

@Test func jumpTargetPrefersOldestNeedsYou() {
    let o = Overview(records: [session("w", .thinking, since: t0.addingTimeInterval(9)),
                               session("late", .needsYou, since: t0.addingTimeInterval(5)),
                               session("early", .needsYou, since: t0.addingTimeInterval(1))], now: t0.addingTimeInterval(10))
    #expect(o.jumpTarget()?.sessionID == "early")
}

@Test func jumpTargetFallsBackToLatestChange() {
    let o = Overview(records: [session("a", .thinking, since: t0.addingTimeInterval(1)),
                               session("b", .done, since: t0.addingTimeInterval(3)),
                               session("c", .idle, since: t0.addingTimeInterval(4))], now: t0.addingTimeInterval(5))
    #expect(o.jumpTarget()?.sessionID == "b")
    #expect(Overview(records: [session("c", .idle)], now: t0).jumpTarget() == nil)
}

@Test func ghosttyScriptFocusesTheTty() throws {
    let s = try #require(JumpScript.source(bundleID: "com.mitchellh.ghostty", tty: "/dev/ttys004"))
    #expect(s.contains("tell application id \"com.mitchellh.ghostty\""))
    #expect(s.contains("focus (first terminal whose tty is \"/dev/ttys004\")"))
    #expect(s.contains("activate"))
}

@Test func terminalAndITermScriptsMatchTheTty() throws {
    for id in ["com.apple.Terminal", "com.googlecode.iterm2"] {
        let s = try #require(JumpScript.source(bundleID: id, tty: "/dev/ttys012"))
        #expect(s.contains("tell application id \"\(id)\""))
        #expect(s.contains("tty of") && s.contains("\"/dev/ttys012\""))
    }
}

@Test func unknownAppHasNoScript() {
    #expect(JumpScript.source(bundleID: "com.microsoft.VSCode", tty: "/dev/ttys004") == nil)
}

@Test func oddTtyIsRefused() {
    for tty in ["/dev/ttys004\" & (do shell script \"x\") & \"", "ttys004", "/dev/ttys004 ", "", "/dev/../etc"] {
        #expect(JumpScript.source(bundleID: "com.mitchellh.ghostty", tty: tty) == nil)
    }
}
