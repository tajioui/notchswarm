import SwiftUI
import SwarmCore

enum Theme {
    /// Agent-kind colours, validated on black (dataviz validator, all pairs, 26.12.2026).
    static func color(_ slot: TypePalette.Slot) -> Color {
        switch slot {
        case .explore: hex(0x338CED)
        case .plan: hex(0xE76624)
        case .general: hex(0x00A888)
        case .otherSubagent: hex(0x6B6B6B)
        case .agent: hex(0xC4C4C4)
        }
    }

    static func hex(_ v: UInt32) -> Color {
        Color(red: Double(v >> 16 & 0xFF) / 255, green: Double(v >> 8 & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }

    static func color(_ phase: Phase) -> Color {
        switch phase {
        case .thinking: Color(red: 0.62, green: 0.48, blue: 1.0)
        case .tool: Color(red: 0.50, green: 0.56, blue: 1.0)
        case .needsYou: Color(red: 1.0, green: 0.70, blue: 0.16)
        case .done: Color(red: 0.28, green: 0.86, blue: 0.52)
        case .failed: Color(red: 1.0, green: 0.32, blue: 0.36)
        case .idle: Color(white: 0.45)
        }
    }

    /// Pulse speed in radians per second; 0 = steady.
    static func pulse(_ phase: Phase) -> Double {
        switch phase {
        case .tool: 7
        case .needsYou: 5
        case .thinking: 2
        default: 0
        }
    }

    static let spring = Animation.spring(response: 0.42, dampingFraction: 0.78)
}

func wave(_ t: Double, _ speed: Double) -> Double { 0.5 + 0.5 * sin(t * speed) }

/// Hover that works in a panel that is never active: compares the polled pointer with the view's frame.
struct PointerHover: ViewModifier {
    let pointer: CGPoint?
    let action: (Bool) -> Void

    func body(content: Content) -> some View {
        content.background(GeometryReader { g in
            let inside = pointer.map { g.frame(in: .named(canvasSpace)).contains($0) } ?? false
            Color.clear.onChange(of: inside, initial: true) { _, now in action(now) }
        })
    }
}

let canvasSpace = "swarm-canvas"

extension View {
    func pointerHover(_ pointer: CGPoint?, _ action: @escaping (Bool) -> Void) -> some View {
        modifier(PointerHover(pointer: pointer, action: action))
    }
}
