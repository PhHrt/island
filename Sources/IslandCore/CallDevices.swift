import Foundation

/// État du micro et de la caméra, tel que l'île l'affiche.
public struct CallDevices: Equatable, Sendable {
    /// Une app utilise le micro (entrée par défaut).
    public var micInUse = false
    /// Island a coupé le micro.
    public var micMuted = false
    /// Une caméra est utilisée, par une app ou par l'aperçu d'Island.
    public var cameraRunning = false
    /// L'aperçu caméra d'Island est ouvert.
    public var ownPreview = false

    public init(micInUse: Bool = false, micMuted: Bool = false, cameraRunning: Bool = false, ownPreview: Bool = false) {
        self.micInUse = micInUse
        self.micMuted = micMuted
        self.cameraRunning = cameraRunning
        self.ownPreview = ownPreview
    }

    /// Caméra utilisée par une autre app que l'aperçu d'Island.
    public var cameraInUseByOthers: Bool { cameraRunning && !ownPreview }

    /// Rappel « micro coupé » sous l'encoche : seulement quand une app écoute, sinon c'est inutile.
    public var showsMutedInCompact: Bool { micMuted && micInUse }

    /// Volume à rétablir en rallumant le micro : celui d'avant, ou 75 % s'il était déjà à zéro ou inconnu.
    public static func volumeToRestore(saved: Float?) -> Float {
        guard let saved, saved > 0.01 else { return 0.75 }
        return min(saved, 1)
    }
}
