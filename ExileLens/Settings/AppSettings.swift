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
        static let clickThroughHotkey = "clickThroughHotkey"
        static let searchHotkey = "searchHotkey"
        static let copyShortcut = "gameCopyShortcut"
        static let showOnLaunch = "showOverlayOnLaunch"
        static let quickPriceCheck = "priceCheckQuickMode"
        static let interfaceLanguage = "interfaceLanguage"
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

    var clickThroughHotkey: HotkeyChord {
        get { loadChord(Key.clickThroughHotkey) ?? .clickThroughDefault }
        set {
            saveChord(newValue, key: Key.clickThroughHotkey)
            notify()
        }
    }

    var searchHotkey: HotkeyChord {
        get { loadChord(Key.searchHotkey) ?? .searchDefault }
        set {
            saveChord(newValue, key: Key.searchHotkey)
            notify()
        }
    }

    func hotkey(for action: HotkeyAction) -> HotkeyChord? {
        switch action {
        case .toggleOverlay: return toggleHotkey
        case .copyItem: return copyHotkey
        case .toggleClickThrough: return clickThroughHotkey
        case .openSearch: return searchHotkey
        case .hideOverlay: return nil
        }
    }

    func setHotkey(_ chord: HotkeyChord, for action: HotkeyAction) {
        switch action {
        case .toggleOverlay: toggleHotkey = chord
        case .copyItem: copyHotkey = chord
        case .toggleClickThrough: clickThroughHotkey = chord
        case .openSearch: searchHotkey = chord
        case .hideOverlay: break
        }
    }

    func conflictingAction(for chord: HotkeyChord, excluding action: HotkeyAction) -> HotkeyAction? {
        HotkeyAction.rebindable.first { $0 != action && hotkey(for: $0) == chord }
    }

    var userHotkeyBindings: [HotkeyAction: HotkeyChord] {
        [
            .toggleOverlay: toggleHotkey,
            .copyItem: copyHotkey,
            .toggleClickThrough: clickThroughHotkey,
            .openSearch: searchHotkey
        ]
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

    var priceCheckQuickMode: Bool {
        get { defaults.bool(forKey: Key.quickPriceCheck) }
        set {
            defaults.set(newValue, forKey: Key.quickPriceCheck)
            notify()
        }
    }

    var interfaceLanguage: DisplayLanguage? {
        get {
            guard let raw = defaults.string(forKey: Key.interfaceLanguage) else { return nil }
            return DisplayLanguage(rawValue: raw)
        }
        set {
            if let newValue {
                defaults.set(newValue.rawValue, forKey: Key.interfaceLanguage)
            } else {
                defaults.removeObject(forKey: Key.interfaceLanguage)
            }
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
        clickThroughHotkey = .clickThroughDefault
        searchHotkey = .searchDefault
    }

    private func registerDefaults() {
        defaults.register(defaults: [
            Key.opacity: 0.94,
            Key.clickThrough: false,
            Key.copyShortcut: GameCopyShortcut.controlC.rawValue,
            Key.showOnLaunch: true,
            Key.quickPriceCheck: false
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
