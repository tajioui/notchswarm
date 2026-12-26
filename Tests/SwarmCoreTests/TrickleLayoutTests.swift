import Foundation
import Testing
@testable import SwarmCore

func node(_ name: String, _ value: Int, _ children: [FlowNode] = []) -> FlowNode {
    FlowNode(name: name, value: value, children: children)
}

let sampleTree = node("all", 400, [
    node("webapp", 300, [node("lead", 200, [node("opus", 200)]), node("Explore", 100, [node("haiku", 60), node("opus", 40)])]),
    node("horbach", 100, [node("codex", 100, [node("gpt", 100)])]),
])

func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }

@Test func layoutRowsSpanTheWidth() {
    let blocks = trickleLayout(sampleTree, width: 402)
    for row in 0...2 {
        let r = blocks.filter { $0.row == row }.sorted { $0.x < $1.x }
        #expect(close(r.first!.x, 0) && close(r.last!.x + r.last!.width, 402))
    }
    let projects = blocks.filter { $0.row == 0 }
    #expect(projects.map(\.path) == [["webapp"], ["horbach"]])
    #expect(close(projects[0].width, 300) && close(projects[1].x, 302) && projects[0].value == 300)
}

@Test func layoutChildrenStayInsideParent() {
    let blocks = trickleLayout(sampleTree, width: 402)
    for b in blocks where b.row > 0 {
        let parent = blocks.first { $0.path == Array(b.path.dropLast()) }!
        #expect(b.x >= parent.x - 1e-9 && b.x + b.width <= parent.x + parent.width + 1e-9)
    }
    #expect(blocks.filter { $0.row == 2 }.map { $0.path.joined(separator: "/") }
            == ["webapp/lead/opus", "webapp/Explore/haiku", "webapp/Explore/opus", "horbach/codex/gpt"])
}

@Test func layoutKeepsGaps() {
    let blocks = trickleLayout(sampleTree, width: 402)
    for row in 0...2 {
        let r = blocks.filter { $0.row == row }.sorted { $0.x < $1.x }
        for (a, b) in zip(r, r.dropFirst()) { #expect(close(b.x - (a.x + a.width), 2)) }
    }
}

@Test func layoutDropsZeroNodes() {
    let tree = node("all", 10, [node("a", 10, [node("lead", 10, [node("m", 10)])]), node("b", 0, [node("lead", 0)])])
    #expect(trickleLayout(tree, width: 100).allSatisfy { $0.path.first == "a" && close($0.width, 100) })
}

@Test func layoutNarrowParentDropsInnerGaps() {
    let tree = node("all", 1000, [node("big", 997, [node("lead", 997)]), node("tiny", 3, [node("x", 1), node("y", 1), node("z", 1)])])
    let kids = trickleLayout(tree, width: 300).filter { $0.row == 1 && $0.path.first == "tiny" }
    #expect(kids.count == 3 && kids.allSatisfy { $0.width > 0 })
}

@Test func layoutEmptyTreeIsEmpty() {
    #expect(trickleLayout(node("all", 0), width: 300).isEmpty)
    #expect(trickleLayout(node("all", 0, [node("a", 0)]), width: 300).isEmpty)
}
