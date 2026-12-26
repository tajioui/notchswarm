import SwiftUI
import SwarmCore

enum Theme {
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
