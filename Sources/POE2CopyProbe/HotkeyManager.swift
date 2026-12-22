import Carbon
import Foundation

enum ProbeHotkey: UInt32 {
    case togglePanel = 1
    case sendCommandC = 2
    case sendControlC = 3
    case readClipboard = 4
}

final class HotkeyManager {
    var onHotkey: ((ProbeHotkey) -> Void)?

    private var handlerRef: EventHandlerRef?
    private var hotKeyRefs: [EventHotKeyRef] = []
    private let signature: OSType = 0x50324350 // 'P2CP'

    func registerDefaults() throws {
        try installHandlerIfNeeded()
        unregisterAll()

        // Control+Option avoids colliding with the game's own Cmd+C / Ctrl+C.
        try register(keyCode: UInt32(kVK_ANSI_P), modifiers: UInt32(controlKey | optionKey), id: .togglePanel)
        try register(keyCode: UInt32(kVK_ANSI_1), modifiers: UInt32(controlKey | optionKey), id: .sendCommandC)
        try register(keyCode: UInt32(kVK_ANSI_2), modifiers: UInt32(controlKey | optionKey), id: .sendControlC)
        try register(keyCode: UInt32(kVK_ANSI_3), modifiers: UInt32(controlKey | optionKey), id: .readClipboard)
    }

    func unregisterAll() {
        for ref in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
    }

    deinit {
        unregisterAll()
        if let handlerRef {
            RemoveEventHandler(handlerRef)
        }
    }

    private func installHandlerIfNeeded() throws {
        guard handlerRef == nil else { return }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let userData = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { (_, event, userData) -> OSStatus in
                guard let event, let userData else { return noErr }
                var hotKeyID = EventHotKeyID()
                let err = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard err == noErr else { return err }
                let manager = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()
                if let hotkey = ProbeHotkey(rawValue: hotKeyID.id) {
                    DispatchQueue.main.async {
                        manager.onHotkey?(hotkey)
                    }
                }
                return noErr
            },
            1,
            &eventType,
            userData,
            &handlerRef
        )
        if status != noErr {
            throw NSError(domain: "HotkeyManager", code: Int(status), userInfo: [
                NSLocalizedDescriptionKey: "無法安裝全域快速鍵處理常式 (\(status))"
            ])
        }
    }

    private func register(keyCode: UInt32, modifiers: UInt32, id: ProbeHotkey) throws {
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: signature, id: id.rawValue)
        let status = RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &ref)
        if status != noErr || ref == nil {
            throw NSError(domain: "HotkeyManager", code: Int(status), userInfo: [
                NSLocalizedDescriptionKey: "無法註冊快速鍵 \(id) (\(status))"
            ])
        }
        if let ref {
            hotKeyRefs.append(ref)
        }
    }
}
