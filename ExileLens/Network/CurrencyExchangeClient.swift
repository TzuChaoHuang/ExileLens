import Foundation

final class CurrencyExchangeClient {
    private let session: URLSession

    init(session: URLSession = HTTPSupport.makeSession()) {
        self.session = session
    }

    func lastCompletedHour(now: Date = Date()) -> Int {
        let hour = Int(now.timeIntervalSince1970) / 3600
        return (hour - 1) * 3600
    }

    func summary(hour: Int) async throws -> HTTPResponse {
        guard let url = URL(string: "https://web.poecdn.com/api/currency-exchange/poe2/\(hour)") else {
            throw NetworkError.invalidURL("cx \(hour)")
        }
        var request = URLRequest(url: url)
        request.setValue(HTTPSupport.tradeUserAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw NetworkError.transport(UIStrings.text(.exchangeNoResponse))
            }
            return HTTPResponse(status: http.statusCode, headers: HTTPSupport.headers(from: http), data: data, url: url)
        } catch let error as NetworkError {
            throw error
        } catch {
            throw NetworkError.transport(error.localizedDescription)
        }
    }

    func recentSummary(maxHoursBack: Int = 3) async throws -> (hour: Int, response: HTTPResponse) {
        var hour = lastCompletedHour()
        var last: HTTPResponse?
        for _ in 0..<maxHoursBack {
            let response = try await summary(hour: hour)
            last = response
            if response.status == 200, marketCount(response) > 0 {
                return (hour, response)
            }
            hour -= 3600
        }
        if let last {
            return (hour + 3600, last)
        }
        throw NetworkError.transport(UIStrings.text(.exchangeNoSummary))
    }

    func marketCount(_ response: HTTPResponse) -> Int {
        guard let object = response.json as? [String: Any],
              let markets = object["markets"] as? [Any] else {
            return 0
        }
        return markets.count
    }
}
