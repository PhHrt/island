import Foundation
import IslandCore

/// Demandes de permission écrites par scripts/agent-permission.pl. Affiche la plus ancienne en attente,
/// transmet la réponse par fichier. Une demande sans réponse expire seule : Claude Code demande alors dans le terminal.
@MainActor
final class AgentPermissionProvider {
    private weak var model: IslandModel?
    private var answered: Set<String> = []
    private var expiryTask: Task<Void, Never>?

    init(model: IslandModel) {
        self.model = model
        model.respondToPermission = { [weak self] request, decision in self?.respond(to: request, with: decision) }
        model.answerQuestions = { [weak self] request, answers in
            self?.send(PermissionRequest.answersData(id: request.id, answers: answers), for: request)
        }
        model.answerInTerminal = { [weak self] request in
            self?.send(PermissionRequest.terminalData(id: request.id), for: request)
        }
        model.dismissNotice = { [weak self] request in
            guard let self else { return }
            self.answered.insert(request.id)
            // Personne n'attend de réponse : on retire simplement l'alerte.
            try? FileManager.default.removeItem(at: PermissionRequest.baseURL
                .appendingPathComponent("requests").appendingPathComponent("\(request.id).json"))
            self.refresh()
        }
        model.approvePlan = { [weak self] request in
            self?.send(PermissionRequest.planApprovalData(id: request.id), for: request)
        }
        model.revisePlan = { [weak self] request, feedback in
            self?.send(PermissionRequest.planRevisionData(id: request.id, feedback: feedback), for: request)
        }
    }

    func start() {
        refresh()
    }

    func stop() {
        expiryTask?.cancel()
    }

    func handle(_ signal: AgentSignal) {
        if case .permission = signal { refresh() }
    }

    private func refresh() {
        guard let model else { return }
        guard Prefs.agentPermissions else {
            model.pendingPermission = nil
            return
        }
        model.pendingPermission = PermissionRequest.pendingRequest(
            among: Self.loadRequests(), answered: answered, now: Date())
        if let pending = model.pendingPermission { scheduleExpiry(pending) }
    }

    private func scheduleExpiry(_ request: PermissionRequest) {
        expiryTask?.cancel()
        let left = request.timeout - Date().timeIntervalSince(request.createdAt)
        expiryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, left) + 0.5))
            guard !Task.isCancelled else { return }
            self?.refresh()
        }
    }

    private func respond(to request: PermissionRequest, with decision: PermissionDecision) {
        send(PermissionRequest.responseData(id: request.id, decision: decision), for: request)
    }

    private func send(_ data: Data, for request: PermissionRequest) {
        answered.insert(request.id)
        if model?.textEntry == .planFeedback { model?.endTextEntry() }
        Self.writeResponse(data, for: request)
        DebugLog.write("agent: réponse \(request.isPlan ? "plan" : request.isQuestion ? "question" : "autorisation") \(request.id)")
        refresh()
    }

    // MARK: Fichiers partagés avec le hook

    private static func loadRequests() -> [PermissionRequest] {
        let dir = PermissionRequest.baseURL.appendingPathComponent("requests")
        guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
            return []
        }
        return files.filter { $0.pathExtension == "json" }
            .compactMap { try? Data(contentsOf: $0) }
            .compactMap(PermissionRequest.parse)
    }

    private static func writeResponse(_ data: Data, for request: PermissionRequest) {
        let dir = PermissionRequest.baseURL.appendingPathComponent("responses")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? data.write(to: dir.appendingPathComponent("\(request.id).json"), options: .atomic)
    }
}
