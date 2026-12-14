import AppKit
import Carbon.HIToolbox
import SCRNCore

/// Global hotkeys via Carbon RegisterEventHotKey (no Accessibility permission needed).
@MainActor
final class HotkeyManager {
    var onTrigger: ((CaptureMode) -> Void)?

    private var refs: [EventHotKeyRef] = []
    private var idToMode: [UInt32: CaptureMode] = [:]
    private var handlerRef: EventHandlerRef?
    private var current: [CaptureMode: Hotkey] = [:]
    private static let signature: OSType = 0x5343_524E // 'SCRN'

    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let userData = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            var hkID = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &hkID)
            guard status == noErr else { return status }
            let manager = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()
            let id = hkID.id
            DispatchQueue.main.async { MainActor.assumeIsolated { manager.fire(id) } }
            return noErr
        }, 1, &spec, userData, &handlerRef)
    }

    private func fire(_ id: UInt32) {
        if let mode = idToMode[id] { onTrigger?(mode) }
    }

    /// Registers all hotkeys, replacing previous ones. Returns per-mode success (false = in use / failed).
    @discardableResult
    func register(_ hotkeys: [CaptureMode: Hotkey]) -> [CaptureMode: Bool] {
        unregisterAll()
        current = hotkeys
        var result: [CaptureMode: Bool] = [:]
        for (index, mode) in CaptureMode.allCases.enumerated() {
            guard let hk = hotkeys[mode] else { continue }
            let id = UInt32(index + 1)
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(hk.keyCode, hk.carbonModifiers,
                                             EventHotKeyID(signature: Self.signature, id: id),
                                             GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref {
                refs.append(ref)
                idToMode[id] = mode
                result[mode] = true
            } else {
                result[mode] = false
            }
        }
        return result
    }

    /// Temporarily disables hotkeys (e.g. while recording a new shortcut).
    func suspend() { unregisterAll() }
    func resume() { register(current) }

    private func unregisterAll() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs.removeAll()
        idToMode.removeAll()
    }
}
