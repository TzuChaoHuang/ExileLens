import AppKit

final class LanguageChooserWindowController: NSWindowController, NSWindowDelegate {
    var onChoose: ((DisplayLanguage) -> Void)?
    private var chosen = false

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 220),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.title = "選擇介面語言 / Choose interface language"
        window.isReleasedWhenClosed = false
        window.level = .floating
        super.init(window: window)
        window.delegate = self
        window.contentView = buildContent()
        window.center()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func showChooser() {
        chosen = false
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        chosen
    }

    private func buildContent() -> NSView {
        let root = NSView()
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false

        let title = NSTextField(labelWithString: "選擇介面語言")
        title.font = .boldSystemFont(ofSize: 18)
        let subtitle = NSTextField(labelWithString: "Choose interface language")
        subtitle.font = .systemFont(ofSize: 14)
        subtitle.textColor = .secondaryLabelColor
        let hint = NSTextField(wrappingLabelWithString: "之後可以在設定中更改。 You can change this later in Settings.")
        hint.font = .systemFont(ofSize: 12)
        hint.textColor = .secondaryLabelColor
        hint.alignment = .center

        let chinese = NSButton(title: "繁體中文", target: self, action: #selector(chooseChinese))
        chinese.bezelStyle = .rounded
        chinese.setButtonType(.momentaryPushIn)
        let english = NSButton(title: "English", target: self, action: #selector(chooseEnglish))
        english.bezelStyle = .rounded
        english.setButtonType(.momentaryPushIn)
        let buttons = NSStackView(views: [chinese, english])
        buttons.spacing = 12

        for view in [title, subtitle, hint, buttons] {
            stack.addArrangedSubview(view)
        }
        root.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: root.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: root.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: root.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: root.trailingAnchor, constant: -24),
            hint.widthAnchor.constraint(equalToConstant: 340),
            chinese.widthAnchor.constraint(greaterThanOrEqualToConstant: 120),
            english.widthAnchor.constraint(greaterThanOrEqualToConstant: 120),
        ])
        return root
    }

    @objc private func chooseChinese() { finish(.zhHant) }
    @objc private func chooseEnglish() { finish(.english) }

    private func finish(_ language: DisplayLanguage) {
        chosen = true
        DisplayLanguage.choose(language)
        window?.orderOut(nil)
        onChoose?(language)
    }
}
