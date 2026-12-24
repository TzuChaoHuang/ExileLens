import Foundation

struct HTTPResponse {
    var status: Int
    var headers: [String: String]
    var data: Data
    var url: URL?

    var text: String {
        String(data: data, encoding: .utf8) ?? ""
    }

    var json: Any? {
        try? JSONSerialization.jsonObject(with: data)
    }

    func header(_ name: String) -> String? {
        headers[name.lowercased()]
    }
}

enum NetworkError: LocalizedError {
    case invalidURL(String)
    case transport(String)
    case http(Int, String)
    case unexpectedBody(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL(let value):
            return UIStrings.format(.invalidURL, value)
        case .transport(let message):
            return message
        case .http(let status, let body):
            return "HTTP \(status)：\(body)"
        case .unexpectedBody(let message):
            return message
        }
    }
}

enum HTTPSupport {
    static let scoutUserAgent = "POE2-Price-Overlay/1.0 (https://github.com/POE2-VibeTools/poe2-currency-overlay)"
    static let tradeUserAgent = "poe2-price-overlay (+https://github.com/POE2-VibeTools/poe2-currency-overlay)"

    static func encodePathComponent(_ value: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    static func makeSession() -> URLSession {
        let config = URLSessionConfiguration.default
        config.httpCookieStorage = HTTPCookieStorage.shared
        config.httpShouldSetCookies = true
        config.httpCookieAcceptPolicy = .always
        config.timeoutIntervalForRequest = 45
        config.timeoutIntervalForResource = 90
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }

    static func headers(from response: HTTPURLResponse) -> [String: String] {
        var result: [String: String] = [:]
        for (key, value) in response.allHeaderFields {
            guard let name = key as? String else { continue }
            if let text = value as? String {
                result[name.lowercased()] = text
            } else if let list = value as? [String] {
                result[name.lowercased()] = list.joined(separator: ",")
            } else {
                result[name.lowercased()] = String(describing: value)
            }
        }
        return result
    }

    static func summarizeJSON(_ value: Any?, limit: Int = 240) -> String {
        guard let value else { return "" }
        let data = (try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])) ?? Data()
        let text = String(data: data, encoding: .utf8) ?? ""
        if text.count <= limit { return text }
        return String(text.prefix(limit)) + "…"
    }
}
