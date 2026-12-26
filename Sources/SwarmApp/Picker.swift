import SwiftUI
import SwarmCore

/// Right-click the notch: pick a look (hover previews it on the real notch), the moments, placement, and more.
struct PickerCard: View {
    @ObservedObject var model: SwarmModel
    var onQuit: () -> Void = {}

    static let width: CGFloat = 452
    static let height: CGFloat = 358

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ForEach(Look.allCases, id: \.self) { look in
                    LookTile(look: look, overview: model.shown, selected: model.prefs.look == look, pointer: model.pointer)
                        .pointerHover(model.pointer) { inside in
                            if inside { model.previewLook = look } else if model.previewLook == look { model.previewLook = nil }
                        }
                        .onTapGesture { model.prefs.look = look }
                }
            }
            VStack(alignment: .leading, spacing: 5) {
                Toggle("Keep done & failed lit until checked", isOn: $model.prefs.stickyDone)
                Toggle("Drop down when a session needs you", isOn: $model.prefs.dropDown)
                Toggle("Ripple when a session is done", isOn: $model.prefs.ripple)
                Toggle("Waiting heat: the dot warms up the longer it waits", isOn: $model.prefs.heat)
                Toggle("Peek at all sessions on hover", isOn: $model.prefs.peek)
                Toggle("Click to jump to the session's terminal", isOn: $model.prefs.jump)
                Toggle("Global shortcut (⌃⌥J) to jump to next session", isOn: $model.prefs.hotkey)
            }
            .toggleStyle(.checkbox)
            HStack {
                Text("Place").foregroundColor(.white.opacity(0.6))
                Picker("", selection: $model.prefs.placement) {
                    ForEach(Placement.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 210)
                Text(model.placement == .beside ? "beside the notch" : "under the notch")
                    .foregroundColor(.white.opacity(0.4))
            }
            AgentsRow(model: model)
            if let error = model.connectError {
                Text(error).foregroundColor(Theme.color(.failed)).lineLimit(1)
            }
            HStack(spacing: 16) {
                Toggle("Open at login", isOn: $model.prefs.launchAtLogin)
                Toggle("Demo sessions", isOn: $model.demo)
                Spacer()
                Button("Quit Swarm", action: onQuit)
            }
            .toggleStyle(.checkbox)
        }
        .font(.system(size: 12))
        .foregroundColor(.white.opacity(0.9))
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 14)
        .frame(width: Self.width, height: Self.height, alignment: .topLeading)
        .environment(\.colorScheme, .dark)
        .tint(Theme.color(.thinking))
    }
}

/// A small live notch showing one look.
struct LookTile: View {
    let look: Look
    let overview: Overview
    let selected: Bool
    let pointer: CGPoint?
    @State private var hover = false

    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(hover ? 0.10 : 0.05))
                miniNotch.padding(.top, 0)
            }
            .frame(width: 96, height: 58)
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9)
                .stroke(selected ? Theme.color(.thinking) : Color.white.opacity(0.12), lineWidth: selected ? 1.5 : 1))
            Text(look.title).font(.system(size: 11, weight: selected ? .semibold : .regular))
                .foregroundColor(.white.opacity(selected ? 1 : 0.65))
        }
        .contentShape(Rectangle())
        .pointerHover(pointer) { hover = $0 }
    }

    @ViewBuilder var miniNotch: some View {
        let band = CGSize(width: 44, height: 14)
        switch look {
        case .glow:
            ZStack(alignment: .top) {
                GlowLook(phase: overview.top, size: band, band: band).frame(width: 60)
                NotchShape(top: 4, bottom: 6).fill(Color.black).frame(width: band.width + 8, height: band.height)
            }
        case .ears:
            VStack(spacing: 0) {
                Color.clear.frame(height: band.height)
                EarsCounts(overview: overview, spread: true).scaleEffect(0.8).frame(height: 16)
            }
            .frame(width: 84)
            .background(IslandShape(band: band, top: 4, bottom: 7).fill(Color.black))
        case .swarm, .pips:
            VStack(spacing: 0) {
                Color.clear.frame(height: band.height)
                DotRow(overview: overview, orbit: look == .swarm, react: false)
                    .scaleEffect(look == .swarm ? 0.7 : 0.6).frame(width: 82, height: 20)
            }
            .frame(width: 84)
            .background(IslandShape(band: band, top: 4, bottom: 7).fill(Color.black))
        }
    }
}
