import Foundation

final class Trade2Client {
    private let session: URLSession
    private let limiter: TradeRateLimiter
    private let host = "https://www.pathofexile.com"

    init(session: URLSession = HTTPSupport.makeSession(), limiter: TradeRateLimiter = .shared) {
        self.session = session
        self.limiter = limiter
    }

    func leagues() async throws -> HTTPResponse {
        try await call(method: "GET", path: "/api/trade2/data/leagues", body: nil, policy: "trade-data-request-limit")
    }

    func search(league: String, query: [String: Any]) async throws -> HTTPResponse {
        let path = "/api/trade2/search/poe2/\(HTTPSupport.encodePathComponent(league))"
        return try await call(method: "POST", path: path, body: query, policy: "trade-search-request-limit")
    }

    func fetch(ids: [String], queryId: String) async throws -> HTTPResponse {
        let chunk = ids.prefix(ListingMarket.pageSize).joined(separator: ",")
        let encodedQuery = queryId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? queryId
        let path = "/api/trade2/fetch/\(chunk)?query=\(encodedQuery)"
        return try await call(method: "GET", path: path, body: nil, policy: "trade-fetch-request-limit")
    }

    func exchange(league: String, have: String, want: String) async throws -> HTTPResponse {
        let body: [String: Any] = [
            "query": [
                "status": ["option": "online"],
                "have": [have],
                "want": [want],
            ],
            "sort": ["have": "asc"],
        ]
        let path = "/api/trade2/exchange/poe2/\(HTTPSupport.encodePathComponent(league))"
        return try await call(method: "POST", path: path, body: body, policy: "trade-exchange-request-limit")
    }

    static func defaultSearchQuery() -> [String: Any] {
        [
            "query": [
                "status": ["option": "online"],
                "stats": [["type": "and", "filters": []]],
            ],
            "sort": ["price": "asc"],
        ]
    }

    private func call(method: String, path: String, body: [String: Any]?, policy: String) async throws -> HTTPResponse {
        await limiter.waitForSlot(policy: policy)
        var response = try await sessionCall(method: method, path: path, body: body)
        let learned = await limiter.ingest(fallbackPolicy: policy, headers: response.headers)
        if response.status == 429 {
            await limiter.noteRetryAfter(policy: learned, headers: response.headers)
            await limiter.waitForSlot(policy: learned)
            response = try await sessionCall(method: method, path: path, body: body)
            _ = await limiter.ingest(fallbackPolicy: policy, headers: response.headers)
        }
        if isGGGForbidden(response) {
            AppLog.shared.write("trade2 forbidden JSON; not retrying path=\(path)")
            return response
        }
        if shouldRetryInWebView(response) {
            AppLog.shared.write("trade2 URLSession status=\(response.status); retrying through WKWebView path=\(path)")
            try await TradeWebFetcher.shared.prepare(showWindow: true)
            await limiter.waitForSlot(policy: policy)
            response = try await TradeWebFetcher.shared.request(method: method, path: path, body: body)
            let webPolicy = await limiter.ingest(fallbackPolicy: policy, headers: response.headers)
            if response.status == 429 {
                await limiter.noteRetryAfter(policy: webPolicy, headers: response.headers)
                await limiter.waitForSlot(policy: webPolicy)
                response = try await TradeWebFetcher.shared.request(method: method, path: path, body: body)
                _ = await limiter.ingest(fallbackPolicy: policy, headers: response.headers)
            }
        }
        return response
    }

    private func isGGGForbidden(_ response: HTTPResponse) -> Bool {
        guard response.status == 403,
              let object = response.json as? [String: Any],
              let error = object["error"] as? [String: Any] else {
            return false
        }
        let code = error["code"] as? Int ?? (error["code"] as? NSNumber)?.intValue
        return code == 6
    }

    private func shouldRetryInWebView(_ response: HTTPResponse) -> Bool {
        if response.status == 403 { return true }
        if response.header("cf-mitigated") != nil { return true }
        let text = response.text.lowercased()
        return text.contains("just a moment") || text.contains("cf-challenge")
    }

    private func sessionCall(method: String, path: String, body: [String: Any]?) async throws -> HTTPResponse {
        guard let url = URL(string: host + path) else {
            throw NetworkError.invalidURL(path)
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(HTTPSupport.tradeUserAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
        request.setValue("https://www.pathofexile.com", forHTTPHeaderField: "Origin")
        request.setValue("https://www.pathofexile.com/trade2", forHTTPHeaderField: "Referer")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw NetworkError.transport(UIStrings.text(.trade2NoResponse))
            }
            return HTTPResponse(status: http.statusCode, headers: HTTPSupport.headers(from: http), data: data, url: url)
        } catch let error as NetworkError {
            throw error
        } catch {
            throw NetworkError.transport(error.localizedDescription)
        }
    }
}
