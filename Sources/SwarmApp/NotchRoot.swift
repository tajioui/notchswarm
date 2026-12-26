import SwiftUI
import SwarmCore

/// Everything drawn at the notch, for the current look and placement.
struct NotchRoot: View {
    @ObservedObject var model: SwarmModel
    let canvas: CGSize

    var body: some View {
        let o = model.overview
        ZStack(alignment: .topLeading) {
            if model.placement == .beside, let slot = model.slotLocal {
                BesideIsland(notch: model.notchLocal, slot: slot) {
                    DotRow(overview: o, orbit: true, heat: model.prefs.heat)
                }
                .opacity(o.visible ? 1 : 0)
            } else {
                UnderStrip(notch: model.notch, width: DotRow.width(o, orbit: true), height: 22) {
                    DotRow(overview: o, orbit: true, heat: model.prefs.heat)
                }
                .opacity(o.visible ? (model.faded ? 0.15 : 1) : 0)
                .scaleEffect(o.visible ? 1 : 0.92, anchor: .top)
                .frame(width: canvas.width, alignment: .top)
            }
        }
        .frame(width: canvas.width, height: canvas.height, alignment: .topLeading)
        .animation(Theme.spring, value: o)
        .animation(.easeOut(duration: 0.2), value: model.faded)
        .animation(Theme.spring, value: model.placement)
    }
}
