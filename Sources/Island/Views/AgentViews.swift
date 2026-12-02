import IslandCore
import SwiftUI

/// Couleur de chaque agent : la pastille devant son nom.
extension AgentKind {
    var tint: Color {
        switch self {
        case .claude: Color(red: 0.85, green: 0.47, blue: 0.34)
        case .codex: Color(red: 0.30, green: 0.78, blue: 0.55)
        case .gemini: Color(red: 0.36, green: 0.56, blue: 0.98)
        }
    }
}

/// Pastille de couleur d'un agent.
struct AgentDot: View {
    let kind: AgentKind
    var size: CGFloat = 7

    var body: some View {
        Circle().fill(kind.tint).frame(width: size, height: size)
    }
}

/// Pastille et nom de l'agent, en petit (à côté d'une session ou en tête d'une carte).
struct AgentBadge: View {
    let kind: AgentKind

    var body: some View {
        HStack(spacing: 4) {
            AgentDot(kind: kind, size: 6)
            Text(kind.name)
        }
    }
}

/// Demande d'autorisation d'un agent : Autoriser ou Refuser sans changer de fenêtre (Claude Code, Codex).
/// Sans réponse, la demande expire et l'agent demande dans le terminal.
/// Gemini CLI ne laisse pas répondre : la carte prévient et propose de revenir au terminal.
struct PermissionCard: View {
    @Environment(IslandModel.self) private var model
    let request: PermissionRequest
    let decide: (PermissionDecision) -> Void

    var body: some View {
        HStack(spacing: 12) {
            AgentCharacterView(mood: .curious)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    AgentDot(kind: request.agent, size: 6)
                    Text(request.isNotice ? String(localized: "\(request.agent.name) attend ton accord")
                                          : String(localized: "\(request.agent.productName) demande l'autorisation"))
                }
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(request.summary)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let project = request.project {
                    Text(project).font(.system(size: 10.5)).foregroundStyle(.tertiary).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if request.isNotice {
                Button("Ignorer") { model.dismissNotice(request) }
                    .buttonStyle(.bordered)
                Button("Ouvrir le terminal") { model.openNotice(request) }
                    .buttonStyle(.borderedProminent)
                    .tint(request.agent.tint)
            } else {
                Button("Refuser") { decide(.deny) }
                    .buttonStyle(.bordered)
                Button("Autoriser") { decide(.allow) }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
            }
        }
        .controlSize(.small)
    }
}

/// Ce que fait Claude Code en ce moment (fichier lu, commande lancée, décision attendue…).
struct AgentActivityRow: View {
    let activity: AgentActivity
    var agent: AgentKind = .claude
    /// Colonne étroite (Général) : la pastille seule devant le projet, le nom de l'agent passe dans l'infobulle.
    var compact = false

    var body: some View {
        HStack(spacing: 8) {
            if Prefs.agentCharacter {
                AgentCharacterView(mood: AgentMood.from(phase: activity.phase, permissionPending: false))
            } else {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 18)
            }
            // L'activité passe avant le projet : c'est le projet qui se raccourcit d'abord.
            Text(activity.text)
                .font(.system(size: 12.5, weight: .medium))
                .lineLimit(1)
                .truncationMode(.middle)
                .minimumScaleFactor(compact ? 0.9 : 1)
                .layoutPriority(1)
                // Le texte occupe toute la place jusqu'à la pastille (un Spacer ajoutait deux écarts de 8 points).
                .frame(maxWidth: .infinity, alignment: .leading)
            // Colonne étroite : la pastille seule, l'activité prend la place ; agent et projet sont dans l'infobulle.
            trailing(showProject: !compact)
                .fixedSize(horizontal: compact, vertical: false)
        }
    }

    private func trailing(showProject: Bool) -> some View {
        HStack(spacing: compact ? 4 : 6) {
            if compact {
                AgentDot(kind: agent, size: 6)
            } else {
                AgentBadge(kind: agent)
                    .foregroundStyle(.secondary)
            }
            if showProject, let project = activity.project {
                Text(project)
                    .foregroundStyle(.tertiary)
            }
        }
        .font(.system(size: 11))
        .lineLimit(1)
    }

    /// Infobulle d'une session dans la colonne étroite : agent, projet, et où elle ramène.
    static func help(for session: AgentSession) -> String {
        let who = [session.agent.productName, session.activity.project].compactMap { $0 }.joined(separator: " · ")
        return session.jump.placeLabel.isEmpty ? who
            : String(localized: "\(who) · revenir à la session (\(session.jump.placeLabel))")
    }

    private var symbol: String {
        switch activity.phase {
        case .working: "ellipsis.circle.fill"
        case .waiting: "hand.raised.fill"
        case .finished: "checkmark.circle.fill"
        }
    }

    private var tint: Color {
        switch activity.phase {
        case .working: .cyan
        case .waiting: .orange
        case .finished: .green
        }
    }
}

/// Question à choix de Claude Code (AskUserQuestion) : un clic sur un choix répond ; plusieurs questions
/// défilent l'une après l'autre. « Terminal » laisse Claude Code poser la question dans le terminal.
struct QuestionCard: View {
    @Environment(IslandModel.self) private var model
    let request: PermissionRequest
    @State private var step = 0
    @State private var answers: [String: String] = [:]
    @State private var selected: Set<String> = []

    private var question: AgentQuestion { request.questions[min(step, request.questions.count - 1)] }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 10) {
                AgentCharacterView(mood: .curious)
                VStack(alignment: .leading, spacing: 1) {
                    Text(caption)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text(question.question)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(spacing: 4) {
                ForEach(question.options, id: \.label) { option in
                    optionRow(option)
                }
            }
            HStack(spacing: 10) {
                Button("Terminal") { model.answerInTerminal(request) }
                    .buttonStyle(.bordered)
                    .help("Répondre dans le terminal de Claude Code")
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text("\(request.remaining(at: ctx.date)) s")
                        .font(.system(size: 11, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.tertiary)
                        .help("Ensuite, la question passe dans le terminal")
                }
                Spacer()
                if question.multiSelect {
                    Button(step + 1 < request.questions.count ? "Suivant" : "Valider") { record(question.answer(selecting: selected)) }
                        .buttonStyle(.borderedProminent)
                        .disabled(selected.isEmpty)
                }
            }
        }
        .controlSize(.small)
    }

    private var caption: String {
        var parts = [String(localized: "Claude Code demande")]
        if !question.header.isEmpty { parts.append(question.header) }
        if request.questions.count > 1 { parts.append("\(step + 1)/\(request.questions.count)") }
        if let project = request.project { parts.append(project) }
        return parts.joined(separator: " · ")
    }

    private func optionRow(_ option: AgentQuestion.Option) -> some View {
        let isOn = selected.contains(option.label)
        return Button {
            if question.multiSelect {
                if isOn { selected.remove(option.label) } else { selected.insert(option.label) }
            } else {
                record(option.label)
            }
        } label: {
            HStack(spacing: 8) {
                if question.multiSelect {
                    Image(systemName: isOn ? "checkmark.square.fill" : "square")
                        .foregroundStyle(isOn ? Color.accentColor : .secondary)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(option.label).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                    if !option.description.isEmpty {
                        Text(option.description).font(.system(size: 10.5)).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(height: Layout.questionOption - 4)
            .background(.white.opacity(isOn ? 0.16 : 0.07), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(option.description)
    }

    /// Enregistre la réponse à la question courante ; à la dernière, envoie tout à Claude Code.
    private func record(_ answer: String) {
        guard !answer.isEmpty else { return }
        answers[question.question] = answer
        selected = []
        if step + 1 < request.questions.count {
            step += 1
        } else {
            model.answerQuestions(request, answers)
        }
    }
}

/// Plan proposé par Claude Code (ExitPlanMode) : à lire dans l'île, puis « Accepter » ou « Continuer à planifier »
/// avec une remarque pour Claude. « Terminal » laisse Claude Code le demander là-bas.
struct PlanCard: View {
    @Environment(IslandModel.self) private var model
    let request: PermissionRequest
    @State private var revising = false
    @State private var feedback = ""
    @FocusState private var feedbackFocused: Bool

    private var plan: String { request.plan ?? "" }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                AgentCharacterView(mood: .curious)
                VStack(alignment: .leading, spacing: 1) {
                    Text([String(localized: "Claude Code propose un plan"), request.project].compactMap { $0 }.joined(separator: " · "))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text(PlanMarkdown.title(plan))
                        .font(.system(size: 13.5, weight: .semibold))
                        .lineLimit(1)
                }
            }
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(Array(PlanMarkdown.blocks(plan).enumerated()), id: \.offset) { _, block in
                        PlanBlockView(block: block)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
            }
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            if revising {
                HStack(spacing: 8) {
                    TextField("Que faut-il changer ? (facultatif)", text: $feedback)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .focused($feedbackFocused)
                        .onSubmit(sendRevision)
                        .onExitCommand { revising = false; model.endTextEntry() }
                    Button("Envoyer", action: sendRevision).buttonStyle(.borderedProminent).tint(.orange)
                }
                .padding(.horizontal, 10)
                .frame(height: 30)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            HStack(spacing: 10) {
                Button("Terminal") { model.answerInTerminal(request) }
                    .buttonStyle(.bordered)
                    .help("Répondre dans Claude Code")
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text("\(request.remaining(at: ctx.date)) s")
                        .font(.system(size: 11, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.tertiary)
                        .help("Ensuite, Claude Code demande lui-même")
                }
                Spacer()
                if !revising {
                    Button("Continuer à planifier") {
                        revising = true
                        model.beginTextEntry(.planFeedback)
                        DispatchQueue.main.async { feedbackFocused = true }
                    }
                    .buttonStyle(.bordered)
                }
                Button("Accepter") { model.approvePlan(request) }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
            }
        }
        .controlSize(.small)
    }

    private func sendRevision() {
        model.revisePlan(request, feedback.trimmingCharacters(in: .whitespacesAndNewlines))
        model.endTextEntry()
    }
}

/// Un bloc du plan : titre, élément de liste, code ou paragraphe ; gras, `code` et liens dans la ligne.
struct PlanBlockView: View {
    let block: PlanMarkdown.Block

    var body: some View {
        switch block {
        case .heading(let level, let text):
            inline(text)
                .font(.system(size: level <= 1 ? 14 : 12.5, weight: .semibold))
                .padding(.top, 3)
        case .item(let marker, let indent, let text):
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(marker).foregroundStyle(.secondary).frame(minWidth: 14, alignment: .trailing)
                inline(text)
            }
            .font(.system(size: 12))
            .padding(.leading, CGFloat(indent) * 14)
        case .code(let code):
            Text(code)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
                .padding(6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        case .paragraph(let text):
            inline(text).font(.system(size: 12)).foregroundStyle(.primary.opacity(0.9))
        case .rule:
            Divider()
        }
    }

    private func inline(_ text: String) -> Text {
        if let attributed = try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
            return Text(attributed)
        }
        return Text(text)
    }
}
