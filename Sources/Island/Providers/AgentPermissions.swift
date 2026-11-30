import Foundation
import IslandCore

/// Lecture des demandes écrites par scripts/agent-permission.pl et écriture des réponses.
enum AgentPermissions {
    static func loadRequests() -> [PermissionRequest] {
        let dir = PermissionRequest.baseURL.appendingPathComponent("requests")
        guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
            return []
        }
        return files.filter { $0.pathExtension == "json" }
            .compactMap { try? Data(contentsOf: $0) }
            .compactMap(PermissionRequest.parse)
    }

    static func respond(to request: PermissionRequest, with decision: PermissionDecision) {
        let dir = PermissionRequest.baseURL.appendingPathComponent("responses")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let data = PermissionRequest.responseData(id: request.id, decision: decision)
        try? data.write(to: dir.appendingPathComponent("\(request.id).json"), options: .atomic)
    }
}
