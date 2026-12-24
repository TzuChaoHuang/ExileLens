import Carbon.HIToolbox
import CoreGraphics
import Foundation

struct ModifierSnapshot: CustomStringConvertible {
    var flags: CGEventFlags

    var description: String {
        var parts: [String] = []
        if flags.contains(.maskCommand) { parts.append("Cmd") }
        if flags.contains(.maskControl) { parts.append("Ctrl") }
        if flags.contains(.maskAlternate) { parts.append("Opt") }
        if flags.contains(.maskShift) { parts.append("Shift") }
        if flags.contains(.maskSecondaryFn) { parts.append("Fn") }
        return parts.isEmpty ? "none" : parts.joined(separator: "+")
    }
}

enum KeystrokeSenderError: LocalizedError {
    case accessibilityDenied
    case eventCreationFailed

    var errorDescription: String? {
        switch self {
        case .accessibilityDenied:
            return UIStrings.text(.accessibilityDenied)
        case .eventCreationFailed:
            return UIStrings.text(.eventCreationFailed)
        }
    }
}

enum KeystrokeSender {
    private static let cKey = CGKeyCode(kVK_ANSI_C)

    private static let modifierKeys: [(flag: CGEventFlags, key: CGKeyCode)] = [
        (.maskCommand, CGKeyCode(kVK_Command)),
        (.maskControl, CGKeyCode(kVK_Control)),
        (.maskAlternate, CGKeyCode(kVK_Option)),
        (.maskShift, CGKeyCode(kVK_Shift))
    ]

    static func currentModifiers() -> ModifierSnapshot {
        ModifierSnapshot(flags: CGEventSource.flagsState(.hidSystemState))
    }

    /// Sends a clean copy chord. Extra modifiers still held from a hotkey are
    /// waited on briefly, then lifted in the event stream if needed.
    static func sendCopy(_ shortcut: GameCopyShortcut) throws {
        guard AccessibilityPermission.isTrusted else {
            throw KeystrokeSenderError.accessibilityDenied
        }

        let intendedFlag: CGEventFlags = shortcut == .commandC ? .maskCommand : .maskControl
        let intendedKey: CGKeyCode = shortcut == .commandC ? CGKeyCode(kVK_Command) : CGKeyCode(kVK_Control)

        waitForUnrelatedModifiersToSettle(keeping: intendedFlag, timeout: 0.35)

        let before = CGEventSource.flagsState(.hidSystemState)
        for modifier in modifierKeys where modifier.flag != intendedFlag {
            if before.contains(modifier.flag) {
                try postKey(modifier.key, down: false, flags: [])
            }
        }

        usleep(8_000)

        let afterLift = CGEventSource.flagsState(.hidSystemState)
        let intendedAlreadyDown = afterLift.contains(intendedFlag)
        if !intendedAlreadyDown {
            try postKey(intendedKey, down: true, flags: intendedFlag)
            usleep(8_000)
        }

        try postKey(cKey, down: true, flags: intendedFlag)
        usleep(12_000)
        try postKey(cKey, down: false, flags: intendedFlag)
        usleep(8_000)

        if !intendedAlreadyDown {
            try postKey(intendedKey, down: false, flags: [])
        }
    }

    /// Wait only for modifiers that are not part of the copy chord.
    /// Control may stay held when sending Ctrl+C.
    private static func waitForUnrelatedModifiersToSettle(keeping intended: CGEventFlags, timeout: TimeInterval) {
        let deadline = Date().addingTimeInterval(timeout)
        let watched: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift]
        while Date() < deadline {
            let flags = CGEventSource.flagsState(.hidSystemState)
            let extras = flags.intersection(watched).subtracting(intended)
            if extras.isEmpty {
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
