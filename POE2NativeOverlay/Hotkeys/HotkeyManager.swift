import Carbon
import Foundation

struct HotkeyRegistrationResult {
    var registered: [HotkeyAction: HotkeyChord] = [:]
    var conflicts: [String] = []
}

final class HotkeyManager {
    var onHotkey: ((HotkeyAction) -> Void)?

    private var handlerRef: EventHandlerRef?
    private var refs: [HotkeyAction: EventHotKeyRef] = [:]
    private let signature: OSType = 0x50324E4F // 'P2NO'

    func register(_ bindings: [HotkeyAction: HotkeyChord]) -> HotkeyRegistrationResult {
        var result = HotkeyRegistrationResult()
        do {
            try installHandlerIfNeeded()
        } catch {
            result.conflicts.append(error.localizedDescription)
            return result
        }

        unregisterAll()

        var seen: [HotkeyChord: HotkeyAction] = [:]
        for (action, chord) in bindings {
            if let other = seen[chord] {
                result.conflicts.append("「\(action.title)」和「\(other.title)」用了同一個快速鍵 \(chord.displayName)。")
                continue
            }
            seen[chord] = action

            var ref: EventHotKeyRef?
            let hotKeyID = EventHotKeyID(signature: signature, id: action.rawValue)
            let status = RegisterEventHotKey(
                chord.keyCode,
                chord.carbonModifiers,
                hotKeyID,
                GetApplicationEventTarget(),
                0,
                &ref
            )
            if status == noErr, let ref {
                refs[action] = ref
                result.registered[action] = chord
            } else if status == eventHotKeyExistsErr {
                result.conflicts.append("快速鍵 \(chord.displayName) 已被其他程式占用，無法綁定「\(action.title)」。")
            } else {
                result.conflicts.append("無法註冊「\(action.title)」的快速鍵 \(chord.displayName)（\(status)）。")
            }
        }
        return result
    }

    func unregister(_ action: HotkeyAction) {
        if let ref = refs.removeValue(forKey: action) {
            UnregisterEventHotKey(ref)
        }
    }

    func unregisterAll() {
        for (_, ref) in refs {
            UnregisterEventHotKey(ref)
        }
        refs.removeAll()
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
                if let action = HotkeyAction(rawValue: hotKeyID.id) {
                    DispatchQueue.main.async {
                        manager.onHotkey?(action)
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
}
