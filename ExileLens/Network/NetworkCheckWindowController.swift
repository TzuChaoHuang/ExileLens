import AppKit

final class NetworkCheckWindowController: NSWindowController {
    private let textView = NSTextView()
    private let statusLabel = NSTextField(labelWithString: "")
    private let runButton = NSButton(title: "", target: nil, action: nil)
    private let loginButton = NSButton(title: "", target: nil, action: nil)
    private var running = false
    private var finished = false
    private var lastReport: [String: Any]?
    var onLogin: (() -> Void)?

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 560),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = UIStrings.text(.networkWindowTitle)
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.contentView = buildContent()
        window.center()
        refreshLanguage()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func showAndFocus() {
        refreshLanguage()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func refreshLanguage() {
        window?.title = UIStrings.text(.networkWindowTitle)
        runButton.title = UIStrings.text(.networkStart)
        loginButton.title = UIStrings.text(.login)
        if running {
            statusLabel.stringValue = UIStrings.text(.networkRunning)
            textView.string = UIStrings.text(.networkRunningDetail)
        } else if finished {
            statusLabel.stringValue = UIStrings.text(.networkDone)
            if let lastReport {
                textView.string = Phase2Verifier.summaryText(lastReport)
            }
        } else {
            statusLabel.stringValue = UIStrings.text(.networkIdle)
            textView.string = UIStrings.text(.networkIntro)
        }
    }

    private func buildContent() -> NSView {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 720, height: 560))
        runButton.target = self
        runButton.action = #selector(runCheck)
        loginButton.target = self
        loginButton.action = #selector(openLogin)
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        runButton.translatesAutoresizingMaskIntoConstraints = false
        loginButton.translatesAutoresizingMaskIntoConstraints = false

        let scroll = NSScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        textView.isEditable = false
        textView.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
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
        finished = false
        statusLabel.stringValue = UIStrings.text(.networkRunning)
        textView.string = UIStrings.text(.networkRunningDetail)
        Task { @MainActor in
            let report = await Phase2Verifier.run()
            lastReport = report
            textView.string = Phase2Verifier.summaryText(report)
            statusLabel.stringValue = UIStrings.text(.networkDone)
            running = false
            finished = true
        }
    }

    @objc private func openLogin() {
        onLogin?()
    }
}
