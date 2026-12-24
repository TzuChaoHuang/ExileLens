import AppKit
import WebKit

final class TradeLoginWindowController: NSWindowController, WKNavigationDelegate {
    private let statusLabel = NSTextField(wrappingLabelWithString: "")
    private let syncButton = NSButton(title: "", target: nil, action: nil)
    private let webView: WKWebView
    private var lastLoginState: Bool?

    init() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 980, height: 720), configuration: configuration)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 980, height: 780),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = UIStrings.text(.loginWindowTitle)
        window.isReleasedWhenClosed = false
        super.init(window: window)
        webView.navigationDelegate = self
        window.contentView = buildContent()
        window.center()
        refreshLanguage()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func refreshLanguage() {
        window?.title = UIStrings.text(.loginWindowTitle)
        syncButton.title = UIStrings.text(.loginSync)
        refreshStatus(pageStillOnLogin: lastLoginState)
    }

    func showAndLoad() {
        refreshLanguage()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        Task { @MainActor in
            await TradeSession.shared.exportCookies(to: webView.configuration.websiteDataStore.httpCookieStore)
            if let url = URL(string: "https://www.pathofexile.com/login") {
                webView.load(URLRequest(url: url))
            }
            refreshStatus(pageStillOnLogin: nil)
        }
    }

    private func buildContent() -> NSView {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 980, height: 780))
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        webView.translatesAutoresizingMaskIntoConstraints = false
        syncButton.target = self
        syncButton.action = #selector(syncCookies)
        syncButton.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(statusLabel)
        root.addSubview(syncButton)
        root.addSubview(webView)
        NSLayoutConstraint.activate([
            statusLabel.topAnchor.constraint(equalTo: root.topAnchor, constant: 12),
            statusLabel.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12),
            statusLabel.trailingAnchor.constraint(equalTo: syncButton.leadingAnchor, constant: -12),
            syncButton.centerYAnchor.constraint(equalTo: statusLabel.centerYAnchor),
            syncButton.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -12),
            webView.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 12),
            webView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: root.bottomAnchor),
        ])
        return root
    }

    @objc private func syncCookies() {
        Task { @MainActor in
            await TradeSession.shared.importCookies(from: webView.configuration.websiteDataStore.httpCookieStore)
            let stillOnLogin = await pageLooksLikeLogin(webView)
            refreshStatus(pageStillOnLogin: stillOnLogin)
            AppLog.shared.write("trade login cookies synced sessionCookie=\(TradeSession.shared.sessionCookiePresent()) stillOnLogin=\(stillOnLogin) names=\(TradeSession.shared.pathOfExileCookieNames().joined(separator: ","))")
        }
    }

    private func refreshStatus(pageStillOnLogin: Bool?) {
        lastLoginState = pageStillOnLogin
        let names = TradeSession.shared.pathOfExileCookieNames()
        let nameText = names.isEmpty ? UIStrings.text(.loginNone) : names.joined(separator: UIStrings.text(.listSeparator))
        if pageStillOnLogin == true {
            statusLabel.stringValue = UIStrings.format(.loginWaiting, nameText)
        } else if pageStillOnLogin == false, TradeSession.shared.sessionCookiePresent() {
            statusLabel.stringValue = UIStrings.format(.loginSynced, nameText)
        } else if pageStillOnLogin == nil, names.isEmpty {
            statusLabel.stringValue = UIStrings.text(.loginHint)
        } else {
            statusLabel.stringValue = UIStrings.format(.loginPrompt, nameText)
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in
            await TradeSession.shared.importCookies(from: webView.configuration.websiteDataStore.httpCookieStore)
            let stillOnLogin = await pageLooksLikeLogin(webView)
            refreshStatus(pageStillOnLogin: stillOnLogin)
            AppLog.shared.write("trade login page finished sessionCookie=\(TradeSession.shared.sessionCookiePresent()) stillOnLogin=\(stillOnLogin) names=\(TradeSession.shared.pathOfExileCookieNames().joined(separator: ",")) url=\(webView.url?.absoluteString ?? "")")
        }
    }

    private func pageLooksLikeLogin(_ webView: WKWebView) async -> Bool {
        let url = webView.url?.absoluteString.lowercased() ?? ""
        if url.contains("/login") { return true }
        let script = "return (document.body && document.body.innerText || '').slice(0, 400);"
        let text = (try? await webView.callAsyncJavaScript(script, arguments: [:], in: nil, contentWorld: .page)) as? String ?? ""
        return text.localizedCaseInsensitiveContains("Sign in to your Path of Exile account")
    }
}
