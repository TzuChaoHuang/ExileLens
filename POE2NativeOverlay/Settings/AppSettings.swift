import AppKit
import Foundation

enum GameCopyShortcut: String, Codable, CaseIterable {
    case controlC = "Ctrl+C"
    case commandC = "Cmd+C"
}

final class AppSettings {
    static let shared = AppSettings()
    static let didChangeNotification = Notification.Name("POE2NativeOverlaySettingsDidChange")

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private enum Key {
        static let opacity = "overlayOpacity"
        static let clickThrough = "overlayClickThrough"
        static let frame = "overlayFrame"
        static let toggleHotkey = "toggleHotkey"
        static let copyHotkey = "copyHotkey"
        static let copyShortcut = "gameCopyShortcut"
        static let showOnLaunch = "showOverlayOnLaunch"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        registerDefaults()
    }

    var overlayOpacity: Double {
        get { min(1.0, max(0.35, defaults.double(forKey: Key.opacity))) }
        set {
            defaults.set(min(1.0, max(0.35, newValue)), forKey: Key.opacity)
            notify()
        }
    }

    var clickThrough: Bool {
        get { defaults.bool(forKey: Key.clickThrough) }
        set {
            defaults.set(newValue, forKey: Key.clickThrough)
            notify()
        }
    }

    var overlayFrame: NSRect? {
        get {
            guard let raw = defaults.string(forKey: Key.frame) else { return nil }
            let rect = NSRectFromString(raw)
            return rect.width > 0 && rect.height > 0 ? rect : nil
        }
        set {
            if let newValue {
                defaults.set(NSStringFromRect(newValue), forKey: Key.frame)
            } else {
                defaults.removeObject(forKey: Key.frame)
            }
        }
    }

    var toggleHotkey: HotkeyChord {
        get { loadChord(Key.toggleHotkey) ?? .toggleDefault }
        set {
            saveChord(newValue, key: Key.toggleHotkey)
            notify()
        }
    }

    var copyHotkey: HotkeyChord {
        get { loadChord(Key.copyHotkey) ?? .copyDefault }
        set {
            saveChord(newValue, key: Key.copyHotkey)
            notify()
        }
    }

    var gameCopyShortcut: GameCopyShortcut {
        get {
            GameCopyShortcut(rawValue: defaults.string(forKey: Key.copyShortcut) ?? "") ?? .controlC
        }
        set {
            defaults.set(newValue.rawValue, forKey: Key.copyShortcut)
            notify()
        }
    }

    var showOverlayOnLaunch: Bool {
        get { defaults.object(forKey: Key.showOnLaunch) as? Bool ?? true }
        set {
            defaults.set(newValue, forKey: Key.showOnLaunch)
            notify()
        }
    }

    func resetHotkeys() {
        toggleHotkey = .toggleDefault
        copyHotkey = .copyDefault
    }

    private func registerDefaults() {
        defaults.register(defaults: [
            Key.opacity: 0.94,
            Key.clickThrough: false,
            Key.copyShortcut: GameCopyShortcut.controlC.rawValue,
            Key.showOnLaunch: true
        ])
    }

    private func loadChord(_ key: String) -> HotkeyChord? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? decoder.decode(HotkeyChord.self, from: data)
    }

    private func saveChord(_ chord: HotkeyChord, key: String) {
        if let data = try? encoder.encode(chord) {
            defaults.set(data, forKey: key)
        }
    }

    private func notify() {
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }
}
