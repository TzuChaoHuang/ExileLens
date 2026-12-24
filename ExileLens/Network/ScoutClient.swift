import Foundation

final class ScoutClient {
    private let session: URLSession
    private let base = URL(string: "https://api.poe2scout.com")!

    init(session: URLSession = HTTPSupport.makeSession()) {
        self.session = session
    }

    func leagues() async throws -> HTTPResponse {
        try await get("/poe2/Leagues")
    }

    func realms() async throws -> HTTPResponse {
        try await get("/Realms")
    }

    func categories(league: String) async throws -> HTTPResponse {
        try await get("/poe2/Leagues/\(HTTPSupport.encodePathComponent(league))/Items/Categories")
    }

    func currencies(league: String, category: String) async throws -> HTTPResponse {
        let encodedLeague = HTTPSupport.encodePathComponent(league)
        let encodedCategory = category.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? category
        return try await get("/poe2/Leagues/\(encodedLeague)/Currencies/ByCategory?category=\(encodedCategory)&perPage=250&dataPoints=7")
    }

    func snapshotPairs(league: String) async throws -> HTTPResponse {
        try await get("/poe2/Leagues/\(HTTPSupport.encodePathComponent(league))/SnapshotPairs")
    }

    private func get(_ path: String) async throws -> HTTPResponse {
        guard let url = URL(string: path, relativeTo: base)?.absoluteURL else {
            throw NetworkError.invalidURL(path)
        }
        var request = URLRequest(url: url)
        request.setValue(HTTPSupport.scoutUserAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw NetworkError.transport(UIStrings.text(.scoutNoResponse))
            }
            return HTTPResponse(status: http.statusCode, headers: HTTPSupport.headers(from: http), data: data, url: url)
        } catch let error as NetworkError {
            throw error
        } catch {
            throw NetworkError.transport(error.localizedDescription)
        }
    }
}
