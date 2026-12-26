import SwiftUI
import SwarmCore

/// Everything drawn at the notch, for the current look and placement.
struct NotchRoot: View {
    @ObservedObject var model: SwarmModel
    let canvas: CGSize
    var onPick: (SessionRecord) -> Void = { _ in }
    var onNotchClick: () -> Void = {}
    var onQuit: () -> Void = {}

    var body: some View {
        let o = model.shown
        let notch = model.notchLocal
        let under = model.underSize
        let island = under ?? model.notch
        ZStack(alignment: .topLeading) {
            if model.look == .glow && o.visible {
                GlowLook(phase: o.top, size: island, band: model.notch)
                    .frame(width: island.width + 16)
                    .offset(x: notch.midX - (island.width + 16) / 2)
                    .transition(.opacity)
            }
            if model.placement == .beside, let slot = model.slotLocal, model.look != .glow, o.visible {
                BesideIsland(notch: notch, slot: slot) {
                    LookRow(look: model.look, overview: o, heat: model.prefs.heat, react: model.prefs.ripple)
                }
                .transition(.opacity)
            }
            if let under {
                UnderIsland(model: model, size: under, onPick: onPick, onQuit: onQuit)
                    .opacity(model.faded && !model.peekOpen && !model.pickerOpen && !model.cardOpen ? 0.15 : 1)
                    .offset(x: notch.midX - under.width / 2 - 6)
                    .transition(.scale(scale: 0.92, anchor: .top).combined(with: .opacity))
            }
            // The notch band (and the Beside slot) take clicks; everything else lets them through.
            Color.clear.contentShape(Rectangle())
                .frame(width: notch.width + 12, height: notch.height)
                .offset(x: notch.minX - 6)
                .onTapGesture { onNotchClick() }
            if model.placement == .beside, let slot = model.slotLocal {
                Color.clear.contentShape(Rectangle())
                    .frame(width: slot.width, height: notch.height)
                    .offset(x: slot.minX)
                    .onTapGesture { onNotchClick() }
            }
        }
        .overlayPreferenceValue(DotAnchorKey.self) { anchors in
            EffectsLayer(effects: model.effects, anchors: anchors,
                         fallback: CGPoint(x: notch.midX, y: island.height - max(model.lookRowHeight, 12) / 2))
        }
        .frame(width: canvas.width, height: canvas.height, alignment: .topLeading)
        .coordinateSpace(name: canvasSpace)
        .animation(Theme.spring, value: o)
        .animation(Theme.spring, value: model.banner)
        .animation(Theme.spring, value: model.peekOpen)
        .animation(Theme.spring, value: model.pickerOpen)
        .animation(Theme.spring, value: model.onboarding)
        .animation(Theme.spring, value: model.showWhatAdds)
        .animation(Theme.spring, value: model.look)
        .animation(.easeOut(duration: 0.2), value: model.faded)
        .animation(Theme.spring, value: model.placement)
    }
}

/// The black shape hanging from the notch: banner, look row, or the peek list.
struct UnderIsland: View {
    @ObservedObject var model: SwarmModel
    let size: CGSize
    var onPick: (SessionRecord) -> Void
    var onQuit: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: model.notch.height)
            if model.cardOpen {
                if model.lookRowHeight > 0 {
                    LookRow(look: model.look, overview: model.shown, heat: model.prefs.heat, spread: true, react: false,
                            gap: model.shownGap)
                        .frame(width: size.width, height: model.lookRowHeight)
                }
                OnboardingCard(model: model).transition(.opacity)
            } else if model.pickerOpen {
                if model.lookRowHeight > 0 {
                    LookRow(look: model.look, overview: model.shown, heat: model.prefs.heat, spread: true, react: false,
                            gap: model.shownGap)
                        .frame(width: size.width, height: model.lookRowHeight)
                }
                PickerCard(model: model, onQuit: onQuit).transition(.opacity)
            } else if model.peekOpen {
                PeekPanel(model: model, onPick: onPick)
                    .transition(.opacity)
            } else {
                if model.showBanner, let b = model.banner {
                    BannerRow(banner: b).frame(height: SwarmModel.bannerHeight).transition(.opacity)
                }
                if model.lookRowHeight > 0 {
                    LookRow(look: model.look, overview: model.overview, heat: model.prefs.heat, spread: true,
                            react: model.prefs.ripple, gap: model.dotGap)
                        .frame(width: size.width, height: model.lookRowHeight)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(width: size.width + 12, height: size.height, alignment: .top)
        .background(IslandShape(band: model.notch, bottom: model.peekOpen || model.pickerOpen || model.cardOpen ? 18 : (model.showBanner ? 14 : 10))
            .fill(Color.black))
        .clipped()
    }
}
