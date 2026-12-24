import Foundation

actor CurrencyPriceService {
    private let scout = ScoutClient()
    private let exchange = CurrencyExchangeClient()
    private var catalog: [String: [String: Any]] = [:]
    private var catalogLeague: String?
    private var catalogAt: Date = .distantPast
    private var divinePrice: Double?

    func currentLeague() async throws -> String {
        let response = try await scout.leagues()
        guard response.status == 200, let rows = response.json as? [[String: Any]] else {
            throw NetworkError.http(response.status, UIStrings.text(.leagueReadFailed))
        }
        let current = rows.compactMap { row -> String? in
            guard (row["IsCurrent"] as? Bool) == true else { return nil }
            let value = row["Value"] as? String ?? ""
            return value.isEmpty ? nil : value
        }
        if let league = current.first(where: { !Self.isHardcore($0) && !Self.isStandard($0) }) {
            return league
        }
        if let league = current.first(where: { !Self.isHardcore($0) }) {
            return league
        }
        if let league = current.first {
            return league
        }
        throw NetworkError.unexpectedBody(UIStrings.text(.leagueMissing))
    }

    func quote(apiId: String, stackCount: Int) async throws -> CurrencyQuote? {
        let league = try await currentLeague()
        var scoutFailed = false
        do {
            let item = try await catalogItem(apiId: apiId, league: league)
            if let item, let price = PriceJSON.double(item["CurrentPrice"]), price > 0 {
                return CurrencyQuote(
                    league: league,
                    apiId: apiId,
                    unitExalted: price,
                    stackCount: max(stackCount, 1),
                    divineExalted: divinePrice,
                    source: "poe2scout",
                    note: nil
                )
            }
        } catch {
            scoutFailed = true
            AppLog.shared.write("poe2scout catalog failed \(error.localizedDescription)")
        }
        if let cx = try await cxValue(apiId: apiId, league: league) {
            return CurrencyQuote(
                league: league,
                apiId: apiId,
                unitExalted: cx,
                stackCount: max(stackCount, 1),
                divineExalted: divinePrice,
                source: "currency-exchange",
                note: scoutFailed ? UIStrings.text(.scoutFallbackFailed) : UIStrings.text(.scoutFallbackMissing)
            )
        }
        return nil
    }

    private static func isHardcore(_ name: String) -> Bool {
        let lower = name.lowercased()
        return name.hasPrefix("HC ") || lower.hasPrefix("hardcore") || lower.contains(" hardcore")
    }

    private static func isStandard(_ name: String) -> Bool {
        name == "Standard" || name.hasPrefix("Standard ")
    }

    private func catalogItem(apiId: String, league: String) async throws -> [String: Any]? {
        if catalogLeague != league || Date().timeIntervalSince(catalogAt) > 90 {
            try await reloadCatalog(league: league)
        }
        return catalog[apiId]
    }

    private func reloadCatalog(league: String) async throws {
        let categories = try await scout.categories(league: league)
        guard categories.status == 200,
              let object = categories.json as? [String: Any],
              let rows = object["CurrencyCategories"] as? [[String: Any]] else {
            throw NetworkError.http(categories.status, UIStrings.text(.scoutCatalogFailed))
        }
        var next: [String: [String: Any]] = [:]
        var failures = 0
        for row in rows {
            guard let category = row["ApiId"] as? String else { continue }
            let response = try await scout.currencies(league: league, category: category)
            guard response.status == 200,
                  let body = response.json as? [String: Any],
                  let items = body["Items"] as? [[String: Any]] else {
                failures += 1
                continue
            }
            for item in items {
                if let id = item["ApiId"] as? String {
                    next[id] = item
                }
            }
        }
        if next.isEmpty {
            throw NetworkError.unexpectedBody(failures > 0 ? UIStrings.text(.scoutPriceFailed) : UIStrings.text(.scoutNoPrice))
        }
        catalog = next
        catalogLeague = league
        catalogAt = Date()
        divinePrice = PriceJSON.double(next["divine"]?["CurrentPrice"])
    }

    private func cxValue(apiId: String, league: String) async throws -> Double? {
        let map = try await cxPairMap(league: league)
        return cxValueEx(map, id: apiId)
    }

    private func cxPairMap(league: String) async throws -> [String: [String: Double]] {
        let cxMap = try loadStringMap("overlay/cx-map.json")
        let nowHour = Int(Date().timeIntervalSince1970) / 3600 * 3600
        var hours: [[[String: Any]]] = []
        for offset in 1...3 {
            let response = try await exchange.summary(hour: nowHour - offset * 3600)
            guard response.status == 200,
                  let object = response.json as? [String: Any],
                  let markets = object["markets"] as? [[String: Any]] else { continue }
            hours.append(markets)
        }
        guard !hours.isEmpty else {
            throw NetworkError.transport(UIStrings.text(.exchangeSummaryFailed))
        }

        var perHour: [String: [[String: Double]]] = [:]
        for (hourIndex, markets) in hours.enumerated() {
            for market in markets {
                guard (market["league"] as? String) == league,
                      let pair = market["market_pair"] as? [String], pair.count == 2,
                      let a = cxMap[pair[0]], let b = cxMap[pair[1]], a != b else { continue }
                let volume = market["volume_traded"] as? [String: Any]
                let va = PriceJSON.double(volume?[pair[0]]) ?? 0
                let vb = PriceJSON.double(volume?[pair[1]]) ?? 0
                guard va > 0, vb > 0 else { continue }
                let key = [a, b].sorted().joined(separator: "|")
                var slots = perHour[key] ?? []
                while slots.count <= hourIndex { slots.append([:]) }
                slots[hourIndex][a, default: 0] += va
                slots[hourIndex][b, default: 0] += vb
                perHour[key] = slots
            }
        }

        var map: [String: [String: Double]] = [:]
        for (key, slots) in perHour {
            let parts = key.split(separator: "|").map(String.init)
            guard parts.count == 2 else { continue }
            let a = parts[0]
            let b = parts[1]
            var sa = 0.0
            var sb = 0.0
            for slot in slots {
                sa += slot[a] ?? 0
                sb += slot[b] ?? 0
                if min(sa, sb) >= 20 { break }
            }
            guard sa > 0, sb > 0 else { continue }
            map[key] = [a: sb, b: sa]
        }
        return map
    }

    private func cxValueEx(_ map: [String: [String: Double]], id: String) -> Double? {
        if id == "exalted" { return 1 }
        if let direct = pairValue(map, id, "exalted") { return direct }
        for mid in ["divine", "chaos"] {
            if let toMid = pairValue(map, id, mid), let midEx = pairValue(map, mid, "exalted") {
                return toMid * midEx
            }
        }
        return nil
    }

    private func pairValue(_ map: [String: [String: Double]], _ a: String, _ b: String) -> Double? {
        if a == b { return 1 }
        let key = [a, b].sorted().joined(separator: "|")
        guard let entry = map[key], let left = entry[a], let right = entry[b], right > 0 else { return nil }
        let value = left / right
        return value.isFinite && value > 0 ? value : nil
    }

    private func loadStringMap(_ path: String) throws -> [String: String] {
        guard let object = try BundledDataStore.shared.loadJSONObject(path) as? [String: String] else {
            throw BundledDataError.invalidJSON(path)
        }
        return object
    }
}
