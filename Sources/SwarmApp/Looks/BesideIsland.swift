import SwiftUI

/// Beside placement: a black extension of the notch into the menu bar slot on its right.
struct BesideIsland<Content: View>: View {
    let notch: CGRect
    let slot: CGRect
    @ViewBuilder let content: Content

    var body: some View {
        ZStack(alignment: .topLeading) {
            NotchShape(bottom: 8)
                .fill(Color.black)
                .frame(width: slot.maxX - notch.minX + 12, height: notch.height)
                .offset(x: notch.minX - 6)
            content
                .frame(width: slot.width, height: notch.height)
                .offset(x: slot.minX)
        }
    }
}
