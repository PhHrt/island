import AppKit
import IslandCore
import SwiftUI
import UniformTypeIdentifiers

/// Texte du prompteur, taille et vitesse, et démarrage.
struct PrompterSettings: View {
    @Environment(IslandModel.self) private var model
    @AppStorage(Prefs.Key.prompter) private var showButton = true
    @AppStorage(Prefs.Key.prompterText) private var text = ""
    @AppStorage(Prefs.Key.prompterFontSize) private var fontSize = 22.0
    @AppStorage(Prefs.Key.prompterSpeed) private var speed = PrompterClock.defaultSpeed
    @State private var openError: String?

    var body: some View {
        Form {
            Section {
                TextEditor(text: $text)
                    .font(.system(size: 13))
                    .frame(minHeight: 180)
                HStack {
                    Button("Coller le presse-papiers") {
                        if let s = NSPasteboard.general.string(forType: .string) { text = s }
                    }
                    Button("Ouvrir un fichier…") { openFile() }
                    Spacer()
                    let words = PrompterScript.wordCount(text)
                    if words > 0 {
                        Text(String(localized: "\(words) mots, environ \(PrompterScript.readingMinutes(text)) min à voix haute"))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if let openError {
                    Text(openError).font(.caption).foregroundStyle(.red)
                }
            } header: {
                Text("Texte")
            } footer: {
                Text("Fichiers texte, Markdown, RTF ou Word. Le texte reste sur ce Mac.")
            }
            Section("Lecture") {
                LabeledContent("Taille du texte") {
                    Slider(value: $fontSize, in: 16...34, step: 2) { EmptyView() }
                        .frame(width: 200)
                    Text(String(localized: "\(Int(fontSize)) pt")).monospacedDigit().frame(width: 44, alignment: .trailing)
                }
                LabeledContent("Vitesse de départ") {
                    Slider(value: $speed, in: PrompterClock.speedRange, step: PrompterClock.speedStep) { EmptyView() }
                        .frame(width: 200)
                    Text("\(Int(speed / PrompterClock.speedStep))").monospacedDigit().frame(width: 44, alignment: .trailing)
                }
                Toggle("Bouton prompteur dans l'île ouverte", isOn: $showButton)
                Button(model.prompterOn ? "Fermer le prompteur" : "Démarrer le prompteur") {
                    model.prompterOn ? model.stopPrompter() : model.startPrompter()
                }
                .disabled(PrompterScript.clean(text).isEmpty && !model.prompterOn)
            }
            Section {
                Text("Le texte défile sous l'encoche, juste sous la caméra : tu lis en gardant le regard vers l'objectif. Il démarre après 2 secondes. Clic sur l'île : pause ou reprise. Molette ou trackpad : avancer ou reculer. Tortue et lièvre : vitesse. L'île reste ouverte jusqu'à ce que tu fermes le prompteur (croix, ou menu Phare).")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func openFile() {
        let panel = NSOpenPanel()
        var types: [UTType] = [.plainText, .rtf, .rtfd]
        if let md = UTType(filenameExtension: "md") { types.append(md) }
        if let docx = UTType(filenameExtension: "docx") { types.append(docx) }
        panel.allowedContentTypes = types
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if let attributed = try? NSAttributedString(url: url, options: [:], documentAttributes: nil) {
            text = attributed.string
            openError = nil
        } else if let plain = try? String(contentsOf: url, encoding: .utf8) {
            text = plain
            openError = nil
        } else {
            openError = String(localized: "Impossible de lire ce fichier.")
        }
    }
}
