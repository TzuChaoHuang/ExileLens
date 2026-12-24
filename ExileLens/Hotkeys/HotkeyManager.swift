import Carbon
import Foundation

enum HotkeyConflict: Equatable {
    case needModifier
    case duplicate(action: HotkeyAction, other: HotkeyAction, chord: String)
    case taken(chord: String, action: HotkeyAction)
    case registerFailed(action: HotkeyAction, chord: String, status: Int)
    case handlerFailed(status: Int)
    case settingsConflict(other: HotkeyAction)

    var message: String {
        switch self {
        case .needModifier:
            return UIStrings.text(.hotkeyNeedModifier)
        case .duplicate(let action, let other, let chord):
            return UIStrings.format(.hotkeyDuplicate, action.title, other.title, chord)
        case .taken(let chord, let action):
            return UIStrings.format(.hotkeyTaken, chord, action.title)
        case .registerFailed(let action, let chord, let status):
            return UIStrings.format(.hotkeyRegisterFailed, action.title, chord, status)
        case .handlerFailed(let status):
            return UIStrings.format(.hotkeyHandlerFailed, status)
        case .settingsConflict(let other):
            return UIStrings.format(.hotkeyConflict, other.title)
        }
    }
}

struct HotkeyRegistrationResult {
    var registered: [HotkeyAction: HotkeyChord] = [:]
    var conflicts: [HotkeyConflict] = []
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
        } catch let error as HotkeyInstallError {
            result.conflicts.append(.handlerFailed(status: error.status))
            return result
        } catch {
            result.conflicts.append(.handlerFailed(status: -1))
            return result
        }

        unregisterAll()

        var seen: [HotkeyChord: HotkeyAction] = [:]
        for (action, chord) in bindings {
            if let other = seen[chord] {
                result.conflicts.append(.duplicate(action: action, other: other, chord: chord.displayName))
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
                result.conflicts.append(.taken(chord: chord.displayName, action: action))
            } else {
                result.conflicts.append(.registerFailed(action: action, chord: chord.displayName, status: Int(status)))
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
            throw HotkeyInstallError(status: Int(status))
        }
    }
}

private struct HotkeyInstallError: Error {
    var status: Int
}
