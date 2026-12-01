import AVFoundation
import CoreAudio
import CoreMediaIO
import IslandCore

/// Micro et caméra pendant une visio : qui les utilise, et couper le micro d'un clic.
/// Le micro est coupé sur l'entrée par défaut (propriété « muet » si l'appareil l'a, sinon volume à zéro).
/// Il est toujours rétabli quand Island quitte, et au lancement suivant si Island s'est arrêtée en le laissant coupé.
@MainActor
final class CallDevicesProvider {
    private let model: IslandModel
    private var timer: Timer?
    private let system = AudioObjectID(kAudioObjectSystemObject)
    /// Appareil coupé, et comment le rétablir.
    private var mutedDevice: AudioDeviceID?
    private var usedMuteProperty = false

    private enum Key {
        static let savedVolume = "micSavedVolume"
        static let mutedDeviceUID = "micMutedDeviceUID"
        static let usedMuteProperty = "micUsedMuteProperty"
    }

    init(model: IslandModel) {
        self.model = model
        model.toggleMicMute = { [weak self] in self?.toggleMute() }
    }

    func start() {
        restoreLeftoverMute()
        poll()
        // Interroger toutes les 2 s coûte moins qu'écouter chaque appareil, et suit les appareils branchés en route.
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        timer?.tolerance = 0.5
    }

    /// À l'arrêt d'Island : le micro ne doit jamais rester coupé.
    func stop() {
        if model.callDevices.micMuted { unmute() }
    }

    private func poll() {
        guard Prefs.callControls else {
            if model.callDevices != CallDevices() { model.callDevices = CallDevices(micMuted: model.callDevices.micMuted) }
            return
        }
        var state = model.callDevices
        state.micInUse = defaultInput().map(isRunningSomewhere) ?? false
        state.cameraRunning = Self.anyCameraRunning()
        state.ownPreview = model.cameraPreviewOn
        if state != model.callDevices { model.callDevices = state }
    }

    // MARK: Micro

    private func toggleMute() {
        if model.callDevices.micMuted { unmute() } else { mute() }
        poll()
    }

    private func mute() {
        guard let device = defaultInput() else { return }
        let d = UserDefaults.standard
        if setMute(device, true) {
            usedMuteProperty = true
        } else if let volume = inputVolume(device) {
            usedMuteProperty = false
            d.set(volume, forKey: Key.savedVolume)
            guard setInputVolume(device, 0) else { return }
        } else {
            DebugLog.write("micro: ni muet ni volume réglables sur cet appareil")
            return
        }
        mutedDevice = device
        d.set(Self.uid(of: device), forKey: Key.mutedDeviceUID)
        d.set(usedMuteProperty, forKey: Key.usedMuteProperty)
        model.callDevices.micMuted = true
        DebugLog.write("micro: coupé (\(usedMuteProperty ? "muet" : "volume à zéro"))")
    }

    private func unmute() {
        let d = UserDefaults.standard
        if let device = mutedDevice {
            if usedMuteProperty {
                _ = setMute(device, false)
            } else {
                let saved = d.object(forKey: Key.savedVolume) as? Float
                _ = setInputVolume(device, CallDevices.volumeToRestore(saved: saved))
            }
        }
        mutedDevice = nil
        d.removeObject(forKey: Key.savedVolume)
        d.removeObject(forKey: Key.mutedDeviceUID)
        d.removeObject(forKey: Key.usedMuteProperty)
        model.callDevices.micMuted = false
        DebugLog.write("micro: rétabli")
    }

    /// Island s'est arrêtée en laissant le micro coupé : on le rétablit.
    private func restoreLeftoverMute() {
        let d = UserDefaults.standard
        guard let uid = d.string(forKey: Key.mutedDeviceUID) else { return }
        mutedDevice = Self.device(withUID: uid)
        usedMuteProperty = d.bool(forKey: Key.usedMuteProperty)
        model.callDevices.micMuted = true
        unmute()
    }

    private func defaultInput() -> AudioDeviceID? {
        var addr = Self.address(kAudioHardwarePropertyDefaultInputDevice)
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &id) == noErr, id != 0 else { return nil }
        return id
    }

    private func isRunningSomewhere(_ device: AudioDeviceID) -> Bool {
        var addr = Self.address(kAudioDevicePropertyDeviceIsRunningSomewhere)
        var running: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(device, &addr, 0, nil, &size, &running) == noErr && running != 0
    }

    private func setMute(_ device: AudioDeviceID, _ on: Bool) -> Bool {
        var addr = Self.address(kAudioDevicePropertyMute, scope: kAudioDevicePropertyScopeInput)
        guard AudioObjectHasProperty(device, &addr) else { return false }
        var settable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(device, &addr, &settable) == noErr, settable.boolValue else { return false }
        var value: UInt32 = on ? 1 : 0
        return AudioObjectSetPropertyData(device, &addr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value) == noErr
    }

    /// Éléments qui portent le volume d'entrée : le canal principal, sinon les canaux 1 et 2.
    private func volumeElements(_ device: AudioDeviceID) -> [AudioObjectPropertyElement] {
        [kAudioObjectPropertyElementMain, 1, 2].filter { element in
            var addr = Self.address(kAudioDevicePropertyVolumeScalar, scope: kAudioDevicePropertyScopeInput, element: element)
            var settable: DarwinBoolean = false
            return AudioObjectHasProperty(device, &addr)
                && AudioObjectIsPropertySettable(device, &addr, &settable) == noErr && settable.boolValue
        }
    }

    private func inputVolume(_ device: AudioDeviceID) -> Float? {
        guard let element = volumeElements(device).first else { return nil }
        var addr = Self.address(kAudioDevicePropertyVolumeScalar, scope: kAudioDevicePropertyScopeInput, element: element)
        var volume: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(device, &addr, 0, nil, &size, &volume) == noErr else { return nil }
        return volume
    }

    private func setInputVolume(_ device: AudioDeviceID, _ volume: Float) -> Bool {
        let elements = volumeElements(device)
        guard !elements.isEmpty else { return false }
        var ok = true
        for element in elements {
            var addr = Self.address(kAudioDevicePropertyVolumeScalar, scope: kAudioDevicePropertyScopeInput, element: element)
            var value = Float32(volume)
            ok = AudioObjectSetPropertyData(device, &addr, 0, nil, UInt32(MemoryLayout<Float32>.size), &value) == noErr && ok
        }
        return ok
    }

    private static func uid(of device: AudioDeviceID) -> String {
        var addr = address(kAudioDevicePropertyDeviceUID)
        var uid: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(device, &addr, 0, nil, &size, &uid) == noErr, let uid else { return "" }
        return uid.takeRetainedValue() as String
    }

    private static func device(withUID uid: String) -> AudioDeviceID? {
        var addr = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size) == noErr else { return nil }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &ids) == noErr else { return nil }
        return ids.first { Self.uid(of: $0) == uid }
    }

    private static func address(_ selector: AudioObjectPropertySelector,
                                scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                                element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
    }

    // MARK: Caméra

    /// Vrai si au moins une caméra tourne (CoreMediaIO), quelle que soit l'app.
    private static func anyCameraRunning() -> Bool {
        var addr = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
                                             mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                                             mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        let system = CMIOObjectID(kCMIOObjectSystemObject)
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(system, &addr, 0, nil, &size) == noErr, size > 0 else { return false }
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(system, &addr, 0, nil, size, &used, &ids) == noErr else { return false }
        for id in ids {
            var running = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
                                                    mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                                                    mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
            var value: UInt32 = 0
            var got: UInt32 = 0
            if CMIOObjectGetPropertyData(id, &running, 0, nil, UInt32(MemoryLayout<UInt32>.size), &got, &value) == noErr,
               value != 0 { return true }
        }
        return false
    }
}
