import Foundation

final class PriceCheckService {
    private let currency = CurrencyPriceService()
    private let trade = Trade2Client()

    func check(item: ParsedItemResult, overrides: [String: Bool]) async -> (PriceCheckPhase, [PriceFilterRow]) {
        if let tag = TradeQueryBuilder.tradeTag(for: item), tag != "exalted" {
            do {
                if let quote = try await currency.quote(apiId: tag, stackCount: item.stackSize?.value ?? 1) {
                    return (.currency(quote), [])
                }
            } catch {
                AppLog.shared.write("currency price failed \(error.localizedDescription)")
            }
        } else if TradeQueryBuilder.tradeTag(for: item) == "exalted" {
            return (.failed(PriceCheckFailure(
                title: "崇高石是計價單位",
                detail: "交易所價格以崇高石計，這件物品不另外報一個兌換價。",
                needsLogin: false
            )), [])
        }

        return await search(item: item, overrides: overrides)
    }

    func search(item: ParsedItemResult, overrides: [String: Bool]) async -> (PriceCheckPhase, [PriceFilterRow]) {
        let preview = TradeQueryBuilder.build(item: item, overrides: overrides, weightedMode: "client")
        do {
            let league = try await currency.currentLeague()
            var built = preview
            var response: HTTPResponse
            if builtUsesDamage(item: item, overrides: overrides) {
                let weighted = TradeQueryBuilder.build(item: item, overrides: overrides, weightedMode: "server")
                let weightedResponse = try await trade.search(league: league, query: weighted.body)
                if weightedResponse.status == 200 {
                    built = weighted
                    response = weightedResponse
                } else if isComplexQuery(weightedResponse) || weightedResponse.status == 400 {
                    response = try await trade.search(league: league, query: built.body)
                } else {
                    built = weighted
                    response = weightedResponse
                }
            } else {
                response = try await trade.search(league: league, query: built.body)
            }
            if let failure = failure(from: response) {
                return (.failed(failure), built.filters)
            }
            guard let object = response.json as? [String: Any],
                  let queryId = object["id"] as? String else {
                return (.failed(PriceCheckFailure(
                    title: "交易搜尋沒有結果編號",
                    detail: "伺服器回應無法用來讀取掛單。",
                    needsLogin: false
                )), built.filters)
            }
            let total = PriceJSON.int(object["total"]) ?? 0
            let ids = (object["result"] as? [String]) ?? []
            if total == 0 || ids.isEmpty {
                let url = tradeURL(league: league, queryId: queryId)
                return (.listings(TradePriceResult(
                    league: league,
                    queryId: queryId,
                    total: 0,
                    listings: [],
                    suggestion: nil,
                    note: built.note,
                    tradeURL: url
                )), built.filters)
            }
            let fetch = try await trade.fetch(ids: Array(ids.prefix(10)), queryId: queryId)
            if let failure = failure(from: fetch) {
                return (.failed(failure), built.filters)
            }
            let listings = parseListings(fetch.json)
            let suggestion = suggest(listings)
            return (.listings(TradePriceResult(
                league: league,
                queryId: queryId,
                total: total,
                listings: listings,
                suggestion: suggestion,
                note: built.note,
                tradeURL: tradeURL(league: league, queryId: queryId)
            )), built.filters)
        } catch {
            return (.failed(PriceCheckFailure(
                title: "查價失敗",
                detail: error.localizedDescription,
                needsLogin: false
            )), preview.filters)
        }
    }

    private func builtUsesDamage(item: ParsedItemResult, overrides: [String: Bool]) -> Bool {
        let damageIds: Set<String> = [
            "explicit.stat_3032590688",
            "explicit.stat_1573130764",
            "explicit.stat_4067062424",
            "explicit.stat_1754445556",
            "explicit.stat_674553446",
        ]
        return TradeQueryBuilder.build(item: item, overrides: overrides, weightedMode: "client").filters.contains { row in
            guard row.enabled else { return false }
            let ids = row.id.hasPrefix("count:") ? row.id.dropFirst(6).split(separator: ",").map(String.init) : [row.id]
            return ids.contains { damageIds.contains($0) }
        }
    }

    private func failure(from response: HTTPResponse) -> PriceCheckFailure? {
        if response.status == 200 { return nil }
        if response.status == 429 {
            return PriceCheckFailure(title: "交易市集限制了查詢頻率", detail: "請稍後再查。這次沒有取得價格。", needsLogin: false)
        }
        let message = errorMessage(response)
        let login = response.status == 401
            || response.status == 403
            || message.localizedCaseInsensitiveContains("log")
            || message.contains("登入")
        if login {
            return PriceCheckFailure(
                title: "交易搜尋需要登入或被拒絕",
                detail: "HTTP \(response.status)。\(message) 可從選單列登入 Path of Exile 後再查。",
                needsLogin: true
            )
        }
        return PriceCheckFailure(title: "交易搜尋失敗", detail: "HTTP \(response.status)。\(message)", needsLogin: false)
    }

    private func isComplexQuery(_ response: HTTPResponse) -> Bool {
        let message = errorMessage(response).lowercased()
        return message.contains("complex") || message.contains("logging in") || message.contains("log in")
    }

    private func errorMessage(_ response: HTTPResponse) -> String {
        if let object = response.json as? [String: Any],
           let error = object["error"] as? [String: Any],
           let message = error["message"] as? String {
            return message
        }
        let text = response.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? "沒有錯誤說明。" : String(text.prefix(180))
    }

    private func parseListings(_ json: Any?) -> [TradeListing] {
        guard let object = json as? [String: Any],
              let rows = object["result"] as? [[String: Any]] else { return [] }
        return rows.compactMap { row in
            guard let id = row["id"] as? String else { return nil }
            let item = row["item"] as? [String: Any] ?? [:]
            let listing = row["listing"] as? [String: Any] ?? [:]
            let priceObject = listing["price"] as? [String: Any]
            var price: TradeListingPrice?
            if let amount = PriceJSON.double(priceObject?["amount"]),
               let currency = priceObject?["currency"] as? String {
                price = TradeListingPrice(amount: amount, currency: currency)
            }
            let account = (listing["account"] as? [String: Any])?["name"] as? String
            let name = [item["name"] as? String, item["typeLine"] as? String]
                .compactMap { $0 }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            var mods: [String] = []
            for key in ["enchantMods", "implicitMods", "runeMods", "fracturedMods", "explicitMods", "craftedMods", "desecratedMods"] {
                if let lines = item[key] as? [String] { mods.append(contentsOf: lines) }
            }
            return TradeListing(id: id, name: name.isEmpty ? "未命名掛單" : name, price: price, account: account, mods: mods)
        }
    }

    private func suggest(_ listings: [TradeListing]) -> PriceSuggestion? {
        let priced = listings.compactMap(\.price)
        guard let currency = priced.first?.currency else { return nil }
        let same = priced.filter { $0.currency == currency }.map(\.amount).sorted()
        guard !same.isEmpty else { return nil }
        let sample = Array(same.prefix(3))
        let median = sample[sample.count / 2]
        return PriceSuggestion(
            amount: median,
            currency: currency,
            basis: "取目前最便宜 \(sample.count) 筆同幣別掛單的中位數。沒有用武器傷害去推估。"
        )
    }

    private func tradeURL(league: String, queryId: String) -> URL? {
        let encoded = HTTPSupport.encodePathComponent(league)
        return URL(string: "https://www.pathofexile.com/trade2/search/poe2/\(encoded)/\(queryId)")
    }
}
