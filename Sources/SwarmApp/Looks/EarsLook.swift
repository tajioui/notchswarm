import SwiftUI
import SwarmCore

/// Ears: counts instead of dots. "● working" on the left, "✋ waiting" (or "✓ done") on the right.
struct EarsCounts: View {
    let overview: Overview
    /// Beside: both counts side by side in the slot. Under: pushed to the two ends of the row.
    var spread = false

    var body: some View {
        HStack(spacing: 8) {
            if overview.working > 0 || !spread {
                HStack(spacing: 4) {
                    PulseDot(color: Theme.color(overview.working > 0 ? .thinking : .idle),
                             speed: overview.working > 0 ? Theme.pulse(.thinking) : 0, size: 6)
                    Text("\(overview.working)")
                }
            }
            if spread { Spacer(minLength: 0) }
            if overview.needsYou > 0 {
                HStack(spacing: 3) {
                    Image(systemName: "hand.raised.fill").foregroundColor(Theme.color(.needsYou))
                    Text("\(overview.needsYou)")
                }
            } else if overview.done > 0 {
                HStack(spacing: 3) {
                    Image(systemName: "checkmark").foregroundColor(Theme.color(.done))
                    Text("\(overview.done)")
                }
            }
        }
        .font(.system(size: 11, weight: .semibold, design: .rounded))
        .foregroundColor(.white.opacity(0.85))
        .padding(.horizontal, spread ? 14 : 0)
    }
}
