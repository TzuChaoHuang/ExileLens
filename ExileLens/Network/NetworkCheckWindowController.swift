import AppKit

final class NetworkCheckWindowController: NSWindowController {
    private let textView = NSTextView()
    private let statusLabel = NSTextField(labelWithString: "尚未檢查。")
    private var running = false
    var onLogin: (() -> Void)?

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 560),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "資料與網路檢查"
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.contentView = buildContent()
        window.center()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func showAndFocus() {
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func buildContent() -> NSView {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 720, height: 560))
        let runButton = NSButton(title: "開始檢查", target: self, action: #selector(runCheck))
        let loginButton = NSButton(title: "登入交易市集", target: self, action: #selector(openLogin))
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        runButton.translatesAutoresizingMaskIntoConstraints = false
        loginButton.translatesAutoresizingMaskIntoConstraints = false

        let scroll = NSScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        textView.isEditable = false
        textView.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        textView.string = "會讀取內建資料，並呼叫聯盟、匯率與交易搜尋。未登入時，trade2 目前會回 Forbidden。登入後若仍被網站防護擋住，會改用內建瀏覽器再試一次。"
        scroll.documentView = textView

        root.addSubview(runButton)
        root.addSubview(loginButton)
        root.addSubview(statusLabel)
        root.addSubview(scroll)
        NSLayoutConstraint.activate([
            runButton.topAnchor.constraint(equalTo: root.topAnchor, constant: 12),
            runButton.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12),
            loginButton.centerYAnchor.constraint(equalTo: runButton.centerYAnchor),
            loginButton.leadingAnchor.constraint(equalTo: runButton.trailingAnchor, constant: 8),
            statusLabel.centerYAnchor.constraint(equalTo: runButton.centerYAnchor),
            statusLabel.leadingAnchor.constraint(equalTo: loginButton.trailingAnchor, constant: 12),
            statusLabel.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -12),
            scroll.topAnchor.constraint(equalTo: runButton.bottomAnchor, constant: 12),
            scroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12),
            scroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -12),
            scroll.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -12),
        ])
        return root
    }

    @objc private func runCheck() {
        guard !running else { return }
        running = true
        statusLabel.stringValue = "檢查中…"
        textView.string = "正在讀取資料並呼叫接口…"
        Task { @MainActor in
            let report = await Phase2Verifier.run()
            textView.string = Phase2Verifier.summaryText(report)
            statusLabel.stringValue = "檢查完成"
            running = false
        }
    }

    @objc private func openLogin() {
        onLogin?()
    }
}
