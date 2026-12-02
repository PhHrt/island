import AppKit
import ApplicationServices
import AudioToolbox
import CoreAudio
import IslandCore

/// Remplace l'affichage de macOS pour les touches de volume, de muet et de luminosité : Phare intercepte la touche,
/// applique le changement lui-même et la garde pour lui, si bien que seule sa barre s'affiche sous l'encoche.
/// Demande l'autorisation « Accessibilité ». Sans elle, ou pour une sortie sans volume réglable, un écran externe,
/// ⌥ seul (ouvre les réglages) : la touche repart vers macOS comme d'habitude. Phare quitté : rien n'est intercepté.
@MainActor
final class MediaKeyInterceptor {
    private weak var model: IslandModel?
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var permissionTimer: Timer?
    private var askedThisLaunch = false

    private typealias SetBrightness = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private typealias GetBrightness = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private static let displayServices = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
    private let setBrightness: SetBrightness? = displayServices.flatMap { dlsym($0, "DisplayServicesSetBrightness") }
        .map { unsafeBitCast($0, to: SetBrightness.self) }
    private let getBrightness: GetBrightness? = displayServices.flatMap { dlsym($0, "DisplayServicesGetBrightness") }
        .map { unsafeBitCast($0, to: GetBrightness.self) }


    var isActive: Bool { tap != nil }

    init(model: IslandModel) {
        self.model = model
    }

    // Glissement de la luminosité : comme macOS, l'écran passe d'un cran à l'autre en douceur au lieu de sauter.
    private static let glideDuration: TimeInterval = 0.18
    private var glideTimer: Timer?
    private var glideFrom: Double = 0
    private var glideTo: Double = 0
    private var glideStart = Date()
    /// Niveau visé tant qu'un glissement est en cours : les appuis rapides s'enchaînent depuis lui, pas depuis l'écran.
    private var brightnessTarget: Double?

    func start() {
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        update()
    }

    private var wanted: Bool { Prefs.replaceSystemHUD && Prefs.levelHUD }

    private func update() {
        if wanted {
            if tap == nil { install() }
        } else {
            remove()
        }
    }

    private func install() {
        guard AXIsProcessTrusted() else {
            // Une seule demande par lancement ; ensuite on regarde toutes les 3 s si l'autorisation est arrivée.
            if !askedThisLaunch, Prefs.onboardingDone {
                askedThisLaunch = true
                let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
                _ = AXIsProcessTrustedWithOptions(options)
                DebugLog.write("touches: autorisation Accessibilité demandée")
            }
            if permissionTimer == nil {
                permissionTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated {
                        guard let self, AXIsProcessTrusted() else { return }
                        self.permissionTimer?.invalidate()
                        self.permissionTimer = nil
                        if self.wanted, self.tap == nil { self.install() }
                    }
                }
                permissionTimer?.tolerance = 1
            }
            return
        }
        let mask = CGEventMask(1) << CGEventMask(NSEvent.EventType.systemDefined.rawValue)
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: mask, callback: mediaKeyCallback,
                                          userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
            DebugLog.write("touches: interception impossible")
            return
        }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        DebugLog.write("touches: volume et luminosité interceptés")
    }

    private func remove() {
        permissionTimer?.invalidate()
        permissionTimer = nil
        guard let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: false)
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        CFMachPortInvalidate(tap)
        self.tap = nil
        source = nil
        DebugLog.write("touches: rendues à macOS")
    }

    /// macOS coupe une interception trop lente ; on la relance.
    fileprivate func reenable() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
    }

    /// Commande de debug : même chemin qu'un appui sur la touche (sans toucher au clavier).
    func simulate(_ key: MediaKey) {
        _ = handle(MediaKey.Press(key: key, isDown: true, isRepeat: false), fine: false)
    }

    /// Vrai si Phare s'occupe de la touche (elle ne va alors pas à macOS, ni son affichage).
    fileprivate func handle(_ press: MediaKey.Press, fine: Bool) -> Bool {
        if press.key.isVolume {
            guard let device = Self.defaultOutput(), Self.volumeSettable(device) else { return false }
            if press.isDown { changeVolume(press.key, device: device, fine: fine, isRepeat: press.isRepeat) }
            return true
        }
        guard let setBrightness, let getBrightness, let display = Self.builtInDisplay() else { return false }
        if press.isDown {
            var current: Float = 0
            guard getBrightness(display, &current) == 0 else { return false }
            let from = brightnessTarget ?? Double(current)
            let next = LevelStep.next(from, up: press.key == .brightnessUp, fine: fine)
            // La barre de Phare suit l'appui tout de suite ; la relecture périodique se tait pendant le glissement.
            model?.brightnessDrivenUntil = Date().addingTimeInterval(Self.glideDuration + 0.5)
            model?.showLevel(LevelHUD(kind: .brightness, level: next))
            glide(display: display, from: Double(current), to: next, setter: setBrightness)
        }
        return true
    }

    /// Fait glisser la luminosité jusqu'à `to` (60 images par seconde, départ vif puis ralenti).
    private func glide(display: CGDirectDisplayID, from: Double, to: Double, setter: @escaping SetBrightness) {
        glideFrom = from
        glideTo = to
        glideStart = Date()
        brightnessTarget = to
        guard glideTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let t = min(1, Date().timeIntervalSince(self.glideStart) / Self.glideDuration)
                let eased = 1 - pow(1 - t, 3)
                _ = setter(display, Float(self.glideFrom + (self.glideTo - self.glideFrom) * eased))
                guard t >= 1 else { return }
                self.glideTimer?.invalidate()
                self.glideTimer = nil
                // Le niveau visé reste la référence encore un instant, le temps d'un appui suivant.
                let reached = self.glideTo
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                    if self?.glideTimer == nil, self?.brightnessTarget == reached { self?.brightnessTarget = nil }
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        glideTimer = timer
    }

    // MARK: Volume

    private func changeVolume(_ key: MediaKey, device: AudioDeviceID, fine: Bool, isRepeat: Bool) {
        let muted = Self.muted(device)
        if key == .mute {
            Self.setMuted(device, !muted)
            return
        }
        let current = Self.volume(device) ?? 0
        let next = LevelStep.next(current, up: key == .volumeUp, fine: fine)
        // Monter le son le rallume ; descendre jusqu'à zéro coupe, comme macOS.
        if muted, key == .volumeUp { Self.setMuted(device, false) }
        Self.setVolume(device, next)
        if key == .volumeDown, next == 0 { Self.setMuted(device, true) }
        if !isRepeat { Self.playFeedback() }
    }

    /// Le petit son de macOS quand on change le volume, si « Jouer un retour » est coché dans Réglages Son.
    private static func playFeedback() {
        let global = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)
        guard (global?["com.apple.sound.beep.feedback"] as? Int) == 1 else { return }
        let path = "/System/Library/LoginPlugins/BezelServices.loginPlugin/Contents/Resources/volume.aiff"
        NSSound(contentsOfFile: path, byReference: true)?.play()
    }

    private static func address(_ selector: AudioObjectPropertySelector,
                                scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func defaultOutput() -> AudioDeviceID? {
        var addr = address(kAudioHardwarePropertyDefaultOutputDevice)
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id) == noErr,
              id != 0 else { return nil }
        return id
    }

    /// Sortie sans volume réglable (HDMI, certains DAC) : macOS garde la main.
    private static func volumeSettable(_ device: AudioDeviceID) -> Bool {
        var addr = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope: kAudioDevicePropertyScopeOutput)
        var settable: DarwinBoolean = false
        return AudioObjectHasProperty(device, &addr)
            && AudioObjectIsPropertySettable(device, &addr, &settable) == noErr && settable.boolValue
    }

    private static func volume(_ device: AudioDeviceID) -> Double? {
        var addr = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope: kAudioDevicePropertyScopeOutput)
        var value: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(device, &addr, 0, nil, &size, &value) == noErr else { return nil }
        return Double(value)
    }

    private static func setVolume(_ device: AudioDeviceID, _ level: Double) {
        var addr = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope: kAudioDevicePropertyScopeOutput)
        var value = Float32(level)
        AudioObjectSetPropertyData(device, &addr, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
    }

    private static func muted(_ device: AudioDeviceID) -> Bool {
        var addr = address(kAudioDevicePropertyMute, scope: kAudioDevicePropertyScopeOutput)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectHasProperty(device, &addr)
            && AudioObjectGetPropertyData(device, &addr, 0, nil, &size, &value) == noErr && value != 0
    }

    private static func setMuted(_ device: AudioDeviceID, _ muted: Bool) {
        var addr = address(kAudioDevicePropertyMute, scope: kAudioDevicePropertyScopeOutput)
        guard AudioObjectHasProperty(device, &addr) else { return }
        var value: UInt32 = muted ? 1 : 0
        AudioObjectSetPropertyData(device, &addr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
    }

    // MARK: Luminosité

    /// Écran intégré du MacBook ; MacBook fermé ou écran externe seul : macOS garde la main.
    private static func builtInDisplay() -> CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 8)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(8, &ids, &count) == .success else { return nil }
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }
}

/// Rappel de l'interception (fil principal : la source est sur la boucle principale).
private let mediaKeyCallback: CGEventTapCallBack = { _, type, event, refcon in
    let pass = Unmanaged.passUnretained(event)
    guard let refcon else { return pass }
    let interceptor = Unmanaged<MediaKeyInterceptor>.fromOpaque(refcon).takeUnretainedValue()
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        MainActor.assumeIsolated { interceptor.reenable() }
        return pass
    }
    guard type.rawValue == UInt32(NSEvent.EventType.systemDefined.rawValue), let ns = NSEvent(cgEvent: event),
          let press = MediaKey.decode(subtype: Int(ns.subtype.rawValue), data1: ns.data1) else { return pass }
    let flags = ns.modifierFlags
    // ⌥ seul : macOS ouvre les réglages Son ou Moniteurs ; on le laisse faire.
    if flags.contains(.option), !flags.contains(.shift) { return pass }
    let fine = flags.contains(.option) && flags.contains(.shift)
    let handled = MainActor.assumeIsolated { interceptor.handle(press, fine: fine) }
    return handled ? nil : pass
}
