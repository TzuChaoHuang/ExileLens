import Carbon.HIToolbox
import CoreGraphics
import Foundation

enum CopyShortcut: String {
    case commandC = "Cmd+C"
    case controlC = "Ctrl+C"

    var intendedFlag: CGEventFlags {
        switch self {
        case .commandC: return .maskCommand
        case .controlC: return .maskControl
        }
    }

    var intendedKey: CGKeyCode {
        switch self {
        case .commandC: return CGKeyCode(kVK_Command)
        case .controlC: return CGKeyCode(kVK_Control)
        }
    }

    var fileToken: String {
        switch self {
        case .commandC: return "cmd-c"
        case .controlC: return "ctrl-c"
        }
    }
}

struct ModifierSnapshot: CustomStringConvertible {
    var flags: CGEventFlags

    var description: String {
        var parts: [String] = []
        if flags.contains(.maskCommand) { parts.append("Cmd") }
        if flags.contains(.maskControl) { parts.append("Ctrl") }
        if flags.contains(.maskAlternate) { parts.append("Opt") }
        if flags.contains(.maskShift) { parts.append("Shift") }
        if flags.contains(.maskSecondaryFn) { parts.append("Fn") }
        if parts.isEmpty { return "none" }
        return parts.joined(separator: "+")
    }
}

enum KeystrokeSenderError: LocalizedError {
    case accessibilityDenied
    case eventCreationFailed

    var errorDescription: String? {
        switch self {
        case .accessibilityDenied:
            return "尚未取得輔助使用權限，無法送出模擬按鍵。"
        case .eventCreationFailed:
            return "無法建立 CGEvent 鍵盤事件。"
        }
    }
}

enum KeystrokeSender {
    private static let cKey = CGKeyCode(kVK_ANSI_C)

    private static let modifierKeys: [(flag: CGEventFlags, key: CGKeyCode, rightKey: CGKeyCode)] = [
        (.maskCommand, CGKeyCode(kVK_Command), CGKeyCode(kVK_RightCommand)),
        (.maskControl, CGKeyCode(kVK_Control), CGKeyCode(kVK_RightControl)),
        (.maskAlternate, CGKeyCode(kVK_Option), CGKeyCode(kVK_RightOption)),
        (.maskShift, CGKeyCode(kVK_Shift), CGKeyCode(kVK_RightShift))
    ]

    static func currentModifiers() -> ModifierSnapshot {
        ModifierSnapshot(flags: CGEventSource.flagsState(.hidSystemState))
    }

    /// Sends a clean Cmd+C or Ctrl+C to the frontmost app.
    /// Extra modifiers still held from a hotkey are lifted in the event stream first.
    static func sendCopy(_ shortcut: CopyShortcut) throws {
        guard AccessibilityPermission.isTrusted else {
            throw KeystrokeSenderError.accessibilityDenied
        }

        waitForHotkeyModifiersToSettle(timeout: 0.45)

        let before = CGEventSource.flagsState(.hidSystemState)

        for modifier in modifierKeys where modifier.flag != shortcut.intendedFlag {
            if before.contains(modifier.flag) {
                try postKey(modifier.key, down: false, flags: [])
            }
        }

        usleep(8_000)

        let afterLift = CGEventSource.flagsState(.hidSystemState)
        let intendedAlreadyDown = afterLift.contains(shortcut.intendedFlag)
        if !intendedAlreadyDown {
            try postKey(shortcut.intendedKey, down: true, flags: shortcut.intendedFlag)
            usleep(8_000)
        }

        try postKey(cKey, down: true, flags: shortcut.intendedFlag)
        usleep(12_000)
        try postKey(cKey, down: false, flags: shortcut.intendedFlag)
        usleep(8_000)

        if !intendedAlreadyDown {
            try postKey(shortcut.intendedKey, down: false, flags: [])
        }
    }

    /// Give the user a short window to release Control/Option from the probe hotkey.
    private static func waitForHotkeyModifiersToSettle(timeout: TimeInterval) {
        let deadline = Date().addingTimeInterval(timeout)
        let hotkeyMask: CGEventFlags = [.maskControl, .maskAlternate, .maskShift]
        while Date() < deadline {
            let flags = CGEventSource.flagsState(.hidSystemState)
            if flags.intersection(hotkeyMask).isEmpty {
                return
            }
            usleep(15_000)
        }
    }

    private static func postKey(_ key: CGKeyCode, down: Bool, flags: CGEventFlags) throws {
        let source = CGEventSource(stateID: .hidSystemState)
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down) else {
            throw KeystrokeSenderError.eventCreationFailed
        }
        event.flags = flags
        event.post(tap: .cghidEventTap)
    }
}
