import AppKit
import Foundation
import WebKit

@MainActor
final class TradeWebFetcher: NSObject, WKNavigationDelegate {
    static let shared = TradeWebFetcher()

    private var window: NSWindow?
    private var webView: WKWebView?
    private var loadContinuation: CheckedContinuation<Void, Error>?
    private(set) var lastPageSummary = ""

    func prepare(showWindow: Bool) async throws {
        let view = ensureWebView()
        if showWindow {
            window?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
        await TradeSession.shared.exportCookies(to: view.configuration.websiteDataStore.httpCookieStore)
        let url = URL(string: "https://www.pathofexile.com/trade2")!
        try await load(url, in: view)
        try await waitForUsablePage(in: view, timeout: 45)
        await TradeSession.shared.importCookies(from: view.configuration.websiteDataStore.httpCookieStore)
        lastPageSummary = try await pageSummary(in: view)
    }

    func request(method: String, path: String, body: [String: Any]?) async throws -> HTTPResponse {
        let view = ensureWebView()
        if webView?.url?.host?.contains("pathofexile.com") != true {
            try await prepare(showWindow: false)
        }
        let bodyText: String
        if let body {
            let data = try JSONSerialization.data(withJSONObject: body)
            bodyText = String(data: data, encoding: .utf8) ?? "{}"
        } else {
            bodyText = ""
        }
        let script = """
        const response = await fetch(path, {
          method: method,
          credentials: 'include',
          headers: {
            'Accept': 'application/json',
            'X-Requested-With': 'XMLHttpRequest',
            'Content-Type': bodyText ? 'application/json' : 'text/plain'
          },
          body: bodyText ? bodyText : undefined
        });
        const text = await response.text();
        const headers = {};
        response.headers.forEach((value, key) => { headers[key] = value; });
        return JSON.stringify({ status: response.status, headers: headers, body: text, url: response.url });
        """
        let result = try await view.callAsyncJavaScript(
            script,
            arguments: [
                "path": path,
                "method": method,
                "bodyText": bodyText,
            ],
            in: nil,
            contentWorld: .page
        )
        guard let text = result as? String,
              let data = text.data(using: .utf8),
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NetworkError.unexpectedBody(UIStrings.text(.webViewNoResponse))
        }
        let status = object["status"] as? Int ?? 0
        let rawHeaders = object["headers"] as? [String: String] ?? [:]
        var headers: [String: String] = [:]
        for (key, value) in rawHeaders {
            headers[key.lowercased()] = value
        }
        let responseBody = object["body"] as? String ?? ""
        let responseURL = (object["url"] as? String).flatMap(URL.init(string:))
        await TradeSession.shared.importCookies(from: view.configuration.websiteDataStore.httpCookieStore)
        return HTTPResponse(
            status: status,
            headers: headers,
            data: Data(responseBody.utf8),
            url: responseURL
        )
    }

    private func ensureWebView() -> WKWebView {
        if let webView { return webView }
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        let view = WKWebView(frame: NSRect(x: 0, y: 0, width: 980, height: 720), configuration: configuration)
        view.navigationDelegate = self
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 980, height: 720),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = UIStrings.text(.tradeConnectionTitle)
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.center()
        self.window = window
        self.webView = view
        return view
    }

    private func load(_ url: URL, in view: WKWebView) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            loadContinuation = continuation
            view.load(URLRequest(url: url))
        }
    }

    private func waitForUsablePage(in view: WKWebView, timeout: TimeInterval) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let summary = try await pageSummary(in: view)
            lastPageSummary = summary
            if summary.contains("challenge") || summary.contains("Just a moment") || summary.contains("cf-mitigated") {
                try await Task.sleep(nanoseconds: 1_000_000_000)
                continue
            }
            if view.url?.host?.contains("pathofexile.com") == true {
                return
            }
            try await Task.sleep(nanoseconds: 500_000_000)
        }
    }

    private func pageSummary(in view: WKWebView) async throws -> String {
        let script = "return JSON.stringify({ title: document.title || '', href: location.href, text: (document.body && document.body.innerText || '').slice(0, 240) });"
        let result = try await view.callAsyncJavaScript(script, arguments: [:], in: nil, contentWorld: .page)
        return result as? String ?? ""
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loadContinuation?.resume()
        loadContinuation = nil
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        loadContinuation?.resume(throwing: error)
        loadContinuation = nil
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        loadContinuation?.resume(throwing: error)
        loadContinuation = nil
    }
}
