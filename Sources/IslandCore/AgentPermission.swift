import Foundation

/// Réponse de l'utilisateur à une demande de permission d'un agent IA.
public enum PermissionDecision: String, Equatable, Sendable {
    case allow
    case deny
}

/// Une demande de permission envoyée par le hook PermissionRequest (scripts/agent-permission.pl).
/// L'agent attend la réponse ; sans réponse dans `timeout`, c'est le terminal qui demande.
public struct PermissionRequest: Equatable, Identifiable, Sendable {
    public let id: String
    public let tool: String
    public let target: String
    public let project: String?
    public let createdAt: Date

    /// Doit rester égal au délai d'attente de scripts/agent-permission.pl.
    public static let timeout: TimeInterval = 20

    public init(id: String, tool: String, target: String, project: String?, createdAt: Date) {
        self.id = id
        self.tool = tool
        self.target = target
        self.project = project
        self.createdAt = createdAt
    }

    /// Phrase affichée, par exemple « Lance rm -rf build ».
    public var summary: String { AgentActivity.describe(tool: tool, target: target) }

    public func isPending(at now: Date) -> Bool {
        now.timeIntervalSince(createdAt) < Self.timeout
    }

    /// Dossier partagé avec le hook : `requests/<id>.json` et `responses/<id>.json`.
    public static var baseURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Island/agent/permissions")
    }

    public static func parse(_ data: Data) -> PermissionRequest? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let id = json["id"] as? String, !id.isEmpty else { return nil }
        let cwd = json["cwd"] as? String ?? ""
        let at = (json["at"] as? Double) ?? (json["at"] as? Int).map { Double($0) } ?? Date().timeIntervalSince1970
        return PermissionRequest(
            id: id,
            tool: json["tool"] as? String ?? "",
            target: json["target"] as? String ?? "",
            project: cwd.isEmpty ? nil : URL(fileURLWithPath: cwd).lastPathComponent,
            createdAt: Date(timeIntervalSince1970: at))
    }

    /// La plus ancienne demande encore en attente et sans réponse.
    public static func pendingRequest(among requests: [PermissionRequest], answered: Set<String>, now: Date) -> PermissionRequest? {
        requests
            .filter { $0.isPending(at: now) && !answered.contains($0.id) }
            .min { $0.createdAt < $1.createdAt }
    }

    public static func responseData(id: String, decision: PermissionDecision) -> Data {
        Data("{\"id\":\"\(id)\",\"decision\":\"\(decision.rawValue)\"}".utf8)
    }
}
