import Foundation

/// Touches de volume, de muet et de luminosité du clavier du Mac, telles que macOS les envoie
/// (événement « system defined », sous-type 8 ; touche et état dans `data1`).
public enum MediaKey: Equatable, Sendable {
    case volumeUp, volumeDown, mute, brightnessUp, brightnessDown

    public struct Press: Equatable, Sendable {
        public let key: MediaKey
        public let isDown: Bool
        public let isRepeat: Bool

        public init(key: MediaKey, isDown: Bool, isRepeat: Bool) {
            self.key = key
            self.isDown = isDown
            self.isRepeat = isRepeat
        }
    }

    /// Sous-type des touches spéciales (NX_SUBTYPE_AUX_CONTROL_BUTTONS).
    public static let auxControlSubtype = 8

    /// Lit une touche dans un événement « system defined » ; nil pour les autres touches (lecture, clavier rétroéclairé…).
    public static func decode(subtype: Int, data1: Int) -> Press? {
        guard subtype == auxControlSubtype else { return nil }
        let code = (data1 & 0xFFFF_0000) >> 16
        let flags = data1 & 0xFFFF
        let state = (flags & 0xFF00) >> 8
        guard state == 0xA || state == 0xB else { return nil }
        let key: MediaKey
        switch code {
        case 0: key = .volumeUp          // NX_KEYTYPE_SOUND_UP
        case 1: key = .volumeDown        // NX_KEYTYPE_SOUND_DOWN
        case 2: key = .brightnessUp      // NX_KEYTYPE_BRIGHTNESS_UP
        case 3: key = .brightnessDown    // NX_KEYTYPE_BRIGHTNESS_DOWN
        case 7: key = .mute              // NX_KEYTYPE_MUTE
        default: return nil
        }
        return Press(key: key, isDown: state == 0xA, isRepeat: flags & 0x1 != 0)
    }

    public var isVolume: Bool { self == .volumeUp || self == .volumeDown || self == .mute }
}

/// Pas de réglage comme macOS : 16 crans, ou des quarts de cran avec ⌥⇧. Le niveau se cale sur la grille
/// (un niveau entre deux crans monte au cran suivant, pas d'un cran entier).
public enum LevelStep {
    public static let steps = 16

    public static func next(_ level: Double, up: Bool, fine: Bool) -> Double {
        let step = 1 / Double(fine ? steps * 4 : steps)
        // macOS lit la luminosité en Float : un niveau pile sur un cran arrive à peine au-dessus ou au-dessous
        // (0,93750006). Sans cette marge d'un centième de cran, baisser le recalait sur le même cran.
        let position = level / step
        let slack = 0.01
        let target = up ? (position + slack).rounded(.down) + 1 : (position - slack).rounded(.up) - 1
        return min(1, max(0, target * step))
    }
}
