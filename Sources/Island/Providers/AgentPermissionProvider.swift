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
        if model.pendingPermission != nil { scheduleExpiry() }
    }

    private func scheduleExpiry() {
        expiryTask?.cancel()
        expiryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(PermissionRequest.timeout + 0.5))
            guard !Task.isCancelled else { return }
            self?.refresh()
        }
    }

    private func respond(to request: PermissionRequest, with decision: PermissionDecision) {
        answered.insert(request.id)
        Self.writeResponse(to: request, decision: decision)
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

    private static func writeResponse(to request: PermissionRequest, decision: PermissionDecision) {
        let dir = PermissionRequest.baseURL.appendingPathComponent("responses")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let data = PermissionRequest.responseData(id: request.id, decision: decision)
        try? data.write(to: dir.appendingPathComponent("\(request.id).json"), options: .atomic)
    }
}
