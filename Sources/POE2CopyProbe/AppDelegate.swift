import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let panelController = OverlayPanelController()
    private let hotkeys = HotkeyManager()
    private let store = CaptureStore()
    private let frontmost = FrontmostTracker()
    private var permissionTimer: Timer?
    private var frontmostTimer: Timer?
    private var statusItem: NSStatusItem?
    private var busy = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = buildMenu()
        setupStatusItem()
        wirePanel()
        frontmost.start()

        store.appendLog("launch pid=\(ProcessInfo.processInfo.processIdentifier) trusted=\(AccessibilityPermission.isTrusted)")
        panelController.updateSavePath(store.displayPath)
        log("存檔資料夾：\(store.displayPath)")
        log("啟動前前景：\(FrontmostApp.launchSnapshot.summary)")
        refreshPermissionUI()
        refreshFrontmostUI()

        do {
            try hotkeys.registerDefaults()
            log("已註冊快速鍵：⌃⌥P / ⌃⌥1 / ⌃⌥2 / ⌃⌥3")
        } catch {
            log("快速鍵註冊失敗：\(error.localizedDescription)")
            panelController.showStatus("快速鍵註冊失敗：\(error.localizedDescription)")
        }

        if !AccessibilityPermission.isTrusted {
            AccessibilityPermission.requestTrustPrompt()
        }

        panelController.show()
        startTimers()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        panelController.show()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        permissionTimer?.invalidate()
        frontmostTimer?.invalidate()
        hotkeys.unregisterAll()
        frontmost.stop()
        store.appendLog("quit")
    }

    private func wirePanel() {
        panelController.onRequestPermission = { [weak self] in
            AccessibilityPermission.requestTrustPrompt()
            self?.refreshPermissionUI()
            self?.log("已跳出輔助使用授權提示")
        }
        panelController.onOpenSettings = { [weak self] in
            AccessibilityPermission.openSystemSettings()
            self?.log("已打開系統設定的輔助使用頁面")
        }
        panelController.onRefreshPermission = { [weak self] in
            self?.refreshPermissionUI()
        }
        panelController.onSendCommandC = { [weak self] in
            self?.runSimulatedCopy(.commandC)
        }
        panelController.onSendControlC = { [weak self] in
            self?.runSimulatedCopy(.controlC)
        }
        panelController.onReadClipboard = { [weak self] in
            self?.readClipboardNow(source: "manual-read", shortcut: "none", fileToken: "clipboard")
        }
        panelController.onRevealFolder = { [weak self] in
            guard let self else { return }
            NSWorkspace.shared.open(self.store.capturesDirectory)
        }

        hotkeys.onHotkey = { [weak self] hotkey in
            guard let self else { return }
            switch hotkey {
            case .togglePanel:
                self.panelController.toggle()
                self.store.appendLog("hotkey toggle panel visible=\(self.panelController.isVisible)")
            case .sendCommandC:
                self.panelController.show()
                self.runSimulatedCopy(.commandC)
            case .sendControlC:
                self.panelController.show()
                self.runSimulatedCopy(.controlC)
            case .readClipboard:
                self.panelController.show()
                self.readClipboardNow(source: "hotkey-read", shortcut: "none", fileToken: "clipboard")
            }
        }
    }

    private func startTimers() {
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.refreshPermissionUI()
        }
        frontmostTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            self?.refreshFrontmostUI()
        }
    }

    private func refreshPermissionUI() {
        panelController.updatePermission(trusted: AccessibilityPermission.isTrusted)
    }

    private func refreshFrontmostUI() {
        let current = frontmost.refresh()
        panelController.updateFrontmost(current, lastForeign: frontmost.lastForeign)
    }

    private func runSimulatedCopy(_ shortcut: CopyShortcut) {
        guard !busy else {
            panelController.showStatus("上一次複製還在進行，請稍候。")
            return
        }
        busy = true

        let live = frontmost.refresh()
        let target = frontmost.snapshotForCopy()
        let modifiers = KeystrokeSender.currentModifiers()
        let before = ClipboardCapture.current()

        panelController.showStatus("正在送出 \(shortcut.rawValue) 到前景 App…")
        log("simulate \(shortcut.rawValue) target=\(target.summary) live=\(live.summary) mods=\(modifiers)")
        store.appendLog("simulate \(shortcut.rawValue) target=\(target.bundleIdentifier) live=\(live.bundleIdentifier) mods=\(modifiers) changeCount=\(before.changeCount)")

        if !AccessibilityPermission.isTrusted {
            busy = false
            refreshPermissionUI()
            panelController.showStatus("尚未取得輔助使用權限，無法送出模擬按鍵。請先授權，必要時重新開啟本 App。")
            log("simulate aborted: accessibility not trusted")
            return
        }

        let seeded = ClipboardCapture.seedSentinel()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                try KeystrokeSender.sendCopy(shortcut)
            } catch {
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.busy = false
                    self.panelController.showStatus(error.localizedDescription)
                    self.log("simulate failed: \(error.localizedDescription)")
                }
                return
            }

            DispatchQueue.main.async {
                self?.waitForSimulatedCopy(
                    shortcut: shortcut,
                    target: target,
                    live: live,
                    modifiers: modifiers,
                    before: before,
                    seeded: seeded
                )
            }
        }
    }

    private func waitForSimulatedCopy(
        shortcut: CopyShortcut,
        target: FrontmostAppInfo,
        live: FrontmostAppInfo,
        modifiers: ModifierSnapshot,
        before: ClipboardRead,
        seeded: (sentinel: String, changeCount: Int)
    ) {
        ClipboardCapture.waitForChange(after: seeded.changeCount, timeout: 1.0) { [weak self] snapshot, changed in
            guard let self else { return }
            self.busy = false

            var text = snapshot.text
            var notes = ""
            var clipboardChanged = changed

            if !changed || text == seeded.sentinel {
                clipboardChanged = false
                notes = "逾時：剪貼簿沒有出現新的複製內容。可能是快捷鍵不對、遊戲不在前景，或模擬按鍵沒送到遊戲。"
                if before.text != seeded.sentinel && !before.text.isEmpty {
                    text = before.text
                    notes += " 畫面改顯示複製前的剪貼簿內容，方便對照。"
                } else {
                    text = ""
                }
            }

            self.panelController.showClipboard(text)
            let record = CaptureRecord(
                timestamp: Date(),
                source: "simulated",
                shortcut: shortcut.rawValue,
                fileToken: shortcut.fileToken + (clipboardChanged ? "" : "-timeout"),
                frontmost: target,
                liveFrontmost: live,
                clipboardChanged: clipboardChanged,
                changeCountBefore: before.changeCount,
                changeCountAfter: snapshot.changeCount,
                accessibilityTrusted: AccessibilityPermission.isTrusted,
                modifiersBefore: modifiers.description,
                notes: notes,
                text: text
            )
            self.persist(record, successMessage: clipboardChanged
                ? "\(shortcut.rawValue) 已複製到剪貼簿，並存檔。"
                : "\(shortcut.rawValue) 沒有偵測到新的剪貼簿內容。")
        }
    }

    private func readClipboardNow(source: String, shortcut: String, fileToken: String) {
        let live = frontmost.refresh()
        let target = frontmost.snapshotForCopy()
        let snapshot = ClipboardCapture.current()
        panelController.showClipboard(snapshot.text)
        let record = CaptureRecord(
            timestamp: Date(),
            source: source,
            shortcut: shortcut,
            fileToken: fileToken,
            frontmost: target,
            liveFrontmost: live,
            clipboardChanged: false,
            changeCountBefore: snapshot.changeCount,
            changeCountAfter: snapshot.changeCount,
            accessibilityTrusted: AccessibilityPermission.isTrusted,
            modifiersBefore: KeystrokeSender.currentModifiers().description,
            notes: "手動讀取目前剪貼簿，沒有送出按鍵。",
            text: snapshot.text
        )
        persist(record, successMessage: "已讀取目前剪貼簿並存檔。")
    }

    private func persist(_ record: CaptureRecord, successMessage: String) {
        do {
            let url = try store.save(record)
            panelController.showLastFile(url.path)
            panelController.showStatus(successMessage)
            panelController.appendLog("saved \(url.lastPathComponent) app=\(record.frontmost.name) bundle=\(record.frontmost.bundleIdentifier) chars=\(record.text.count)")
        } catch {
            panelController.showStatus("存檔失敗：\(error.localizedDescription)")
            log("save failed: \(error.localizedDescription)")
        }
    }

    private func log(_ line: String) {
        panelController.appendLog(line)
        store.appendLog(line)
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "POE2"
        let menu = NSMenu()
        menu.addItem(withTitle: "顯示 / 隱藏面板", action: #selector(togglePanelFromMenu), keyEquivalent: "")
        menu.addItem(withTitle: "模擬 Cmd+C", action: #selector(sendCommandCFromMenu), keyEquivalent: "")
        menu.addItem(withTitle: "模擬 Ctrl+C", action: #selector(sendControlCFromMenu), keyEquivalent: "")
        menu.addItem(withTitle: "讀取目前剪貼簿", action: #selector(readClipboardFromMenu), keyEquivalent: "")
        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: "結束", action: #selector(quitFromMenu), keyEquivalent: "q")
        for menuItem in menu.items {
            menuItem.target = self
        }
        item.menu = menu
        statusItem = item
    }

    private func buildMenu() -> NSMenu {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "關於 POE2 Copy Probe", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "結束 POE2 Copy Probe", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)
        return main
    }

    @objc private func togglePanelFromMenu() { panelController.toggle() }
    @objc private func sendCommandCFromMenu() {
        panelController.show()
        runSimulatedCopy(.commandC)
    }
    @objc private func sendControlCFromMenu() {
        panelController.show()
        runSimulatedCopy(.controlC)
    }
    @objc private func readClipboardFromMenu() {
        panelController.show()
        readClipboardNow(source: "menu-read", shortcut: "none", fileToken: "clipboard")
    }
    @objc private func quitFromMenu() { NSApp.terminate(nil) }
}
