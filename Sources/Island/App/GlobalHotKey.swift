import Carbon.HIToolbox
import Foundation

/// Raccourci clavier global (Carbon `RegisterEventHotKey`) : ne demande aucune autorisation d'accessibilité,
/// et ne voit que la combinaison enregistrée, jamais le reste de la frappe.
@MainActor
final class GlobalHotKey {
    private var ref: EventHotKeyRef?
    private static var handlers: [UInt32: () -> Void] = [:]
    private static var installed = false
    private let id: UInt32

    /// - Parameters:
    ///   - keyCode: code de touche Carbon, par exemple `kVK_ANSI_I`.
    ///   - modifiers: combinaison Carbon, par exemple `cmdKey | optionKey`.
    init?(id: UInt32, keyCode: Int, modifiers: Int, action: @escaping () -> Void) {
        self.id = id
        Self.installHandler()
        Self.handlers[id] = action
        let hotKeyID = EventHotKeyID(signature: OSType(0x49534C44) /* ISLD */, id: id)
        let status = RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), hotKeyID, GetApplicationEventTarget(), 0, &ref)
        guard status == noErr else {
            DebugLog.write("raccourci clavier \(id) : déjà pris (\(status))")
            Self.handlers[id] = nil
            return nil
        }
    }

    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
        Self.handlers[id] = nil
    }

    private static func installHandler() {
        guard !installed else { return }
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hotKeyID = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            let id = hotKeyID.id
            DispatchQueue.main.async { MainActor.assumeIsolated { GlobalHotKey.handlers[id]?() } }
            return noErr
        }, 1, &spec, nil, nil)
    }
}
