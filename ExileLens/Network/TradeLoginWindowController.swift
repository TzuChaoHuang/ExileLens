import AppKit
import WebKit

final class TradeLoginWindowController: NSWindowController, WKNavigationDelegate {
    private let statusLabel = NSTextField(wrappingLabelWithString: "請在下方登入 Path of Exile。登入後按「同步登入狀態」。POESESSID 在未登入的登入頁也可能出現。")
    private let webView: WKWebView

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
        window.title = "登入 Path of Exile"
        window.isReleasedWhenClosed = false
        super.init(window: window)
        webView.navigationDelegate = self
        window.contentView = buildContent()
        window.center()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func showAndLoad() {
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
        let syncButton = NSButton(title: "同步登入狀態", target: self, action: #selector(syncCookies))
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
        let names = TradeSession.shared.pathOfExileCookieNames()
        let nameText = names.isEmpty ? "無" : names.joined(separator: "、")
        if pageStillOnLogin == true {
            statusLabel.stringValue = "登入頁已打開，尚未完成登入。POESESSID 在登入前也可能存在。目前 cookie：\(nameText)"
        } else if pageStillOnLogin == false, TradeSession.shared.sessionCookiePresent() {
            statusLabel.stringValue = "頁面已離開登入表單，並同步了工作階段 cookie。請再跑一次資料與網路檢查。目前 cookie：\(nameText)"
        } else {
            statusLabel.stringValue = "請完成登入後按「同步登入狀態」。目前 cookie：\(nameText)"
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
