import AppKit
import ApplicationServices
import EventKit
import Intents
import IslandCore
import SwiftUI

extension Notification.Name {
    /// L'accueil vient de se terminer : les fonctions relisent ce qui a été autorisé (sans rien redemander).
    static let phareOnboardingFinished = Notification.Name("io.github.phhrt.phare.onboardingFinished")
}

/// Où en est l'accueil : fonctions cochées et étape affichée.
struct OnboardingState: Equatable {
    var features: Set<Onboarding.Feature> = Onboarding.essentials
    var index = 0
    /// Sens de l'animation (+1 : on avance).
    var direction = 1

    var steps: [Onboarding.Step] { Onboarding.steps(for: features) }
    var step: Onboarding.Step { steps[min(index, steps.count - 1)] }
}

@MainActor
extension IslandModel {
    func startOnboarding() {
        onboarding = OnboardingState()
        DebugLog.write("accueil: début")
    }

    func onboardingMove(_ step: Int) {
        guard var state = onboarding else { return }
        // En quittant le choix des fonctions, on les applique : les autorisations suivantes en dépendent.
        if state.step == .features, step > 0 { OnboardingSettings.apply(state.features) }
        state.direction = step
        state.index = max(0, min(state.steps.count - 1, state.index + step))
        onboarding = state
    }

    func finishOnboarding() {
        if let state = onboarding { OnboardingSettings.apply(state.features) }
        Prefs.onboardingDone = true
        onboarding = nil
        isExpanded = false
        NotificationCenter.default.post(name: .phareOnboardingFinished, object: nil)
        DebugLog.write("accueil: terminé")
    }
}

/// Fonctions choisies → réglages de l'app.
enum OnboardingSettings {
    static func keys(_ feature: Onboarding.Feature) -> [String] {
        switch feature {
        case .music: [Prefs.Key.showMusic]
        case .agenda: [Prefs.Key.agenda]
        case .reminders: [Prefs.Key.reminders]
        case .shelf: [Prefs.Key.shelf]
        case .levels: [Prefs.Key.levelHUD, Prefs.Key.replaceSystemHUD]
        case .claude: [Prefs.Key.agentAlerts, Prefs.Key.agentActivity, Prefs.Key.agentPermissions, Prefs.Key.claudeUsage]
        case .clipboard: [Prefs.Key.clipboardHistory]
        case .quickAdd: [Prefs.Key.quickAdd]
        case .weather: [Prefs.Key.weather]
        case .portal: [Prefs.Key.portal]
        case .prompter: [Prefs.Key.prompter]
        case .callControls: [Prefs.Key.callControls]
        }
    }

    static func apply(_ features: Set<Onboarding.Feature>) {
        for feature in Onboarding.Feature.allCases {
            for key in keys(feature) { UserDefaults.standard.set(features.contains(feature), forKey: key) }
        }
    }
}

/// Autorisations : état actuel et demande à macOS.
@MainActor
enum PermissionCenter {
    static func isGranted(_ p: Onboarding.Permission) -> Bool {
        switch p {
        case .calendar: EKEventStore.authorizationStatus(for: .event) == .fullAccess
        case .reminders: EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
        case .accessibility: AXIsProcessTrusted()
        case .focus: INFocusStatusCenter.default.authorizationStatus == .authorized
        }
    }

    static func request(_ p: Onboarding.Permission) {
        switch p {
        case .calendar:
            Task { _ = try? await EKEventStore().requestFullAccessToEvents() }
        case .reminders:
            Task { _ = try? await EKEventStore().requestFullAccessToReminders() }
        case .accessibility:
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            if !AXIsProcessTrustedWithOptions(options) {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
            }
        case .focus:
            INFocusStatusCenter.default.requestAuthorization { _ in }
        }
    }
}

/// L'accueil dans l'île : une étape à la fois, qui glisse de côté comme les pages.
struct OnboardingView: View {
    @Environment(IslandModel.self) private var model

    var body: some View {
        if let state = model.onboarding {
            VStack(spacing: 0) {
                ZStack(alignment: .topLeading) {
                    content(state)
                        .id(state.step)
                        .transition(.asymmetric(
                            insertion: .offset(x: 48 * CGFloat(state.direction)).combined(with: .opacity),
                            removal: .offset(x: -48 * CGFloat(state.direction)).combined(with: .opacity)))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                HStack(spacing: 5) {
                    ForEach(Array(state.steps.enumerated()), id: \.offset) { i, _ in
                        Capsule().fill(.primary.opacity(i == state.index ? 0.9 : 0.25))
                            .frame(width: i == state.index ? 16 : 6, height: 6)
                    }
                }
                .frame(height: Layout.pageDots)
            }
            .animation(.spring(response: 0.38, dampingFraction: 0.86), value: state)
        }
    }

    @ViewBuilder
    private func content(_ state: OnboardingState) -> some View {
        switch state.step {
        case .welcome:
            page(symbol: "light.beacon.max.fill", tint: .yellow, title: String(localized: "Bienvenue dans Phare"),
                 text: String(localized: "Ton encoche devient une île vivante : musique, agenda, fichiers, Claude Code… Quelques choix et c'est parti.")) {
                Button("Commencer") { model.onboardingMove(1) }.buttonStyle(TintedGlassButtonStyle(tint: .accentColor))
            }
        case .features:
            FeaturesStep(state: state)
        case .permission(let p):
            PermissionStep(permission: p)
        case .claudeCode:
            ClaudeStep()
        case .done:
            page(symbol: "checkmark.seal.fill", tint: .green, title: String(localized: "C'est prêt"), text: doneText(state)) {
                Button("Terminer") { model.finishOnboarding() }.buttonStyle(TintedGlassButtonStyle(tint: .green))
            }
        }
    }

    private func doneText(_ state: OnboardingState) -> String {
        var parts = [String(localized: "Survole l'encoche pour ouvrir Phare ; clic droit dessus pour les réglages.")]
        if state.features.contains(.quickAdd) { parts.append(String(localized: "⌥⌘I : ajout rapide.")) }
        if state.features.contains(.clipboard) { parts.append(String(localized: "⌥⌘V : presse-papiers.")) }
        return parts.joined(separator: " ")
    }

    private func page<Actions: View>(symbol: String, tint: Color, title: String, text: String,
                                     @ViewBuilder actions: () -> Actions) -> some View {
        HStack(alignment: .center, spacing: 16) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 56, height: 56)
                .glassEffect(.regular, in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 17, weight: .semibold))
                Text(text).font(.system(size: 12.5)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            HStack(spacing: 8) { actions() }
        }
        .frame(maxHeight: .infinity)
    }
}

/// Choix des fonctions : des tuiles à cocher.
private struct FeaturesStep: View {
    @Environment(IslandModel.self) private var model
    let state: OnboardingState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Choisis tes fonctions").font(.system(size: 15, weight: .semibold))
                Text("Tu pourras tout changer dans les réglages.").font(.system(size: 11.5)).foregroundStyle(.secondary)
                Spacer()
                Button { model.onboardingMove(-1) } label: { Text("Retour").foregroundStyle(.secondary) }.buttonStyle(.glass)
                Button("Continuer") { model.onboardingMove(1) }.buttonStyle(TintedGlassButtonStyle(tint: .accentColor))
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(Onboarding.Feature.allCases) { feature in
                    let on = state.features.contains(feature)
                    Button {
                        guard var s = model.onboarding else { return }
                        if on { s.features.remove(feature) } else { s.features.insert(feature) }
                        model.onboarding = s
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: feature.symbol).frame(width: 16)
                            Text(feature.title).lineLimit(1).minimumScaleFactor(0.8)
                            Spacer(minLength: 0)
                            Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(on ? Color.accentColor : .secondary)
                                .contentTransition(.symbolEffect(.replace))
                        }
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(on ? .primary : .secondary)
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .background(.primary.opacity(on ? 0.12 : 0.05), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .animation(.spring(duration: 0.2, bounce: 0.2), value: on)
                }
            }
        }
    }
}

/// Une autorisation : sa raison, puis « Autoriser » ; la coche verte arrive dès que macOS l'accorde.
private struct PermissionStep: View {
    @Environment(IslandModel.self) private var model
    let permission: Onboarding.Permission

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let granted = PermissionCenter.isGranted(permission)
            HStack(alignment: .center, spacing: 16) {
                Image(systemName: permission.symbol)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(granted ? .green : .primary)
                    .frame(width: 56, height: 56)
                    .glassEffect(.regular, in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text(permission.title).font(.system(size: 17, weight: .semibold))
                    Text(permission.reason).font(.system(size: 12.5)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                if granted {
                    Label("Autorisé", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.green)
                        .transition(.scale.combined(with: .opacity))
                    Button("Continuer") { model.onboardingMove(1) }.buttonStyle(TintedGlassButtonStyle(tint: .accentColor))
                } else {
                    Button { model.onboardingMove(1) } label: { Text("Plus tard").foregroundStyle(.secondary) }.buttonStyle(.glass)
                    Button("Autoriser") { PermissionCenter.request(permission) }.buttonStyle(TintedGlassButtonStyle(tint: .accentColor))
                }
            }
            .frame(maxHeight: .infinity)
            .animation(.spring(duration: 0.3, bounce: 0.25), value: granted)
        }
    }
}

/// Brancher Claude Code depuis l'accueil.
private struct ClaudeStep: View {
    @Environment(IslandModel.self) private var model
    @State private var connected = AgentConnector(.claude).isConnected
    @State private var error: String?

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            Image(systemName: "sparkles")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(connected ? .green : .orange)
                .frame(width: 56, height: 56)
                .glassEffect(.regular, in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text("Claude Code").font(.system(size: 17, weight: .semibold))
                Text(error ?? String(localized: "Phare ajoute ses hooks à ~/.claude/settings.json (une copie de sauvegarde est gardée) : tes sessions, leurs questions et leurs autorisations arrivent dans l'île."))
                    .font(.system(size: 12.5)).foregroundStyle(error == nil ? Color.secondary : Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if connected {
                Label("Connecté", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.green)
                    .transition(.scale.combined(with: .opacity))
                Button("Continuer") { model.onboardingMove(1) }.buttonStyle(TintedGlassButtonStyle(tint: .accentColor))
            } else {
                Button { model.onboardingMove(1) } label: { Text("Plus tard").foregroundStyle(.secondary) }.buttonStyle(.glass)
                Button("Connecter") {
                    do { try AgentConnector(.claude).connect(); connected = true; error = nil }
                    catch { self.error = error.localizedDescription }
                }
                .buttonStyle(TintedGlassButtonStyle(tint: .orange))
            }
        }
        .frame(maxHeight: .infinity)
        .animation(.spring(duration: 0.3, bounce: 0.25), value: connected)
    }
}
