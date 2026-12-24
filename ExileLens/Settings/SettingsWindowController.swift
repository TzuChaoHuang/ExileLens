import AppKit
import Carbon

final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let permissionLabel = NSTextField(wrappingLabelWithString: "")
    private let conflictLabel = NSTextField(wrappingLabelWithString: "")
    private let opacitySlider = NSSlider(value: 0.94, minValue: 0.35, maxValue: 1.0, target: nil, action: nil)
    private let opacityValue = NSTextField(labelWithString: "94%")
    private let clickThroughCheckbox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let showOnLaunchCheckbox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let copyShortcutPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let languagePopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let toggleHotkeyLabel = NSTextField(labelWithString: "")
    private let copyHotkeyLabel = NSTextField(labelWithString: "")
    private let clickThroughHotkeyLabel = NSTextField(labelWithString: "")
    private let searchHotkeyLabel = NSTextField(labelWithString: "")
    private let headingLabel = NSTextField(labelWithString: "")
    private let opacityTitle = NSTextField(labelWithString: "")
    private let copyShortcutTitle = NSTextField(labelWithString: "")
    private let languageTitle = NSTextField(labelWithString: "")
    private let hintLabel = NSTextField(wrappingLabelWithString: "")
    private var permissionButtons: [NSButton] = []
    private var changeButtons: [NSButton] = []
    private var resetButton: NSButton?
    private var hotkeyTitleLabels: [NSTextField] = []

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
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 720),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = UIStrings.text(.settingsTitle)
        window.isReleasedWhenClosed = false
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        super.init(window: window)
        window.delegate = self
        window.contentView = buildContent()
        window.center()
        refreshLanguage()
        reloadFromSettings()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func refreshFromSettings() {
        reloadFromSettings()
    }

    func show() {
        refreshLanguage()
        reloadFromSettings()
        refreshPermission()
        window?.level = .statusBar
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
    }

    func refreshLanguage() {
        window?.title = UIStrings.text(.settingsTitle)
        headingLabel.stringValue = UIStrings.text(.settingsHeading)
        headingLabel.font = NSFont.boldSystemFont(ofSize: 18)
        clickThroughCheckbox.title = UIStrings.text(.clickThroughSetting)
        showOnLaunchCheckbox.title = UIStrings.text(.showOverlayOnLaunch)
        opacityTitle.stringValue = UIStrings.text(.overlayOpacity)
        copyShortcutTitle.stringValue = UIStrings.text(.gameCopyShortcut)
        languageTitle.stringValue = UIStrings.text(.interfaceLanguage)
        hintLabel.stringValue = UIStrings.text(.settingsHint)
        let permissionTitles = [
            UIStrings.text(.requestAccessibility),
            UIStrings.text(.openSystemSettings),
            UIStrings.text(.recheckPermission),
        ]
        for (button, title) in zip(permissionButtons, permissionTitles) {
            button.title = title
        }
        for button in changeButtons {
            button.title = UIStrings.text(.changeHotkey)
        }
        resetButton?.title = UIStrings.text(.resetHotkeys)
        let hotkeyTitles = [
            HotkeyAction.toggleOverlay.title,
            HotkeyAction.copyItem.title,
            HotkeyAction.toggleClickThrough.title,
            HotkeyAction.openSearch.title,
        ]
        for (label, title) in zip(hotkeyTitleLabels, hotkeyTitles) {
            label.stringValue = title
        }
        rebuildLanguagePopup()
        refreshPermission()
    }

    func refreshPermission() {
        if AccessibilityPermission.isTrusted {
            permissionLabel.stringValue = UIStrings.text(.permissionGranted)
            permissionLabel.textColor = .systemGreen
        } else {
            permissionLabel.stringValue = UIStrings.text(.permissionMissing)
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
        languagePopup.target = self
        languagePopup.action = #selector(languageChanged)

        let opacityRow = NSStackView(views: [opacityTitle, opacitySlider, opacityValue])
        opacityRow.spacing = 8
        opacitySlider.widthAnchor.constraint(equalToConstant: 220).isActive = true

        let copyRow = NSStackView(views: [copyShortcutTitle, copyShortcutPopup])
        copyRow.spacing = 8
        let languageRow = NSStackView(views: [languageTitle, languagePopup])
        languageRow.spacing = 8

        permissionButtons = [
            makeButton("", action: #selector(requestPermission)),
            makeButton("", action: #selector(openAccessibilitySettings)),
            makeButton("", action: #selector(refreshPermissionClicked)),
        ]
        let permissionRow = NSStackView(views: permissionButtons)
        permissionRow.spacing = 8

        let toggleRow = hotkeyRow(valueLabel: toggleHotkeyLabel, action: #selector(recordToggleHotkey))
        let copyHotkeyRow = hotkeyRow(valueLabel: copyHotkeyLabel, action: #selector(recordCopyHotkey))
        let clickThroughHotkeyRow = hotkeyRow(valueLabel: clickThroughHotkeyLabel, action: #selector(recordClickThroughHotkey))
        let searchHotkeyRow = hotkeyRow(valueLabel: searchHotkeyLabel, action: #selector(recordSearchHotkey))

        let reset = makeButton("", action: #selector(resetHotkeys))
        resetButton = reset
        hintLabel.font = NSFont.systemFont(ofSize: 11)
        hintLabel.textColor = .secondaryLabelColor

        let rows: [NSView] = [
            headingLabel, permissionLabel, permissionRow,
            languageRow, opacityRow, clickThroughCheckbox, showOnLaunchCheckbox, copyRow,
            toggleRow, copyHotkeyRow, clickThroughHotkeyRow, searchHotkeyRow, reset, conflictLabel, hintLabel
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
        for view in [permissionLabel, conflictLabel, hintLabel] {
            view.translatesAutoresizingMaskIntoConstraints = false
            view.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -36).isActive = true
        }
        return root
    }

    private func hotkeyRow(valueLabel: NSTextField, action: Selector) -> NSStackView {
        valueLabel.font = NSFont.monospacedSystemFont(ofSize: 13, weight: .medium)
        let title = NSTextField(labelWithString: "")
        hotkeyTitleLabels.append(title)
        let change = makeButton("", action: action)
        changeButtons.append(change)
        let row = NSStackView(views: [title, valueLabel, change])
        row.spacing = 8
        return row
    }

    private func makeButton(_ title: String, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.bezelStyle = .rounded
        return button
    }

    private func rebuildLanguagePopup() {
        let selected = DisplayLanguage.current
        languagePopup.removeAllItems()
        for language in DisplayLanguage.allCases {
            languagePopup.addItem(withTitle: language.menuTitle)
            languagePopup.lastItem?.representedObject = language.rawValue
        }
        if let index = languagePopup.itemArray.firstIndex(where: { ($0.representedObject as? String) == selected.rawValue }) {
            languagePopup.selectItem(at: index)
        }
    }

    private func reloadFromSettings() {
        let settings = AppSettings.shared
        opacitySlider.doubleValue = settings.overlayOpacity
        opacityValue.stringValue = "\(Int(settings.overlayOpacity * 100))%"
        clickThroughCheckbox.state = settings.clickThrough ? .on : .off
        showOnLaunchCheckbox.state = settings.showOverlayOnLaunch ? .on : .off
        copyShortcutPopup.selectItem(withTitle: settings.gameCopyShortcut.rawValue)
        rebuildLanguagePopup()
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
        label(for: action)?.stringValue = UIStrings.text(.hotkeyRecording)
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
            conflictMessages = [UIStrings.text(.hotkeyNeedModifier)]
            return
        }

        let settings = AppSettings.shared
        if let other = settings.conflictingAction(for: chord, excluding: action) {
            conflictMessages = [UIStrings.format(.hotkeyConflict, other.title)]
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

    @objc private func languageChanged() {
        guard let raw = languagePopup.selectedItem?.representedObject as? String,
              let language = DisplayLanguage(rawValue: raw) else { return }
        DisplayLanguage.choose(language)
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
