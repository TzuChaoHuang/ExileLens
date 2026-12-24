import AppKit
import Carbon

final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let permissionLabel = NSTextField(wrappingLabelWithString: "")
    private let conflictLabel = NSTextField(wrappingLabelWithString: "")
    private let opacitySlider = NSSlider(value: 0.94, minValue: 0.35, maxValue: 1.0, target: nil, action: nil)
    private let opacityValue = NSTextField(labelWithString: "94%")
    private let clickThroughCheckbox = NSButton(checkboxWithTitle: "滑鼠穿透（開啟後可用快速鍵或選單列關閉）", target: nil, action: nil)
    private let showOnLaunchCheckbox = NSButton(checkboxWithTitle: "啟動時顯示覆蓋視窗", target: nil, action: nil)
    private let copyShortcutPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let toggleHotkeyLabel = NSTextField(labelWithString: "")
    private let copyHotkeyLabel = NSTextField(labelWithString: "")
    private let clickThroughHotkeyLabel = NSTextField(labelWithString: "")
    private let searchHotkeyLabel = NSTextField(labelWithString: "")

    private var recordingAction: HotkeyAction?
    private var recordMonitor: Any?

    var onHotkeysChanged: (() -> Void)?
    var onRequestPermission: (() -> Void)?
    var onOpenAccessibilitySettings: (() -> Void)?
    var conflictMessages: [String] = [] {
        didSet { refreshConflictLabel() }
    }

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 660),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "ExileLens 設定"
        window.isReleasedWhenClosed = false
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        super.init(window: window)
        window.delegate = self
        window.contentView = buildContent()
        window.center()
        reloadFromSettings()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func refreshFromSettings() {
        reloadFromSettings()
    }

    func show() {
        reloadFromSettings()
        refreshPermission()
        window?.level = .statusBar
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
    }

    func refreshPermission() {
        if AccessibilityPermission.isTrusted {
            permissionLabel.stringValue = "輔助使用：已授權"
            permissionLabel.textColor = .systemGreen
        } else {
            permissionLabel.stringValue = "輔助使用：尚未授權。請按下方按鈕授權，必要時重新開啟 App。"
            permissionLabel.textColor = .systemOrange
        }
    }

    func windowWillClose(_ notification: Notification) {
        stopRecording()
    }

    private func buildContent() -> NSView {
        let root = NSView()
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 16, left: 18, bottom: 16, right: 18)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let title = NSTextField(labelWithString: "設定")
        title.font = NSFont.boldSystemFont(ofSize: 18)

        permissionLabel.font = NSFont.systemFont(ofSize: 13, weight: .medium)
        conflictLabel.font = NSFont.systemFont(ofSize: 12)
        conflictLabel.textColor = .systemRed
        conflictLabel.maximumNumberOfLines = 0

        opacitySlider.target = self
        opacitySlider.action = #selector(opacityChanged)
        clickThroughCheckbox.target = self
        clickThroughCheckbox.action = #selector(clickThroughChanged)
        showOnLaunchCheckbox.target = self
        showOnLaunchCheckbox.action = #selector(showOnLaunchChanged)

        copyShortcutPopup.addItems(withTitles: GameCopyShortcut.allCases.map(\.rawValue))
        copyShortcutPopup.target = self
        copyShortcutPopup.action = #selector(copyShortcutChanged)

        let opacityRow = NSStackView(views: [
            NSTextField(labelWithString: "覆蓋視窗透明度"),
            opacitySlider,
            opacityValue
        ])
        opacityRow.spacing = 8
        opacitySlider.widthAnchor.constraint(equalToConstant: 220).isActive = true

        let copyRow = NSStackView(views: [
            NSTextField(labelWithString: "遊戲複製鍵"),
            copyShortcutPopup
        ])
        copyRow.spacing = 8

        let permissionButtons = NSStackView(views: [
            makeButton("要求輔助使用權限", action: #selector(requestPermission)),
            makeButton("打開系統設定", action: #selector(openAccessibilitySettings)),
            makeButton("重新檢查權限", action: #selector(refreshPermissionClicked))
        ])
        permissionButtons.spacing = 8

        let toggleRow = hotkeyRow(title: HotkeyAction.toggleOverlay.title, valueLabel: toggleHotkeyLabel, action: #selector(recordToggleHotkey))
        let copyHotkeyRow = hotkeyRow(title: HotkeyAction.copyItem.title, valueLabel: copyHotkeyLabel, action: #selector(recordCopyHotkey))
        let clickThroughHotkeyRow = hotkeyRow(title: HotkeyAction.toggleClickThrough.title, valueLabel: clickThroughHotkeyLabel, action: #selector(recordClickThroughHotkey))
        let searchHotkeyRow = hotkeyRow(title: HotkeyAction.openSearch.title, valueLabel: searchHotkeyLabel, action: #selector(recordSearchHotkey))

        let resetButton = makeButton("還原預設快速鍵", action: #selector(resetHotkeys))
        let hint = NSTextField(wrappingLabelWithString: "按「更改」後再按下新的組合鍵。Esc 取消錄製。若快速鍵被占用或互相重複，這裡會顯示衝突。設定會在結束 App 後保留。")
        hint.font = NSFont.systemFont(ofSize: 11)
        hint.textColor = .secondaryLabelColor

        let rows: [NSView] = [
            title, permissionLabel, permissionButtons,
            opacityRow, clickThroughCheckbox, showOnLaunchCheckbox, copyRow,
            toggleRow, copyHotkeyRow, clickThroughHotkeyRow, searchHotkeyRow, resetButton, conflictLabel, hint
        ]
        for view in rows {
            stack.addArrangedSubview(view)
        }

        root.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            stack.topAnchor.constraint(equalTo: root.topAnchor),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: root.bottomAnchor)
        ])
        for view in [permissionLabel, conflictLabel, hint] {
            view.translatesAutoresizingMaskIntoConstraints = false
            view.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -36).isActive = true
        }
        return root
    }

    private func hotkeyRow(title: String, valueLabel: NSTextField, action: Selector) -> NSStackView {
        valueLabel.font = NSFont.monospacedSystemFont(ofSize: 13, weight: .medium)
        let row = NSStackView(views: [
            NSTextField(labelWithString: title),
            valueLabel,
            makeButton("更改", action: action)
        ])
        row.spacing = 8
        return row
    }

    private func makeButton(_ title: String, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.bezelStyle = .rounded
        return button
    }

    private func reloadFromSettings() {
        let settings = AppSettings.shared
        opacitySlider.doubleValue = settings.overlayOpacity
        opacityValue.stringValue = "\(Int(settings.overlayOpacity * 100))%"
        clickThroughCheckbox.state = settings.clickThrough ? .on : .off
        showOnLaunchCheckbox.state = settings.showOverlayOnLaunch ? .on : .off
        copyShortcutPopup.selectItem(withTitle: settings.gameCopyShortcut.rawValue)
        toggleHotkeyLabel.stringValue = settings.toggleHotkey.displayName
        copyHotkeyLabel.stringValue = settings.copyHotkey.displayName
        clickThroughHotkeyLabel.stringValue = settings.clickThroughHotkey.displayName
        searchHotkeyLabel.stringValue = settings.searchHotkey.displayName
        refreshConflictLabel()
    }

    private func refreshConflictLabel() {
        conflictLabel.stringValue = conflictMessages.joined(separator: "\n")
    }

    private func startRecording(_ action: HotkeyAction) {
        stopRecording()
        recordingAction = action
        label(for: action)?.stringValue = "請按下新快速鍵…"
        recordMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleRecordedEvent(event)
            return nil
        }
    }

    private func handleRecordedEvent(_ event: NSEvent) {
        guard let action = recordingAction else { return }
        if event.keyCode == UInt16(kVK_Escape) {
            stopRecording()
            reloadFromSettings()
            return
        }
        guard let chord = HotkeyChord.from(event: event) else {
            conflictMessages = ["請使用修飾鍵組合，或單獨的 F1–F12。"]
            return
        }

        let settings = AppSettings.shared
        if let other = settings.conflictingAction(for: chord, excluding: action) {
            conflictMessages = ["這個快速鍵已用於「\(other.title)」。"]
            stopRecording()
            reloadFromSettings()
            return
        }
        settings.setHotkey(chord, for: action)
        stopRecording()
        reloadFromSettings()
        onHotkeysChanged?()
    }

    private func label(for action: HotkeyAction) -> NSTextField? {
        switch action {
        case .toggleOverlay: return toggleHotkeyLabel
        case .copyItem: return copyHotkeyLabel
        case .toggleClickThrough: return clickThroughHotkeyLabel
        case .openSearch: return searchHotkeyLabel
        case .hideOverlay: return nil
        }
    }

    private func stopRecording() {
        if let recordMonitor {
            NSEvent.removeMonitor(recordMonitor)
        }
        recordMonitor = nil
        recordingAction = nil
    }

    @objc private func opacityChanged() {
        AppSettings.shared.overlayOpacity = opacitySlider.doubleValue
        opacityValue.stringValue = "\(Int(AppSettings.shared.overlayOpacity * 100))%"
    }

    @objc private func clickThroughChanged() {
        AppSettings.shared.clickThrough = clickThroughCheckbox.state == .on
    }

    @objc private func showOnLaunchChanged() {
        AppSettings.shared.showOverlayOnLaunch = showOnLaunchCheckbox.state == .on
    }

    @objc private func copyShortcutChanged() {
        if let title = copyShortcutPopup.titleOfSelectedItem, let value = GameCopyShortcut(rawValue: title) {
            AppSettings.shared.gameCopyShortcut = value
        }
    }

    @objc private func recordToggleHotkey() { startRecording(.toggleOverlay) }
    @objc private func recordCopyHotkey() { startRecording(.copyItem) }
    @objc private func recordClickThroughHotkey() { startRecording(.toggleClickThrough) }
    @objc private func recordSearchHotkey() { startRecording(.openSearch) }

    @objc private func resetHotkeys() {
        AppSettings.shared.resetHotkeys()
        reloadFromSettings()
        onHotkeysChanged?()
    }

    @objc private func requestPermission() { onRequestPermission?() }
    @objc private func openAccessibilitySettings() { onOpenAccessibilitySettings?() }
    @objc private func refreshPermissionClicked() { refreshPermission() }
}
