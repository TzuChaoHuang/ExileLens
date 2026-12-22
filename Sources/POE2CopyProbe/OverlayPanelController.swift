import AppKit

final class OverlayPanelController: NSObject, NSWindowDelegate {
    let panel: NSPanel

    private let permissionLabel = NSTextField(wrappingLabelWithString: "")
    private let frontmostLabel = NSTextField(wrappingLabelWithString: "")
    private let statusLabel = NSTextField(wrappingLabelWithString: "就緒。把滑鼠移到遊戲物品上後，用按鈕或快速鍵測試複製。")
    private let pathLabel = NSTextField(wrappingLabelWithString: "")
    private let lastFileLabel = NSTextField(wrappingLabelWithString: "尚未存檔")
    private let clipboardView: NSTextView
    private let logView: NSTextView
    private let clipboardScroll: NSScrollView
    private let logScroll: NSScrollView

    var onRequestPermission: (() -> Void)?
    var onOpenSettings: (() -> Void)?
    var onSendCommandC: (() -> Void)?
    var onSendControlC: (() -> Void)?
    var onReadClipboard: (() -> Void)?
    var onRevealFolder: (() -> Void)?
    var onRefreshPermission: (() -> Void)?

    override init() {
        let clipboard = Self.makeTextView()
        let log = Self.makeTextView()
        clipboardView = clipboard
        logView = log
        clipboardScroll = Self.wrap(clipboard, height: 150)
        logScroll = Self.wrap(log, height: 88)

        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 580, height: 700),
            styleMask: [.titled, .closable, .resizable, .utilityWindow, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        super.init()
        configurePanel()
        panel.contentView = buildContent()
        panel.center()
        clipboardView.string = "（尚未擷取）"
        logView.string = ""
    }

    var isVisible: Bool {
        panel.isVisible
    }

    func show() {
        panel.orderFrontRegardless()
    }

    func hide() {
        panel.orderOut(nil)
    }

    func toggle() {
        if panel.isVisible {
            hide()
        } else {
            show()
        }
    }

    func updatePermission(trusted: Bool) {
        if trusted {
            permissionLabel.stringValue = "輔助使用：已授權（可送出模擬按鍵）"
            permissionLabel.textColor = NSColor.systemGreen
        } else {
            permissionLabel.stringValue = "輔助使用：尚未授權（模擬 Cmd+C / Ctrl+C 會失敗）"
            permissionLabel.textColor = NSColor.systemOrange
        }
    }

    func updateFrontmost(_ info: FrontmostAppInfo, lastForeign: FrontmostAppInfo) {
        var lines = ["目前前景：\(info.summary)"]
        if info.isSelf {
            lines.append("上次其他 App：\(lastForeign.summary)")
        }
        frontmostLabel.stringValue = lines.joined(separator: "\n")
    }

    func updateSavePath(_ path: String) {
        pathLabel.stringValue = "存檔位置：\(path)"
    }

    func showStatus(_ text: String) {
        statusLabel.stringValue = text
    }

    func showClipboard(_ text: String) {
        clipboardView.string = text.isEmpty ? "（剪貼簿沒有文字）" : text
        clipboardView.scrollRangeToVisible(NSRange(location: 0, length: 0))
    }

    func showLastFile(_ path: String) {
        lastFileLabel.stringValue = "最近存檔：\(path)"
    }

    func appendLog(_ line: String) {
        let existing = logView.string
        logView.string = existing.isEmpty ? line : existing + "\n" + line
        let end = (logView.string as NSString).length
        logView.scrollRangeToVisible(NSRange(location: end, length: 0))
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        hide()
        return false
    }

    private func configurePanel() {
        panel.title = "POE2 Copy Probe"
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.delegate = self
        panel.minSize = NSSize(width: 520, height: 640)
        panel.isMovableByWindowBackground = true
    }

    private func buildContent() -> NSView {
        let root = NSView()

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.edgeInsets = NSEdgeInsets(top: 12, left: 14, bottom: 12, right: 14)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let title = makeLabel("POE2 複製測試（階段 0）", size: 16, bold: true)
        let subtitle = makeWrapping(
            "只送出模擬按鍵並讀取剪貼簿。不讀遊戲記憶體、不掛鉤。用來確認 Mac 版遊戲複製物品是 Cmd+C 還是 Ctrl+C，並把複製文字存下來。",
            size: 12,
            color: .secondaryLabelColor
        )

        permissionLabel.font = NSFont.systemFont(ofSize: 13, weight: .medium)
        permissionLabel.maximumNumberOfLines = 2
        frontmostLabel.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        frontmostLabel.maximumNumberOfLines = 3
        statusLabel.font = NSFont.systemFont(ofSize: 12)
        statusLabel.maximumNumberOfLines = 4
        pathLabel.font = NSFont.systemFont(ofSize: 11)
        pathLabel.textColor = .secondaryLabelColor
        pathLabel.maximumNumberOfLines = 3
        lastFileLabel.font = NSFont.systemFont(ofSize: 11)
        lastFileLabel.textColor = .secondaryLabelColor
        lastFileLabel.maximumNumberOfLines = 3

        let permissionButtons = buttonRow([
            makeButton("要求輔助使用權限", action: #selector(requestPermission)),
            makeButton("打開系統設定", action: #selector(openSettings)),
            makeButton("重新檢查權限", action: #selector(refreshPermission))
        ])
        let copyButtons = buttonRow([
            makeButton("模擬 Cmd+C", action: #selector(sendCommandC)),
            makeButton("模擬 Ctrl+C", action: #selector(sendControlC)),
            makeButton("讀取目前剪貼簿", action: #selector(readClipboard))
        ])
        let folderButtons = buttonRow([
            makeButton("在 Finder 顯示存檔資料夾", action: #selector(revealFolder))
        ])

        let hotkeys = makeWrapping(
            "全域快速鍵：⌃⌥P 顯示/隱藏面板　⌃⌥1 模擬 Cmd+C　⌃⌥2 模擬 Ctrl+C　⌃⌥3 讀取剪貼簿",
            size: 11,
            color: .secondaryLabelColor
        )
        let clipboardCaption = makeLabel("剪貼簿文字", size: 12, bold: true)
        let logCaption = makeLabel("紀錄", size: 12, bold: true)

        let rows: [NSView] = [
            title, subtitle, permissionLabel, permissionButtons, frontmostLabel,
            copyButtons, hotkeys, statusLabel, clipboardCaption, clipboardScroll,
            pathLabel, lastFileLabel, folderButtons, logCaption, logScroll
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

        for view in rows {
            if view is NSButton { continue }
            if view is NSStackView { continue }
            view.translatesAutoresizingMaskIntoConstraints = false
            view.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -28).isActive = true
        }

        return root
    }

    private func buttonRow(_ buttons: [NSButton]) -> NSStackView {
        let row = NSStackView(views: buttons)
        row.orientation = .horizontal
        row.spacing = 8
        row.alignment = .centerY
        return row
    }

    private func makeButton(_ title: String, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.bezelStyle = .rounded
        button.setButtonType(.momentaryPushIn)
        return button
    }

    private func makeLabel(_ text: String, size: CGFloat, bold: Bool) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = bold ? NSFont.boldSystemFont(ofSize: size) : NSFont.systemFont(ofSize: size)
        return label
    }

    private func makeWrapping(_ text: String, size: CGFloat, color: NSColor) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = NSFont.systemFont(ofSize: size)
        label.textColor = color
        label.maximumNumberOfLines = 0
        return label
    }

    private static func makeTextView() -> NSTextView {
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: 540, height: 200))
        textView.isEditable = false
        textView.isSelectable = true
        textView.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.containerSize = NSSize(width: 540, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.textContainerInset = NSSize(width: 4, height: 6)
        return textView
    }

    private static func wrap(_ textView: NSTextView, height: CGFloat) -> NSScrollView {
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 540, height: height))
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.borderType = .bezelBorder
        scroll.documentView = textView
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.heightAnchor.constraint(equalToConstant: height).isActive = true
        return scroll
    }

    @objc private func requestPermission() { onRequestPermission?() }
    @objc private func openSettings() { onOpenSettings?() }
    @objc private func refreshPermission() { onRefreshPermission?() }
    @objc private func sendCommandC() { onSendCommandC?() }
    @objc private func sendControlC() { onSendControlC?() }
    @objc private func readClipboard() { onReadClipboard?() }
    @objc private func revealFolder() { onRevealFolder?() }
}
