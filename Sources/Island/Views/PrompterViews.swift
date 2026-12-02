import IslandCore
import SwiftUI

/// Prompteur : le texte défile juste sous l'encoche, donc près de la caméra, pour lire en gardant le regard
/// vers l'objectif. Un clic sur le texte met en pause ; la molette avance ou recule.
struct PrompterView: View {
    @Environment(IslandModel.self) private var model
    @AppStorage(Prefs.Key.prompterText) private var rawText = ""
    @AppStorage(Prefs.Key.prompterFontSize) private var fontSize = 22.0

    private var text: String { PrompterScript.clean(rawText) }

    var body: some View {
        VStack(spacing: 4) {
            if text.isEmpty {
                emptyState
            } else {
                scroller
            }
            controls
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 8)
    }

    private var scroller: some View {
        GeometryReader { geo in
            TimelineView(.animation(paused: !model.prompter.isRunning)) { ctx in
                let offset = model.prompter.offset(at: ctx.date, maxOffset: model.prompterMaxOffset)
                Text(text)
                    .font(.system(size: fontSize, weight: .semibold, design: .rounded))
                    .lineSpacing(fontSize * 0.25)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white)
                    .frame(width: geo.size.width)
                    .fixedSize(horizontal: false, vertical: true)
                    // Défilement possible : jusqu'à ce que la dernière ligne arrive en haut, près de la caméra.
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                        model.prompterMaxOffset = max(0, Double(height - fontSize * 1.5))
                    }
                    .padding(.top, 6)
                    .offset(y: -offset)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            .clipped()
            .mask(LinearGradient(stops: [.init(color: .black.opacity(0.35), location: 0),
                                         .init(color: .black, location: 0.12),
                                         .init(color: .black, location: 0.78),
                                         .init(color: .clear, location: 1)],
                                 startPoint: .top, endPoint: .bottom))
            .contentShape(Rectangle())
            .onTapGesture { model.togglePrompterPause() }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Text("Pas encore de texte").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
            Text("Colle ou ouvre ton texte dans Réglages > Prompteur.")
                .font(.system(size: 12)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var controls: some View {
        let running = model.prompter.isRunning
        return HStack(spacing: 14) {
            Button { model.togglePrompterPause() } label: {
                Image(systemName: running ? "pause.fill" : "play.fill").frame(width: 16)
            }
            .help(running ? "Pause" : "Reprendre")
            Button { model.prompter.restart(at: Date()) } label: { Image(systemName: "backward.end.fill") }
                .help("Revenir au début")
            Spacer()
            Button { model.changePrompterSpeed(by: -1) } label: { Image(systemName: "tortoise.fill") }
                .help("Moins vite")
                .disabled(model.prompter.speed <= PrompterClock.speedRange.lowerBound)
            Text(String(localized: "Vitesse \(Int(model.prompter.speed / PrompterClock.speedStep))"))
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 62)
            Button { model.changePrompterSpeed(by: 1) } label: { Image(systemName: "hare.fill") }
                .help("Plus vite")
                .disabled(model.prompter.speed >= PrompterClock.speedRange.upperBound)
            Spacer()
            Button { model.stopPrompter() } label: { Image(systemName: "xmark.circle.fill") }
                .help("Fermer le prompteur")
        }
        .buttonStyle(.plain)
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(.white.opacity(0.75))
        .frame(height: 22)
    }
}

/// Bouton de la ligne d'état qui ouvre le prompteur.
struct PrompterButton: View {
    @Environment(IslandModel.self) private var model

    var body: some View {
        Button { model.startPrompter() } label: { Image(systemName: "text.aligncenter").foregroundStyle(.secondary) }
            .buttonStyle(.plain)
            .help("Prompteur : faire défiler ton texte sous la caméra")
    }
}
