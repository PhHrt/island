import Foundation
import IslandCore

/// Lance les raccourcis Apple choisis, avec la commande `shortcuts` de macOS, et liste ceux du Mac pour les réglages.
@MainActor
final class ShortcutsProvider {
    static let tool = URL(fileURLWithPath: "/usr/bin/shortcuts")
    private weak var model: IslandModel?

    init(model: IslandModel) {
        self.model = model
        model.runShortcut = { [weak self] name in self?.run(name) }
    }

    private func run(_ name: String) {
        guard let model, model.shortcutStates[name] != .running else { return }
        model.shortcutStates[name] = .running
        DebugLog.write("raccourci: lancé « \(name) »")
        Task {
            let result = await Self.execute(["run", name])
            let state: ShortcutRunState = result.status == 0 ? .succeeded
                : .failed(result.error.isEmpty ? String(localized: "Le raccourci s'est arrêté avec une erreur.") : result.error)
            DebugLog.write("raccourci: « \(name) » \(state == .succeeded ? "terminé" : "en erreur (\(result.error))")")
            self.model?.shortcutStates[name] = state
            // Le ✓ ou le ! reste affiché un moment, puis le bouton revient à son icône.
            try? await Task.sleep(for: .seconds(state == .succeeded ? 2 : 6))
            if self.model?.shortcutStates[name] == state { self.model?.shortcutStates[name] = nil }
        }
    }

    /// Raccourcis du Mac, pour les réglages.
    static func available() async -> [String] {
        let result = await execute(["list"])
        return result.status == 0 ? IslandShortcuts.parseList(result.output) : []
    }

    private static func execute(_ arguments: [String]) async -> (status: Int32, output: String, error: String) {
        await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = tool
            process.arguments = arguments
            let out = Pipe(), err = Pipe()
            process.standardOutput = out
            process.standardError = err
            process.terminationHandler = { p in
                let output = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                let error = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                continuation.resume(returning: (p.terminationStatus, output, error))
            }
            do {
                try process.run()
            } catch {
                continuation.resume(returning: (-1, "", error.localizedDescription))
            }
        }
    }
}
