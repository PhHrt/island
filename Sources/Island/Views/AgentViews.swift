import IslandCore
import SwiftUI

/// Demande d'autorisation de Claude Code : Autoriser ou Refuser sans changer de fenêtre.
/// Sans réponse, la demande expire et Claude Code demande dans le terminal.
struct PermissionCard: View {
    let request: PermissionRequest
    let decide: (PermissionDecision) -> Void

    var body: some View {
        HStack(spacing: 12) {
            AgentCharacterView(mood: .curious)
            VStack(alignment: .leading, spacing: 2) {
                Text("Claude Code demande l'autorisation")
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
            Button("Refuser") { decide(.deny) }
                .buttonStyle(.bordered)
            Button("Autoriser") { decide(.allow) }
                .buttonStyle(.borderedProminent)
                .tint(.green)
        }
        .controlSize(.small)
    }
}

/// Ce que fait Claude Code en ce moment (fichier lu, commande lancée, décision attendue…).
struct AgentActivityRow: View {
    let activity: AgentActivity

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
            Text(activity.text)
                .font(.system(size: 12.5, weight: .medium))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 8)
            if let project = activity.project {
                Text(project)
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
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
        var parts = ["Claude Code demande"]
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
