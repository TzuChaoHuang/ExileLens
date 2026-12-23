import Foundation
import WebKit

@MainActor
final class TradeSession {
    static let shared = TradeSession()

    private init() {}

    func importCookies(from store: WKHTTPCookieStore) async {
        let cookies = await allCookies(in: store)
        for cookie in cookies where cookie.domain.contains("pathofexile.com") {
            HTTPCookieStorage.shared.setCookie(cookie)
        }
    }

    func exportCookies(to store: WKHTTPCookieStore) async {
        let cookies = HTTPCookieStorage.shared.cookies ?? []
        for cookie in cookies where cookie.domain.contains("pathofexile.com") {
            await setCookie(cookie, in: store)
        }
    }

    /// pathofexile.com sets POESESSID on the sign-in page before the user logs in.
    /// Presence of this cookie is not proof that the account is signed in.
    func sessionCookiePresent() -> Bool {
        let cookies = HTTPCookieStorage.shared.cookies ?? []
        return cookies.contains { cookie in
            cookie.domain.contains("pathofexile.com") && cookie.name == "POESESSID" && !cookie.value.isEmpty
        }
    }

    func pathOfExileCookieNames() -> [String] {
        let cookies = HTTPCookieStorage.shared.cookies ?? []
        return cookies
            .filter { $0.domain.contains("pathofexile.com") }
            .map(\.name)
            .sorted()
    }

    private func allCookies(in store: WKHTTPCookieStore) async -> [HTTPCookie] {
        await withCheckedContinuation { continuation in
            store.getAllCookies { continuation.resume(returning: $0) }
        }
    }

    private func setCookie(_ cookie: HTTPCookie, in store: WKHTTPCookieStore) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            store.setCookie(cookie) { continuation.resume() }
        }
    }
}
