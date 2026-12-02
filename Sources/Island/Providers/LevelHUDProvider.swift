import AppKit
import AudioToolbox
import CoreAudio
import IslandCore

/// Volume de la sortie audio et luminosité de l'écran intégré : quand ils changent (touches, Centre de contrôle,
/// une app), l'île les affiche sous l'encoche. L'affichage de macOS reste là : Island ne peut pas le masquer.
@MainActor
final class LevelHUDProvider {
    private weak var model: IslandModel?
    private let system = AudioObjectID(kAudioObjectSystemObject)
    private var outputDevice: AudioDeviceID = 0
    private var volumeWatcher = LevelWatcher()
    private var brightnessWatcher = LevelWatcher(tolerance: 0.01)
    private var brightnessTimer: Timer?
    private var listenerBlock: AudioObjectPropertyListenerBlock?

    /// Fonction privée de macOS pour lire la luminosité (utilisée par les apps de ce genre) ; absente : pas d'affichage.
    private typealias GetBrightness = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private let getBrightness: GetBrightness? = {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY),
              let symbol = dlsym(handle, "DisplayServicesGetBrightness") else { return nil }
        return unsafeBitCast(symbol, to: GetBrightness.self)
    }()

    init(model: IslandModel) {
        self.model = model
    }

    func start() {
        var addr = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectAddPropertyListenerBlock(system, &addr, .main) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.followDefaultOutput() }
        }
        followDefaultOutput()

        let brightness = readBrightness()
        DebugLog.write("luminosité: \(brightness.map { "lecture ok (\(Int($0 * 100)) %)" } ?? "indisponible")")
        _ = brightness.map { brightnessWatcher.update(level: $0) }
        // Pas de notification publique pour la luminosité : lecture 4 fois par seconde, très légère.
        brightnessTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkBrightness() }
        }
        brightnessTimer?.tolerance = 0.08
    }

    // MARK: Volume

    /// Nouvelle sortie par défaut : on écoute son volume et son « muet », sans rien afficher pour le changement de sortie.
    private func followDefaultOutput() {
        var addr = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &id) == noErr, id != 0, id != outputDevice else { return }
        removeVolumeListeners()
        outputDevice = id
        volumeWatcher.reset()
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated { self?.checkVolume() }
        }
        listenerBlock = block
        for selector in [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute] {
            var a = Self.address(selector, scope: kAudioDevicePropertyScopeOutput)
            if AudioObjectHasProperty(id, &a) { AudioObjectAddPropertyListenerBlock(id, &a, .main, block) }
        }
        if let v = readVolume() { _ = volumeWatcher.update(level: v.level, muted: v.muted) }
    }

    private func removeVolumeListeners() {
        guard outputDevice != 0, let block = listenerBlock else { return }
        for selector in [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute] {
            var a = Self.address(selector, scope: kAudioDevicePropertyScopeOutput)
            AudioObjectRemovePropertyListenerBlock(outputDevice, &a, .main, block)
        }
        listenerBlock = nil
    }

    private func checkVolume() {
        guard let v = readVolume(), volumeWatcher.update(level: v.level, muted: v.muted), Prefs.levelHUD else { return }
        model?.showLevel(LevelHUD(kind: .volume, level: v.level, muted: v.muted))
    }

    private func readVolume() -> (level: Double, muted: Bool)? {
        guard outputDevice != 0 else { return nil }
        var addr = Self.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope: kAudioDevicePropertyScopeOutput)
        var volume: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        // Sortie sans volume réglable (HDMI, certains DAC) : rien à afficher.
        guard AudioObjectHasProperty(outputDevice, &addr),
              AudioObjectGetPropertyData(outputDevice, &addr, 0, nil, &size, &volume) == noErr else { return nil }
        var muteAddr = Self.address(kAudioDevicePropertyMute, scope: kAudioDevicePropertyScopeOutput)
        var mute: UInt32 = 0
        var muteSize = UInt32(MemoryLayout<UInt32>.size)
        let muted = AudioObjectHasProperty(outputDevice, &muteAddr)
            && AudioObjectGetPropertyData(outputDevice, &muteAddr, 0, nil, &muteSize, &mute) == noErr && mute != 0
        return (Double(volume), muted)
    }

    // MARK: Luminosité

    private func checkBrightness() {
        guard let level = readBrightness(), brightnessWatcher.update(level: level), Prefs.levelHUD,
              Date() >= model?.brightnessDrivenUntil ?? .distantPast else { return }
        model?.showLevel(LevelHUD(kind: .brightness, level: level))
    }

    private func readBrightness() -> Double? {
        guard let getBrightness, let display = Self.builtInDisplay() else { return nil }
        var value: Float = 0
        guard getBrightness(display, &value) == 0 else { return nil }
        return Double(value)
    }

    /// Écran intégré du MacBook (la luminosité d'un écran externe ne se lit pas ainsi).
    private static func builtInDisplay() -> CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 8)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(8, &ids, &count) == .success else { return nil }
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }

    private static func address(_ selector: AudioObjectPropertySelector,
                                scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
}
