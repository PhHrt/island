import AppKit
import Sparkle

/// Mises à jour automatiques avec Sparkle : Phare lit chaque jour la liste des versions publiées sur GitHub
/// (appcast.xml joint à la dernière version) et propose la nouvelle, vérifiée par sa signature EdDSA.
/// Sans clé publique dans l'app (SUPublicEDKey), rien ne démarre : pas d'erreur, pas de menu.
@MainActor
final class AppUpdater: NSObject, SPUStandardUserDriverDelegate, SPUUpdaterDelegate {
    static let shared = AppUpdater()

    private var controller: SPUStandardUpdaterController?
    weak var model: IslandModel?

    static var hasPublicKey: Bool {
        !((Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String) ?? "").isEmpty
    }

    var isAvailable: Bool { controller != nil }

    func start(model: IslandModel) {
        self.model = model
        guard Self.hasPublicKey else {
            DebugLog.write("mises à jour : pas de clé publique, Sparkle reste éteint")
            return
        }
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: self)
        DebugLog.write("mises à jour : Sparkle démarré (\(Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String ?? "?"))")
    }

    /// « Rechercher les mises à jour… » : fenêtre de Sparkle, au premier plan.
    func checkForUpdates() {
        NSApp.activate()
        controller?.checkForUpdates(nil)
    }

    /// Vérification silencieuse (debug) : avec le téléchargement automatique, la mise à jour s'installe en quittant.
    func checkInBackground() {
        controller?.updater.checkForUpdatesInBackground()
    }

    var automaticallyChecks: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set { controller?.updater.automaticallyChecksForUpdates = newValue }
    }

    // MARK: Journal (diagnostic)

    nonisolated func updater(_ updater: SPUUpdater, didFinishLoading appcast: SUAppcast) {
        let n = appcast.items.count
        DispatchQueue.main.async { DebugLog.write("mises à jour : liste lue (\(n) version(s))") }
    }

    nonisolated func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        let v = item.displayVersionString
        DispatchQueue.main.async { DebugLog.write("mises à jour : \(v) trouvée") }
    }

    nonisolated func updaterDidNotFindUpdate(_ updater: SPUUpdater) {
        DispatchQueue.main.async { DebugLog.write("mises à jour : déjà à jour") }
    }

    nonisolated func updater(_ updater: SPUUpdater, willInstallUpdate item: SUAppcastItem) {
        let v = item.displayVersionString
        DispatchQueue.main.async { DebugLog.write("mises à jour : installation de \(v)") }
    }

    nonisolated func updater(_ updater: SPUUpdater, didAbortWithError error: any Error) {
        let message = error.localizedDescription
        DispatchQueue.main.async { DebugLog.write("mises à jour : échec — \(message)") }
    }

    // MARK: Rappels discrets
    // Phare n'a pas de fenêtre au premier plan : une mise à jour trouvée en arrière-plan est signalée par un toast
    // dans l'île, plutôt qu'une fenêtre qui surgirait au milieu du travail.

    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }

    nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem,
                                                                         andInImmediateFocus immediateFocus: Bool) -> Bool {
        immediateFocus
    }

    nonisolated func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem,
                                                               state: SPUUserUpdateState) {
        guard !handleShowingUpdate else { return }
        let version = update.displayVersionString
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                self.model?.post(Toast(kind: .updateAvailable(version: version)))
                DebugLog.write("mises à jour : \(version) disponible")
            }
        }
    }
}
