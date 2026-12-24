import AppKit
import Carbon

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let overlay = OverlayPanelController()
    private let searchWindow = ItemSearchWindowController()
    private let settingsWindow = SettingsWindowController()
    private let networkCheckWindow = NetworkCheckWindowController()
    private let tradeLoginWindow = TradeLoginWindowController()
    private let hotkeys = HotkeyManager()
    private let frontmost = FrontmostTracker()
    private lazy var copyService = ItemCopyService(frontmost: frontmost)
    private var statusItem: NSStatusItem?
    private var clickThroughMenuItem: NSMenuItem?
    private var permissionTimer: Timer?
    private var escapeMonitor: Any?
    private var registeredBindings: [HotkeyAction: HotkeyChord] = [:]
    private var pendingOverlayUpdate: (() -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = buildMainMenu()
        setupStatusItem()
        wireCallbacks()
        frontmost.start()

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
        if let preview = previewRequest() {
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
            case .fixture(let text, let listing):
                overlay.showFixtureListings(text, select: listing)
            case .search, .searchSelected, .searchFilters, .searchDefault, .searchCollapsed, .searchExpanded, .searchConditions:
                break
            }
            return
        }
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
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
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

    private func handleHotkey(_ action: HotkeyAction) {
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
        overlay.showCopyError("正在模擬 \(AppSettings.shared.gameCopyShortcut.rawValue)…")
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
            overlay.showParseResult(copy.text)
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

    private func registerHotkeys() {
        let bindings = AppSettings.shared.userHotkeyBindings
        let result = hotkeys.register(bindings)
        registeredBindings = result.registered
        settingsWindow.conflictMessages = result.conflicts
        if result.conflicts.isEmpty {
            AppLog.shared.write("hotkeys registered toggle=\(AppSettings.shared.toggleHotkey.displayName) copy=\(AppSettings.shared.copyHotkey.displayName) clickThrough=\(AppSettings.shared.clickThroughHotkey.displayName) search=\(AppSettings.shared.searchHotkey.displayName)")
        } else {
            AppLog.shared.write("hotkey conflicts: \(result.conflicts.joined(separator: " | "))")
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
        let state = settings.clickThrough ? "開" : "關"
        clickThroughMenuItem?.title = "切換滑鼠穿透（目前：\(state)，\(settings.clickThroughHotkey.displayName)）"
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
        settingsWindow.show()
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "ExileLens"
        let menu = NSMenu()
        menu.addItem(withTitle: "顯示覆蓋視窗", action: #selector(showOverlayFromMenu), keyEquivalent: "")
        menu.addItem(withTitle: "隱藏覆蓋視窗", action: #selector(hideOverlayFromMenu), keyEquivalent: "")
        menu.addItem(withTitle: "搜尋物品…", action: #selector(openSearchFromMenu), keyEquivalent: "f")
        let clickItem = NSMenuItem(title: "切換滑鼠穿透", action: #selector(toggleClickThroughFromMenu), keyEquivalent: "")
        menu.addItem(clickItem)
        clickThroughMenuItem = clickItem
        menu.addItem(withTitle: "設定…", action: #selector(openSettingsFromMenu), keyEquivalent: ",")
        menu.addItem(withTitle: "測試複製物品", action: #selector(copyFromMenu), keyEquivalent: "")
        menu.addItem(withTitle: "資料與網路檢查…", action: #selector(openNetworkCheckFromMenu), keyEquivalent: "")
        menu.addItem(withTitle: "解析剪貼簿物品", action: #selector(parseClipboardFromMenu), keyEquivalent: "")
        menu.addItem(withTitle: "登入交易市集…", action: #selector(openTradeLoginFromMenu), keyEquivalent: "")
        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: "要求輔助使用權限", action: #selector(requestPermissionFromMenu), keyEquivalent: "")
        menu.addItem(withTitle: "打開輔助使用設定", action: #selector(openAccessibilityFromMenu), keyEquivalent: "")
        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: "結束", action: #selector(quitFromMenu), keyEquivalent: "q")
        for menuItem in menu.items {
            menuItem.target = self
        }
        item.menu = menu
        statusItem = item
        updateClickThroughMenuItem()
    }

    private func buildMainMenu() -> NSMenu {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "關於 ExileLens", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(withTitle: "設定…", action: #selector(openSettingsFromMenu), keyEquivalent: ",")
        appMenu.items.last?.target = self
        appMenu.addItem(withTitle: "搜尋物品…", action: #selector(openSearchFromMenu), keyEquivalent: "f")
        appMenu.items.last?.target = self
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "結束 ExileLens", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem(title: "編輯", action: nil, keyEquivalent: "")
        let editMenu = NSMenu(title: "編輯")
        editMenu.addItem(withTitle: "剪下", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "拷貝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "貼上", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "全選", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        main.addItem(editItem)
        return main
    }

    @objc private func showOverlayFromMenu() {
        overlay.show(reason: "menu-show")
        registerEscapeHotkeyIfNeeded()
    }

    @objc private func hideOverlayFromMenu() {
        overlay.hide(reason: "menu-hide")
        unregisterEscapeHotkey()
    }

    @objc private func openSearchFromMenu() {
        searchWindow.show()
    }

    @objc private func toggleClickThroughFromMenu() { toggleClickThrough(reason: "menu") }
    @objc private func openSettingsFromMenu() { openSettings() }
    @objc private func copyFromMenu() { runCopyTest() }
    @objc private func openNetworkCheckFromMenu() { networkCheckWindow.showAndFocus() }
    @objc private func parseClipboardFromMenu() {
        let text = NSPasteboard.general.string(forType: .string) ?? ""
        overlay.show(reason: "parse-clipboard")
        registerEscapeHotkeyIfNeeded()
        overlay.showParseResult(text)
    }
    @objc private func openTradeLoginFromMenu() { tradeLoginWindow.showAndLoad() }
    @objc private func requestPermissionFromMenu() { requestPermission() }
    @objc private func openAccessibilityFromMenu() { AccessibilityPermission.openSystemSettings() }
    @objc private func quitFromMenu() { NSApp.terminate(nil) }

    private enum PreviewRequest {
        case empty
        case sample(String)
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
        if args.contains("--preview-fixture-listings") {
            let text = Phase3Verifier.loadSample("zh-real-rare-mace") ?? ""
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
