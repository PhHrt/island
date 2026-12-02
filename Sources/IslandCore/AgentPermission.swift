import Foundation

/// Réponse de l'utilisateur à une demande de permission d'un agent IA.
public enum PermissionDecision: String, Equatable, Sendable {
    case allow
    case deny
}

/// Une question à choix posée par Claude Code (outil AskUserQuestion).
public struct AgentQuestion: Equatable, Sendable {
    public struct Option: Equatable, Sendable {
        public let label: String
        public let description: String

        public init(label: String, description: String = "") {
            self.label = label
            self.description = description
        }
    }

    public let question: String
    public let header: String
    public let options: [Option]
    public let multiSelect: Bool

    public init(question: String, header: String = "", options: [Option], multiSelect: Bool = false) {
        self.question = question
        self.header = header
        self.options = options
        self.multiSelect = multiSelect
    }

    /// Réponse attendue par Claude Code : le libellé choisi, ou les libellés séparés par « , » (dans l'ordre des options).
    public func answer(selecting labels: Set<String>) -> String {
        options.map(\.label).filter(labels.contains).joined(separator: ", ")
    }

    static func parse(_ any: Any) -> AgentQuestion? {
        guard let json = any as? [String: Any],
              let question = json["question"] as? String, !question.isEmpty,
              let rawOptions = json["options"] as? [[String: Any]] else { return nil }
        let options = rawOptions.compactMap { o -> Option? in
            guard let label = o["label"] as? String, !label.isEmpty else { return nil }
            return Option(label: label, description: o["description"] as? String ?? "")
        }
        guard !options.isEmpty else { return nil }
        return AgentQuestion(question: question, header: json["header"] as? String ?? "",
                             options: options, multiSelect: json["multiSelect"] as? Bool ?? false)
    }
}

/// Une demande envoyée par scripts/agent-permission.pl : une autorisation (hook PermissionRequest)
/// ou des questions à choix (hook PreToolUse sur AskUserQuestion).
/// L'agent attend la réponse ; sans réponse dans le délai, c'est le terminal qui demande.
public struct PermissionRequest: Equatable, Identifiable, Sendable {
    public let id: String
    public let agent: AgentKind
    /// Session de l'agent (pour y revenir depuis une alerte).
    public let session: String
    /// Simple alerte : l'agent ne laisse pas répondre depuis l'île (Gemini) ; on peut seulement y revenir.
    public let isNotice: Bool
    public let tool: String
    public let target: String
    public let project: String?
    public let createdAt: Date
    /// Questions à choix ; vide pour une demande d'autorisation.
    public let questions: [AgentQuestion]
    /// Plan proposé par Claude Code (outil ExitPlanMode), en Markdown.
    public let plan: String?
    /// Délai pendant lequel le hook attend la réponse.
    public let timeout: TimeInterval

    /// Doivent rester égaux aux délais de scripts/agent-permission.pl.
    public static let timeout: TimeInterval = 20
    public static let questionTimeout: TimeInterval = 60
    public static let planTimeout: TimeInterval = 120
    /// Une alerte reste au plus deux minutes (elle disparaît dès que l'agent reprend).
    public static let noticeTimeout: TimeInterval = 120

    public init(id: String, agent: AgentKind = .claude, session: String = "", isNotice: Bool = false,
                tool: String, target: String, project: String?, createdAt: Date,
                questions: [AgentQuestion] = [], plan: String? = nil, timeout: TimeInterval? = nil) {
        self.id = id
        self.agent = agent
        self.session = session
        self.isNotice = isNotice
        self.tool = tool
        self.target = target
        self.project = project
        self.createdAt = createdAt
        self.questions = questions
        self.plan = plan
        self.timeout = timeout ?? (isNotice ? Self.noticeTimeout : plan != nil ? Self.planTimeout
                                   : questions.isEmpty ? Self.timeout : Self.questionTimeout)
    }

    public var isQuestion: Bool { !questions.isEmpty }
    public var isPlan: Bool { plan != nil }

    /// Phrase affichée, par exemple « Lance rm -rf build ». Une alerte sans outil reprend le message de l'agent.
    public var summary: String {
        tool.isEmpty && !target.isEmpty ? target : AgentActivity.describe(tool: tool, target: target)
    }

    public func isPending(at now: Date) -> Bool {
        now.timeIntervalSince(createdAt) < timeout
    }

    /// Secondes restantes avant que le terminal ne reprenne la main.
    public func remaining(at now: Date) -> Int {
        max(0, Int((timeout - now.timeIntervalSince(createdAt)).rounded(.up)))
    }

    /// Dossier partagé avec le hook : `requests/<id>.json` et `responses/<id>.json`.
    public static var baseURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Phare/agent/permissions")
    }

    public static func parse(_ data: Data) -> PermissionRequest? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let id = json["id"] as? String, !id.isEmpty else { return nil }
        let cwd = json["cwd"] as? String ?? ""
        let at = (json["at"] as? Double) ?? (json["at"] as? Int).map { Double($0) } ?? Date().timeIntervalSince1970
        let questions = (json["questions"] as? [Any] ?? []).compactMap(AgentQuestion.parse)
        let timeout = (json["timeout"] as? Double) ?? (json["timeout"] as? Int).map { Double($0) }
        return PermissionRequest(
            id: id,
            agent: AgentKind(stored: json["agent"] as? String),
            session: json["session"] as? String ?? "",
            isNotice: json["notice"] as? Bool ?? false,
            tool: json["tool"] as? String ?? "",
            target: json["target"] as? String ?? "",
            project: cwd.isEmpty ? nil : URL(fileURLWithPath: cwd).lastPathComponent,
            createdAt: Date(timeIntervalSince1970: at),
            questions: questions,
            plan: (json["plan"] as? String).flatMap { $0.isEmpty ? nil : $0 },
            timeout: timeout)
    }

    /// La plus ancienne demande encore en attente et sans réponse.
    public static func pendingRequest(among requests: [PermissionRequest], answered: Set<String>, now: Date) -> PermissionRequest? {
        requests
            .filter { $0.isPending(at: now) && !answered.contains($0.id) }
            .min { $0.createdAt < $1.createdAt }
    }

    public static func responseData(id: String, decision: PermissionDecision) -> Data {
        encode(["id": id, "decision": decision.rawValue])
    }

    /// Réponses aux questions, par texte de question.
    public static func answersData(id: String, answers: [String: String]) -> Data {
        encode(["id": id, "decision": "answer", "answers": answers])
    }

    /// Plan accepté tel quel.
    public static func planApprovalData(id: String) -> Data {
        encode(["id": id, "decision": "approve"])
    }

    /// Continuer à planifier, avec une remarque éventuelle transmise à Claude.
    public static func planRevisionData(id: String, feedback: String) -> Data {
        encode(["id": id, "decision": "revise", "feedback": feedback])
    }

    /// « Répondre dans le terminal » : le hook rend la main tout de suite, Claude Code pose la question dans le terminal.
    public static func terminalData(id: String) -> Data {
        encode(["id": id, "decision": "terminal"])
    }

    private static func encode(_ object: [String: Any]) -> Data {
        (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
    }
}
