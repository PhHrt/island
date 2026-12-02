import CoreGraphics

/// Zone où la souris « est sur l'île » (coordonnées écran, origine en bas à gauche comme AppKit).
/// Pour viser l'encoche, on pousse la souris tout en haut : le pointeur est alors exactement sur le bord de l'écran,
/// que `CGRect.contains` exclut. La zone dépasse donc au-dessus du bord. Au repos, elle déborde aussi un peu
/// de chaque côté de l'encoche, assez petite pour qu'on la manque facilement sinon.
public enum IslandHitArea {
    /// Marge autour de l'île : au repos (encoche seule), en compact, ouverte.
    public static let idleMargin: CGFloat = 8
    public static let compactMargin: CGFloat = 6
    public static let expandedMargin: CGFloat = 12
    /// Dépassement au-dessus du bord haut de l'écran.
    public static let aboveTop: CGFloat = 4

    public enum State: Sendable { case idle, compact, expanded }

    /// `width` : largeur de l'île, ailettes du haut comprises ; `height` : sa hauteur depuis le haut de l'écran.
    public static func rect(screen: CGRect, width: CGFloat, height: CGFloat, state: State) -> CGRect {
        guard screen != .zero else { return .zero }
        let margin: CGFloat
        switch state {
        case .idle: margin = idleMargin
        case .compact: margin = compactMargin
        case .expanded: margin = expandedMargin
        }
        return CGRect(x: screen.midX - width / 2 - margin, y: screen.maxY - height - margin,
                      width: width + 2 * margin, height: height + margin + aboveTop)
    }
}
