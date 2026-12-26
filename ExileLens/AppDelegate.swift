import AppKit
import Carbon
import Sparkle

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let overlay = OverlayPanelController()
    private let searchWindow = ItemSearchWindowController()
    private let settingsWindow = SettingsWindowController()
    private let networkCheckWindow = NetworkCheckWindowController()
    private let tradeLoginWindow = TradeLoginWindowController()
    private let languageChooser = LanguageChooserWindowController()
    private let hotkeys = HotkeyManager()
    private let frontmost = FrontmostTracker()
    private lazy var copyService = ItemCopyService(frontmost: frontmost)
    private var statusItem: NSStatusItem?
    private var clickThroughMenuItem: NSMenuItem?
    private var permissionTimer: Timer?
    private var escapeMonitor: Any?
    private var registeredBindings: [HotkeyAction: HotkeyChord] = [:]
    private var pendingOverlayUpdate: (() -> Void)?
    private var startedNormalUI = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        applyPreviewLanguage()
        AppLog.shared.write("launch pid=\(ProcessInfo.processInfo.processIdentifier) trusted=\(AccessibilityPermission.isTrusted)")
        if CommandLine.arguments.contains("--verify-network") {
            AppLog.shared.write("phase2 verification launch")
            Task { @MainActor in
                _ = await Phase2Verifier.run()
                NSApp.terminate(nil)
            }
            return
        }
        if CommandLine.arguments.contains("--verify-parser") {
            AppLog.shared.write("phase3 parser verification launch")
            _ = Phase3Verifier.run()
            NSApp.terminate(nil)
            return
        }
        if CommandLine.arguments.contains("--verify-price") {
            AppLog.shared.write("price verification launch")
            _ = PriceVerifier.run()
            NSApp.terminate(nil)
            return
        }
        if CommandLine.arguments.contains("--verify-copy-price") {
            AppLog.shared.write("copy price verification launch")
            applyPreviewLanguage()
            overlay.show(reason: "verify-copy-price")
            Task { @MainActor in
                _ = await CopyPriceVerifier.run(overlay: overlay)
                NSApp.terminate(nil)
            }
            return
        }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(languageDidChange),
            name: DisplayLanguage.didChangeNotification,
            object: nil
        )
        if CommandLine.arguments.contains("--preview-language-chooser") {
            installChooserChrome()
            languageChooser.showChooser()
            return
        }
        if CommandLine.arguments.contains("--preview-settings") {
            installChrome()
            applySettings()
            settingsWindow.show()
            return
        }
        if let preview = previewRequest() {
            installChrome()
            applySettings()
            if case .search(let query) = preview {
                searchWindow.showPreview(query: query)
                return
            }
            if case .searchSelected(let name) = preview {
                searchWindow.showPreviewSelection(name: name)
                return
            }
            if case .searchFilters = preview {
                searchWindow.showPreviewFilters()
                return
            }
            if case .searchDefault = preview {
                searchWindow.showPreviewDefault()
                return
            }
            if case .searchCollapsed = preview {
                searchWindow.showPreviewCollapsed()
                return
            }
            if case .searchExpanded = preview {
                searchWindow.showPreviewExpanded()
                return
            }
            if case .searchConditions = preview {
                searchWindow.showPreviewConditions()
                return
            }
            overlay.show(reason: "preview")
            switch preview {
            case .empty:
                overlay.showEmpty()
            case .sample(let text):
                overlay.showParseResult(text)
            case .copied(let text):
                overlay.showCopiedItem(text)
            case .fixture(let text, let listing):
                overlay.showFixtureListings(text, select: listing)
            case .search, .searchSelected, .searchFilters, .searchDefault, .searchCollapsed, .searchExpanded, .searchConditions:
                break
            }
            return
        }
        if !DisplayLanguage.hasChosenLanguage {
            installChooserChrome()
            languageChooser.onChoose = { [weak self] _ in
                self?.startNormalUI()
            }
            languageChooser.showChooser()
            return
        }
        startNormalUI()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !languageReady {
            languageChooser.showChooser()
            return true
        }
        overlay.show(reason: "reopen")
        registerEscapeHotkeyIfNeeded()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        overlay.persistFrame()
        permissionTimer?.invalidate()
        hotkeys.unregisterAll()
        removeEscapeMonitor()
        frontmost.stop()
        AppLog.shared.write("quit")
    }

    private func wireCallbacks() {
        overlay.onOpenSettings = { [weak self] in self?.openSettings() }
        overlay.onRequestPermission = { [weak self] in self?.requestPermission() }
        overlay.onTestCopy = { [weak self] in self?.runCopyTest() }
        overlay.onHide = { [weak self] in self?.unregisterEscapeHotkey() }
        overlay.onShow = { [weak self] in self?.applyPendingOverlayUpdate() }
        overlay.onLogin = { [weak self] in self?.tradeLoginWindow.showAndLoad() }
        networkCheckWindow.onLogin = { [weak self] in self?.tradeLoginWindow.showAndLoad() }

        settingsWindow.onHotkeysChanged = { [weak self] in
            self?.registerHotkeys()
        }
        settingsWindow.onRequestPermission = { [weak self] in self?.requestPermission() }
        settingsWindow.onOpenAccessibilitySettings = {
            AccessibilityPermission.openSystemSettings()
        }

        hotkeys.onHotkey = { [weak self] action in
            self?.handleHotkey(action)
        }
    }

    private var languageReady: Bool {
        DisplayLanguage.hasChosenLanguage || previewLaunch
    }

    private var previewLaunch: Bool {
        CommandLine.arguments.contains(where: { $0.hasPrefix("--preview-") })
    }

    private func requireLanguage() -> Bool {
        if languageReady { return true }
        languageChooser.showChooser()
        return false
    }

    private func handleHotkey(_ action: HotkeyAction) {
        guard requireLanguage() else { return }
        switch action {
        case .toggleOverlay:
            overlay.toggle(reason: "hotkey-toggle")
            if overlay.isVisible {
                registerEscapeHotkeyIfNeeded()
            } else {
                unregisterEscapeHotkey()
            }
        case .copyItem:
            AppLog.shared.write("hotkey copy overlayVisible=\(overlay.isVisible)")
            runCopyTest()
        case .hideOverlay:
            if overlay.isVisible {
                overlay.hide(reason: "escape")
                unregisterEscapeHotkey()
            }
        case .toggleClickThrough:
            toggleClickThrough(reason: "hotkey")
        case .openSearch:
            searchWindow.show()
        }
    }

    private func toggleClickThrough(reason: String) {
        let enabled = !AppSettings.shared.clickThrough
        AppSettings.shared.clickThrough = enabled
        AppLog.shared.write("click-through \(enabled ? "on" : "off") reason=\(reason) overlayVisible=\(overlay.isVisible)")
    }

    private func runCopyTest() {
        pendingOverlayUpdate = nil
        if !overlay.isVisible {
            overlay.show(reason: "copy")
            registerEscapeHotkeyIfNeeded()
        }
        overlay.showCopyError(UIStrings.format(.copySimulating, AppSettings.shared.gameCopyShortcut.rawValue))
        copyService.copyItem(using: AppSettings.shared.gameCopyShortcut) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let copy):
                self.presentCopyResult(copy)
                AppLog.shared.write("copy result changed=\(copy.changed) overlayVisible=\(self.overlay.isVisible)")
            case .failure(let error):
                self.presentCopyError(error.localizedDescription)
                AppLog.shared.write("copy error \(error.localizedDescription) overlayVisible=\(self.overlay.isVisible)")
            }
        }
    }

    private func presentCopyResult(_ copy: ItemCopyResult) {
        pendingOverlayUpdate = nil
        overlay.showCopyResult(copy)
        if copy.changed {
            overlay.showCopiedItem(copy.text)
        }
    }

    private func presentCopyError(_ message: String) {
        pendingOverlayUpdate = nil
        overlay.showCopyError(message)
    }

    private func applyPendingOverlayUpdate() {
        guard let update = pendingOverlayUpdate else { return }
        pendingOverlayUpdate = nil
        update()
    }

    private func applySettings() {
        overlay.apply(settings: AppSettings.shared)
        overlay.updateHotkeys(
            toggle: AppSettings.shared.toggleHotkey,
            copy: AppSettings.shared.copyHotkey,
            clickThrough: AppSettings.shared.clickThroughHotkey
        )
        settingsWindow.refreshFromSettings()
        updateClickThroughMenuItem()
    }

    @objc private func settingsDidChange() {
        applySettings()
    }

    @objc private func languageDidChange() {
        StatNameIndex.shared.reload()
        guard languageReady else { return }
        if startedNormalUI || previewLaunch {
            refreshLocalizedChrome()
        }
        refreshLocalizedWindows()
        applySettings()
    }

    private func refreshLocalizedChrome() {
        NSApp.mainMenu = buildMainMenu()
        setupStatusItem()
    }

    private func refreshLocalizedWindows() {
        settingsWindow.refreshLanguage()
        overlay.refreshLanguage()
        searchWindow.refreshLanguage()
        networkCheckWindow.refreshLanguage()
        tradeLoginWindow.refreshLanguage()
    }

    private func installChooserChrome() {
        NSApp.mainMenu = buildChooserMenu()
        if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
            self.statusItem = nil
        }
    }

    private func installChrome() {
        refreshLocalizedWindows()
        NSApp.mainMenu = buildMainMenu()
        setupStatusItem()
        wireCallbacks()
        frontmost.start()
    }

    private func startNormalUI() {
        guard !startedNormalUI else { return }
        startedNormalUI = true
        installChrome()
        applySettings()
        registerHotkeys()
        overlay.updatePermission(trusted: AccessibilityPermission.isTrusted)
        settingsWindow.refreshPermission()

        if !AccessibilityPermission.isTrusted {
            AccessibilityPermission.requestTrustPrompt()
        }

        if AppSettings.shared.showOverlayOnLaunch {
            overlay.show(reason: "launch")
            registerEscapeHotkeyIfNeeded()
        } else {
            AppLog.shared.write("overlay stays hidden on launch by setting")
        }

        startPermissionTimer()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(settingsDidChange),
            name: AppSettings.didChangeNotification,
            object: nil
        )
        startUpdaterIfNeeded()
    }

    private func applyPreviewLanguage() {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: "--preview-language"), args.indices.contains(index + 1) else { return }
        switch args[index + 1] {
        case "english", "en":
            DisplayLanguage.previewOverride = .english
        case "zhHant", "zh-Hant", "zh", "cmn-Hant":
            DisplayLanguage.previewOverride = .zhHant
        default:
            break
        }
    }

    private func registerHotkeys() {
        let bindings = AppSettings.shared.userHotkeyBindings
        let result = hotkeys.register(bindings)
        registeredBindings = result.registered
        settingsWindow.conflicts = result.conflicts
        if result.conflicts.isEmpty {
            AppLog.shared.write("hotkeys registered toggle=\(AppSettings.shared.toggleHotkey.displayName) copy=\(AppSettings.shared.copyHotkey.displayName) clickThrough=\(AppSettings.shared.clickThroughHotkey.displayName) search=\(AppSettings.shared.searchHotkey.displayName)")
        } else {
            AppLog.shared.write("hotkey conflicts: \(result.conflicts.map(\.message).joined(separator: " | "))")
            settingsWindow.show()
        }
        if overlay.isVisible {
            registerEscapeHotkeyIfNeeded()
        }
    }

    private func registerEscapeHotkeyIfNeeded() {
        unregisterEscapeHotkey()
        let escape = HotkeyChord(keyCode: UInt32(kVK_Escape), carbonModifiers: 0)
        var bindings = registeredBindings
        bindings[.hideOverlay] = escape
        let result = hotkeys.register(bindings)
        registeredBindings = result.registered.filter { $0.key != .hideOverlay }
        if result.registered[.hideOverlay] == nil {
            AppLog.shared.write("escape hotkey unavailable; falling back to local monitor")
        }
        installEscapeMonitor()
    }

    private func unregisterEscapeHotkey() {
        removeEscapeMonitor()
        let result = hotkeys.register(AppSettings.shared.userHotkeyBindings)
        registeredBindings = result.registered
    }

    private func updateClickThroughMenuItem() {
        let settings = AppSettings.shared
        let state = settings.clickThrough ? UIStrings.text(.clickThroughOn) : UIStrings.text(.clickThroughOff)
        clickThroughMenuItem?.title = UIStrings.format(.clickThroughMenu, state, settings.clickThroughHotkey.displayName)
        clickThroughMenuItem?.state = settings.clickThrough ? .on : .off
    }

    private func installEscapeMonitor() {
        removeEscapeMonitor()
        escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == UInt16(kVK_Escape), self?.overlay.isVisible == true {
                self?.overlay.hide(reason: "escape-local")
                self?.unregisterEscapeHotkey()
                return nil
            }
            return event
        }
    }

    private func removeEscapeMonitor() {
        if let escapeMonitor {
            NSEvent.removeMonitor(escapeMonitor)
        }
        escapeMonitor = nil
    }

    private func startPermissionTimer() {
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            let trusted = AccessibilityPermission.isTrusted
            self.overlay.updatePermission(trusted: trusted)
            self.settingsWindow.refreshPermission()
        }
    }

    private func requestPermission() {
        AccessibilityPermission.requestTrustPrompt()
        overlay.updatePermission(trusted: AccessibilityPermission.isTrusted)
        settingsWindow.refreshPermission()
    }

    private func openSettings() {
        guard requireLanguage() else { return }
        settingsWindow.show()
    }

    private func setupStatusItem() {
        let item = statusItem ?? NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "ExileLens"
        let menu = NSMenu()
        menu.addItem(withTitle: UIStrings.text(.menuShowOverlay), action: #selector(showOverlayFromMenu), keyEquivalent: "")
        menu.addItem(withTitle: UIStrings.text(.menuHideOverlay), action: #selector(hideOverlayFromMenu), keyEquivalent: "")
        menu.addItem(withTitle: UIStrings.text(.menuSearchItems), action: #selector(openSearchFromMenu), keyEquivalent: "f")
        let clickItem = NSMenuItem(title: UIStrings.text(.hotkeyClickThrough), action: #selector(toggleClickThroughFromMenu), keyEquivalent: "")
        menu.addItem(clickItem)
        clickThroughMenuItem = clickItem
        menu.addItem(withTitle: UIStrings.text(.menuSettings), action: #selector(openSettingsFromMenu), keyEquivalent: ",")
        menu.addItem(withTitle: UIStrings.text(.menuCopyItem), action: #selector(copyFromMenu), keyEquivalent: "")
        menu.addItem(withTitle: UIStrings.text(.menuNetworkCheck), action: #selector(openNetworkCheckFromMenu), keyEquivalent: "")
        menu.addItem(withTitle: UIStrings.text(.menuParseClipboard), action: #selector(parseClipboardFromMenu), keyEquivalent: "")
        menu.addItem(withTitle: UIStrings.text(.menuTradeLogin), action: #selector(openTradeLoginFromMenu), keyEquivalent: "")
        menu.addItem(withTitle: UIStrings.text(.menuCheckForUpdates), action: #selector(checkForUpdatesFromMenu), keyEquivalent: "")
        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: UIStrings.text(.menuRequestPermission), action: #selector(requestPermissionFromMenu), keyEquivalent: "")
        menu.addItem(withTitle: UIStrings.text(.menuOpenAccessibility), action: #selector(openAccessibilityFromMenu), keyEquivalent: "")
        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: UIStrings.text(.menuQuit), action: #selector(quitFromMenu), keyEquivalent: "q")
        for menuItem in menu.items {
            menuItem.target = self
        }
        item.menu = menu
        statusItem = item
        updateClickThroughMenuItem()
    }

    private func buildChooserMenu() -> NSMenu {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "結束 ExileLens / Quit ExileLens", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)
        return main
    }

    private func buildMainMenu() -> NSMenu {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: UIStrings.text(.menuAbout), action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(withTitle: UIStrings.text(.menuSettings), action: #selector(openSettingsFromMenu), keyEquivalent: ",")
        appMenu.items.last?.target = self
        appMenu.addItem(withTitle: UIStrings.text(.menuSearchItems), action: #selector(openSearchFromMenu), keyEquivalent: "f")
        appMenu.items.last?.target = self
        appMenu.addItem(withTitle: UIStrings.text(.menuCheckForUpdates), action: #selector(checkForUpdatesFromMenu), keyEquivalent: "")
        appMenu.items.last?.target = self
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: UIStrings.text(.menuQuitApp), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem(title: UIStrings.text(.menuEdit), action: nil, keyEquivalent: "")
        let editMenu = NSMenu(title: UIStrings.text(.menuEdit))
        editMenu.addItem(withTitle: UIStrings.text(.menuCut), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: UIStrings.text(.menuCopy), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: UIStrings.text(.menuPaste), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: UIStrings.text(.menuSelectAll), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        main.addItem(editItem)
        return main
    }

    @objc private func showOverlayFromMenu() {
        guard requireLanguage() else { return }
        overlay.show(reason: "menu-show")
        registerEscapeHotkeyIfNeeded()
    }

    @objc private func hideOverlayFromMenu() {
        guard requireLanguage() else { return }
        overlay.hide(reason: "menu-hide")
        unregisterEscapeHotkey()
    }

    @objc private func openSearchFromMenu() {
        guard requireLanguage() else { return }
        searchWindow.show()
    }

    @objc private func toggleClickThroughFromMenu() {
        guard requireLanguage() else { return }
        toggleClickThrough(reason: "menu")
    }
    @objc private func openSettingsFromMenu() { openSettings() }
    @objc private func checkForUpdatesFromMenu() {
        AppUpdater.shared.checkForUpdates(nil)
    }

    private func startUpdaterIfNeeded() {
        if CommandLine.arguments.contains(where: { $0.hasPrefix("--verify-") }) {
            return
        }
        AppUpdater.shared.start()
    }
    @objc private func copyFromMenu() {
        guard requireLanguage() else { return }
        runCopyTest()
    }
    @objc private func openNetworkCheckFromMenu() {
        guard requireLanguage() else { return }
        networkCheckWindow.showAndFocus()
    }
    @objc private func parseClipboardFromMenu() {
        guard requireLanguage() else { return }
        let text = NSPasteboard.general.string(forType: .string) ?? ""
        overlay.show(reason: "parse-clipboard")
        registerEscapeHotkeyIfNeeded()
        overlay.showParseResult(text)
    }
    @objc private func openTradeLoginFromMenu() {
        guard requireLanguage() else { return }
        tradeLoginWindow.showAndLoad()
    }
    @objc private func requestPermissionFromMenu() {
        guard requireLanguage() else { return }
        requestPermission()
    }
    @objc private func openAccessibilityFromMenu() {
        guard requireLanguage() else { return }
        AccessibilityPermission.openSystemSettings()
    }
    @objc private func quitFromMenu() { NSApp.terminate(nil) }

    private enum PreviewRequest {
        case empty
        case sample(String)
        case copied(String)
        case fixture(String, Int?)
        case search(String)
        case searchSelected(String)
        case searchFilters
        case searchDefault
        case searchCollapsed
        case searchExpanded
        case searchConditions
    }

    private func previewRequest() -> PreviewRequest? {
        let args = CommandLine.arguments
        if args.contains("--preview-empty") {
            return .empty
        }
        if args.contains("--preview-search-filters") {
            return .searchFilters
        }
        if args.contains("--preview-search-default") {
            return .searchDefault
        }
        if args.contains("--preview-search-collapsed") {
            return .searchCollapsed
        }
        if args.contains("--preview-search-expanded") {
            return .searchExpanded
        }
        if args.contains("--preview-search-conditions") {
            return .searchConditions
        }
        if let index = args.firstIndex(of: "--preview-search-selected") {
            let name = args.indices.contains(index + 1) ? args[index + 1] : "帝金護身符"
            return .searchSelected(name)
        }
        if let index = args.firstIndex(of: "--preview-search") {
            let query = args.indices.contains(index + 1) ? args[index + 1] : "帝金"
            return .search(query)
        }
        if let index = args.firstIndex(of: "--preview-copy-parse") {
            let name = args.indices.contains(index + 1) ? args[index + 1] : "zh-real-rare-mace"
            return .copied(Phase3Verifier.loadSample(name) ?? "")
        }
        if args.contains("--preview-fixture-listings") {
            let sampleIndex = args.firstIndex(of: "--preview-fixture-listings").map { $0 + 1 }
            let sampleName = sampleIndex.flatMap { args.indices.contains($0) && !args[$0].hasPrefix("--") ? args[$0] : nil } ?? "zh-real-rare-mace"
            let text = Phase3Verifier.loadSample(sampleName) ?? ""
            var listing: Int?
            if let index = args.firstIndex(of: "--preview-select-listing"), args.indices.contains(index + 1) {
                listing = Int(args[index + 1])
            }
            return .fixture(text, listing)
        }
        guard let index = args.firstIndex(of: "--preview-sample"), args.indices.contains(index + 1) else {
            return nil
        }
        let name = args[index + 1]
        guard let text = Phase3Verifier.loadSample(name) else {
            return .sample("")
        }
        return .sample(text)
    }
}
