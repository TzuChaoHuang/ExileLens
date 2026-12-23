import AppKit

final class OverlayPanelController: NSObject, NSWindowDelegate {
    let panel: NSPanel

    private let permissionLabel = NSTextField(wrappingLabelWithString: "")
    private let statusLabel = NSTextField(wrappingLabelWithString: "階段 1：用快速鍵顯示或隱藏這個覆蓋視窗。Esc 可關閉。")
    private let settingsLabel = NSTextField(wrappingLabelWithString: "")
    private let copyLabel = NSTextField(wrappingLabelWithString: "尚未測試複製。")
    private let copyView = NSTextView()

    var onOpenSettings: (() -> Void)?
    var onRequestPermission: (() -> Void)?
    var onTestCopy: (() -> Void)?
    var onHide: (() -> Void)?
    var onShow: (() -> Void)?
    var onFrameChanged: ((NSRect) -> Void)?

    override init() {
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 520),
            styleMask: [.titled, .closable, .resizable, .utilityWindow, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        super.init()
        configurePanel()
        panel.contentView = buildContent()
        if let frame = AppSettings.shared.overlayFrame {
            panel.setFrame(frame, display: false)
        } else {
            panel.center()
        }
        apply(settings: AppSettings.shared)
    }

    var isVisible: Bool { panel.isVisible }

    func show(reason: String) {
        panel.orderFrontRegardless()
        AppLog.shared.write("overlay show reason=\(reason) visible=\(panel.isVisible)")
        onShow?()
    }

    func hide(reason: String) {
        persistFrame()
        panel.orderOut(nil)
        AppLog.shared.write("overlay hide reason=\(reason) visible=\(panel.isVisible)")
    }

    func toggle(reason: String) {
        if panel.isVisible {
            hide(reason: reason)
        } else {
            show(reason: reason)
        }
    }

    func apply(settings: AppSettings) {
        panel.alphaValue = CGFloat(settings.overlayOpacity)
        panel.ignoresMouseEvents = settings.clickThrough
        settingsLabel.stringValue = "透明度 \(Int(settings.overlayOpacity * 100))%　滑鼠穿透：\(settings.clickThrough ? "開" : "關")　複製鍵：\(settings.gameCopyShortcut.rawValue)"
    }

    func updatePermission(trusted: Bool) {
        if trusted {
            permissionLabel.stringValue = "輔助使用：已授權"
            permissionLabel.textColor = .systemGreen
        } else {
            permissionLabel.stringValue = "輔助使用：尚未授權。模擬複製需要這項權限。"
            permissionLabel.textColor = .systemOrange
        }
    }

    func updateHotkeys(toggle: HotkeyChord, copy: HotkeyChord, clickThrough: HotkeyChord) {
        statusLabel.stringValue = "快速鍵 \(toggle.displayName) 顯示或隱藏。Esc 關閉。\(copy.displayName) 測試複製。\(clickThrough.displayName) 切換滑鼠穿透。這些動作都不會自行打開已隱藏的覆蓋視窗。"
    }

    func showCopyResult(_ result: ItemCopyResult) {
        if result.changed {
            copyLabel.stringValue = "複製成功，來自 \(result.target.summary)。剪貼簿已還原。"
            copyView.string = result.text
        } else {
            copyLabel.stringValue = result.notes.isEmpty ? "沒有複製到新內容。剪貼簿已還原。" : result.notes + " 剪貼簿已還原。"
            copyView.string = result.text.isEmpty ? "（沒有新的物品文字）" : result.text
        }
    }

    func showParseResult(_ text: String) {
        switch ItemParser.parseClipboard(text) {
        case .success(let item):
            copyLabel.stringValue = "已解析物品。"
            copyView.string = item.displayText() + "\n\n" + text
        case .failure(let error):
            let message: String
            switch error {
            case .message(let detail): message = detail
            }
            copyLabel.stringValue = "解析失敗：\(message)"
            copyView.string = text.isEmpty ? "（剪貼簿沒有物品文字）" : text
        }
    }

    func showCopyError(_ message: String) {
        copyLabel.stringValue = message
    }

    func persistFrame() {
        AppSettings.shared.overlayFrame = panel.frame
        onFrameChanged?(panel.frame)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        hide(reason: "close-button")
        onHide?()
        return false
    }

    func windowDidMove(_ notification: Notification) {
        persistFrame()
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        persistFrame()
    }

    private func configurePanel() {
        panel.title = "ExileLens"
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.delegate = self
        panel.minSize = NSSize(width: 400, height: 420)
        panel.isMovableByWindowBackground = true
        panel.isMovable = true
    }

    private func buildContent() -> NSView {
        let root = NSView()
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 12, left: 14, bottom: 12, right: 14)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let title = NSTextField(labelWithString: "ExileLens")
        title.font = NSFont.boldSystemFont(ofSize: 16)

        let subtitle = NSTextField(wrappingLabelWithString: "這是系統層骨架：覆蓋視窗、快速鍵、設定保存、輔助使用引導，以及模擬複製與剪貼簿還原。")
        subtitle.font = NSFont.systemFont(ofSize: 12)
        subtitle.textColor = .secondaryLabelColor

        permissionLabel.font = NSFont.systemFont(ofSize: 13, weight: .medium)
        statusLabel.font = NSFont.systemFont(ofSize: 12)
        settingsLabel.font = NSFont.systemFont(ofSize: 12)
        settingsLabel.textColor = .secondaryLabelColor
        copyLabel.font = NSFont.systemFont(ofSize: 12)

        configureTextView(copyView)
        copyView.string = "（尚未測試複製）"
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        scroll.documentView = copyView
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.heightAnchor.constraint(equalToConstant: 180).isActive = true

        let buttons = NSStackView(views: [
            makeButton("設定…", action: #selector(openSettings)),
            makeButton("要求輔助使用權限", action: #selector(requestPermission)),
            makeButton("測試複製", action: #selector(testCopy))
        ])
        buttons.spacing = 8

        let hint = NSTextField(wrappingLabelWithString: "拖曳標題列或空白處可移動視窗。透明度在設定中調整。滑鼠穿透可用快速鍵或選單列切換。")
        hint.font = NSFont.systemFont(ofSize: 11)
        hint.textColor = .secondaryLabelColor

        let rows: [NSView] = [title, subtitle, permissionLabel, statusLabel, settingsLabel, buttons, hint, copyLabel, scroll]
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
        for view in rows where !(view is NSStackView) {
            view.translatesAutoresizingMaskIntoConstraints = false
            view.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -28).isActive = true
        }
        return root
    }

    private func makeButton(_ title: String, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.bezelStyle = .rounded
        return button
    }

    private func configureTextView(_ textView: NSTextView) {
        textView.isEditable = false
        textView.isSelectable = true
        textView.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainerInset = NSSize(width: 4, height: 6)
    }

    @objc private func openSettings() { onOpenSettings?() }
    @objc private func requestPermission() { onRequestPermission?() }
    @objc private func testCopy() { onTestCopy?() }
}
