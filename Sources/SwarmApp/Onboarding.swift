import SwiftUI
import SwarmCore

enum OnboardingStep: Equatable {
    /// A few seconds of demo sessions on the notch before anything is asked.
    case demo
    case ask
    case connected
}

/// First run: what was found, one Connect button, what it adds, Undo.
struct OnboardingCard: View {
    @ObservedObject var model: SwarmModel

    static let width: CGFloat = 452

    static func height(_ model: SwarmModel) -> CGFloat {
        switch model.onboarding {
        case .connected: return model.connected[.codex] == true ? 196 : 158
        default: return 140 + (model.showWhatAdds ? 176 : 0) + (model.connectError == nil ? 0 : 34)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if model.onboarding == .connected { connectedView } else { askView }
        }
        .font(.system(size: 12))
        .foregroundColor(.white.opacity(0.9))
        .padding(.horizontal, 18)
        .padding(.top, 10)
        .padding(.bottom, 14)
        .frame(width: Self.width, alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: true)
        .environment(\.colorScheme, .dark)
        .tint(Theme.color(.thinking))
    }

    var found: [Agent] { AgentDetection.detected() }

    @ViewBuilder var askView: some View {
        Text("Swarm shows every Claude Code and Codex session on your notch.")
            .font(.system(size: 13, weight: .semibold)).foregroundColor(.white)
        HStack(spacing: 14) {
            Text("Found on this Mac:").foregroundColor(.white.opacity(0.6))
            ForEach(Agent.allCases, id: \.self) { a in
                let ok = found.contains(a)
                Label(a == .claude ? "Claude Code" : "Codex", systemImage: ok ? "checkmark" : "minus")
                    .foregroundColor(ok ? .white : .white.opacity(0.35))
            }
        }
        if let error = model.connectError {
            Text(error).foregroundColor(Theme.color(.failed)).lineLimit(2)
        }
        HStack(spacing: 14) {
            Button(found.isEmpty ? "Nothing to connect" : "Connect") { model.connectAll() }
                .buttonStyle(.borderedProminent)
                .disabled(found.isEmpty)
            Button(model.showWhatAdds ? "What this adds ⌄" : "What this adds ›") { model.showWhatAdds.toggle() }
                .buttonStyle(.plain).foregroundColor(.white.opacity(0.6))
            Spacer()
            Button("Not now") { model.finishOnboarding() }
                .buttonStyle(.plain).foregroundColor(.white.opacity(0.45))
        }
        if model.showWhatAdds {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Your settings are backed up first. Only these entries are added, and Undo removes exactly them. The hook keeps the session id, event, tool name and folder name; never prompts or output. No network.")
                        .foregroundColor(.white.opacity(0.6))
                    ForEach(found, id: \.self) { a in
                        Text(Connector.tilde(HookInstaller.configURL(for: a))).fontWeight(.semibold)
                        Text(HookInstaller.preview(agent: a, hookPath: Paths.hookBinary.path))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(.white.opacity(0.75))
                            .textSelection(.enabled)
                    }
                }
            }
            .frame(height: 166)
        }
    }

    @ViewBuilder var connectedView: some View {
        Label("Connected. Your old settings are backed up next to them.", systemImage: "checkmark.circle.fill")
            .font(.system(size: 13, weight: .semibold)).foregroundColor(.white)
        Text("New sessions show up on the notch. Sessions already running appear after their next step.")
            .foregroundColor(.white.opacity(0.6))
        if model.connected[.codex] == true {
            Text("Codex asks once to trust new hooks: type /hooks in Codex and trust swarm-hook.")
                .foregroundColor(Theme.color(.needsYou))
        }
        Text("Tip: right-click the notch to change the look.").foregroundColor(.white.opacity(0.6))
        HStack(spacing: 14) {
            Button("Done") { model.finishOnboarding() }.buttonStyle(.borderedProminent)
            Button("Undo") { model.disconnectAll() }.buttonStyle(.plain).foregroundColor(.white.opacity(0.6))
        }
    }
}

/// The picker's agents row: connect or disconnect each agent found on this Mac.
struct AgentsRow: View {
    @ObservedObject var model: SwarmModel

    var body: some View {
        HStack(spacing: 14) {
            Text("Agents").foregroundColor(.white.opacity(0.6))
            ForEach(AgentDetection.detected(), id: \.self) { a in
                let on = model.connected[a] == true
                HStack(spacing: 5) {
                    Circle().fill(on ? Theme.color(.done) : Color.white.opacity(0.3)).frame(width: 6, height: 6)
                    Text(a == .claude ? "Claude Code" : "Codex")
                    Button(on ? "Disconnect" : "Connect") {
                        model.connectError = on ? Connector.disconnect([a]) : Connector.connect([a])
                        model.refreshConnected()
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(Theme.color(.thinking))
                }
            }
            Spacer()
        }
    }
}
