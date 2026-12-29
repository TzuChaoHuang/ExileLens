import Foundation

final class PriceCheckService {
    private let currency = CurrencyPriceService()
    private let trade = Trade2Client()

    func check(
        item: ParsedItemResult,
        overrides: [String: Bool],
        matchMode: PriceMatchMode,
        highTierOnly: Bool = false
    ) async -> (PriceCheckPhase, [PriceFilterRow]) {
        if let tag = TradeQueryBuilder.tradeTag(for: item), tag != "exalted" {
            do {
                if let quote = try await currency.quote(apiId: tag, stackCount: item.stackSize?.value ?? 1) {
                    return (.currency(quote), [])
                }
            } catch {
                AppLog.shared.write("currency price failed \(error.localizedDescription)")
            }
        } else if TradeQueryBuilder.tradeTag(for: item) == "exalted" {
            return (.failed(PriceCheckFailure(kind: .exaltedUnit, needsLogin: false)), [])
        }

        return await search(item: item, overrides: overrides, matchMode: matchMode, highTierOnly: highTierOnly)
    }

    func search(body: [String: Any]) async -> PriceCheckPhase {
        do {
            let league = try await itemSearchLeague()
            return await listings(league: league, body: body, note: nil, item: nil, filters: [])
        } catch {
            return .failed(PriceCheckFailure(kind: .transport(error.localizedDescription), needsLogin: false))
        }
    }

    func search(
        item: ParsedItemResult,
        overrides: [String: Bool],
        matchMode: PriceMatchMode,
        highTierOnly: Bool = false
    ) async -> (PriceCheckPhase, [PriceFilterRow]) {
        let preview = TradeQueryBuilder.build(item: item, overrides: overrides, weightedMode: "client", matchMode: matchMode, highTierOnly: highTierOnly)
        do {
            let league = try await itemSearchLeague()
            var built = preview
            if builtUsesDamage(item: item, overrides: overrides, matchMode: matchMode, highTierOnly: highTierOnly) {
                let weighted = TradeQueryBuilder.build(item: item, overrides: overrides, weightedMode: "server", matchMode: matchMode, highTierOnly: highTierOnly)
                let weightedResponse = try await trade.search(league: league, query: weighted.body)
                if weightedResponse.status == 200 {
                    built = weighted
                    let phase = await listings(league: league, response: weightedResponse, note: built.note, item: item, filters: built.filters)
                    return (phase, built.filters)
                } else if isComplexQuery(weightedResponse) || weightedResponse.status == 400 {
                    built = preview
                } else {
                    built = weighted
                    let phase = await listings(league: league, response: weightedResponse, note: built.note, item: item, filters: built.filters)
                    return (phase, built.filters)
                }
            }
            let phase = await listings(league: league, body: built.body, note: built.note, item: item, filters: built.filters)
            return (phase, built.filters)
        } catch {
            return (.failed(PriceCheckFailure(kind: .transport(error.localizedDescription), needsLogin: false)), preview.filters)
        }
    }

    func loadMore(result: TradePriceResult, item: ParsedItemResult?, filters: [PriceFilterRow]) async -> PriceCheckPhase {
        let next = Array(result.resultIds.dropFirst(result.loadedCount).prefix(ListingMarket.pageSize))
        guard !next.isEmpty else { return .listings(result) }
        do {
            let fetch = try await trade.fetch(ids: next, queryId: result.queryId)
            if let failure = failure(from: fetch) {
                var kept = result
                kept.loadMoreError = failure.detail
                return .listings(kept)
            }
            guard let fetched = TradeListingParser.parseFetch(fetch.json) else {
                var kept = result
                kept.loadMoreError = UIStrings.text(.tradeNoQueryDetail)
                return .listings(kept)
            }
            var listings = result.listings + fetched
            listings = ListingMarket.arranged(item: item, listings: listings, filters: filters)
            var updated = result
            updated.listings = listings
            updated.loadedCount = result.loadedCount + next.count
            updated.suggestion = item == nil ? suggest(listings) : ListingMarket.suggestion(item: item, listings: listings, filters: filters)
            updated.loadMoreError = nil
            return .listings(updated)
        } catch {
            var kept = result
            kept.loadMoreError = error.localizedDescription
            return .listings(kept)
        }
    }

    private func listings(league: String, body: [String: Any], note: String?, item: ParsedItemResult?, filters: [PriceFilterRow]) async -> PriceCheckPhase {
        do {
            let response = try await trade.search(league: league, query: body)
            return await listings(league: league, response: response, note: note, item: item, filters: filters)
        } catch {
            return .failed(PriceCheckFailure(kind: .transport(error.localizedDescription), needsLogin: false))
        }
    }

    private func listings(league: String, response: HTTPResponse, note: String?, item: ParsedItemResult?, filters: [PriceFilterRow]) async -> PriceCheckPhase {
        if let failure = failure(from: response) {
            return .failed(failure)
        }
        guard let object = response.json as? [String: Any],
              let queryId = object["id"] as? String else {
            return .failed(PriceCheckFailure(kind: .tradeNoQueryId, needsLogin: false))
        }
        let total = PriceJSON.int(object["total"]) ?? 0
        let ids = Array(((object["result"] as? [String]) ?? []).prefix(100))
        if total == 0 || ids.isEmpty {
            return .listings(TradePriceResult(
                league: league,
                queryId: queryId,
                total: 0,
                listings: [],
                suggestion: nil,
                note: note,
                tradeURL: tradeURL(league: league, queryId: queryId),
                resultIds: ids,
                loadedCount: 0
            ))
        }
        do {
            let page = Array(ids.prefix(ListingMarket.pageSize))
            let fetch = try await trade.fetch(ids: page, queryId: queryId)
            if let failure = failure(from: fetch) {
                return .failed(failure)
            }
            guard var listings = TradeListingParser.parseFetch(fetch.json) else {
                return .failed(PriceCheckFailure(kind: .tradeNoQueryId, needsLogin: false))
            }
            listings = ListingMarket.arranged(item: item, listings: listings, filters: filters)
            return .listings(TradePriceResult(
                league: league,
                queryId: queryId,
                total: total,
                listings: listings,
                suggestion: item == nil ? suggest(listings) : ListingMarket.suggestion(item: item, listings: listings, filters: filters),
                note: note,
                tradeURL: tradeURL(league: league, queryId: queryId),
                resultIds: ids,
                loadedCount: page.count
            ))
        } catch {
            return .failed(PriceCheckFailure(kind: .transport(error.localizedDescription), needsLogin: false))
        }
    }

    private func itemSearchLeague() async throws -> String {
        do {
            let response = try await trade.leagues()
            if response.status == 200, let rows = response.json as? [String: Any],
               let result = rows["result"] as? [[String: Any]],
               let id = result.first?["id"] as? String, !id.isEmpty {
                return id
            }
            if response.status == 200, let rows = response.json as? [[String: Any]],
               let id = rows.first?["id"] as? String, !id.isEmpty {
                return id
            }
        } catch {
            AppLog.shared.write("trade2 league failed \(error.localizedDescription)")
        }
        return try await currency.currentLeague()
    }

    private func builtUsesDamage(item: ParsedItemResult, overrides: [String: Bool], matchMode: PriceMatchMode, highTierOnly: Bool) -> Bool {
        TradeQueryBuilder.build(item: item, overrides: overrides, weightedMode: "client", matchMode: matchMode, highTierOnly: highTierOnly).filters.contains { row in
            guard row.enabled else { return false }
            let ids = row.id.hasPrefix("count:") ? row.id.dropFirst(6).split(separator: ",").map(String.init) : [row.id]
            return ids.contains { TradeQueryBuilder.flatDamage[$0] != nil }
        }
    }

    private func failure(from response: HTTPResponse) -> PriceCheckFailure? {
        if response.status == 200 { return nil }
        if response.status == 429 {
            return PriceCheckFailure(kind: .rateLimited, needsLogin: false)
        }
        let message = errorMessage(response)
        let login = response.status == 401
            || response.status == 403
            || message.localizedCaseInsensitiveContains("log")
            || message.contains("登入")
        if login {
            return PriceCheckFailure(kind: .loginRequired(status: response.status, message: message), needsLogin: true)
        }
        return PriceCheckFailure(kind: .tradeSearchFailed(status: response.status, message: message), needsLogin: false)
    }

    private func isComplexQuery(_ response: HTTPResponse) -> Bool {
        let message = errorMessage(response).lowercased()
        return message.contains("complex") || message.contains("logging in") || message.contains("log in")
    }

    private func errorMessage(_ response: HTTPResponse) -> String {
        if let object = response.json as? [String: Any] {
            if let error = object["error"] as? [String: Any] {
                let message = (error["message"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let code = errorCode(error["code"])
                if !message.isEmpty, let code {
                    return "\(message) (code \(code))"
                }
                if !message.isEmpty { return message }
            } else if let message = object["error"] as? String, !message.isEmpty {
                return message
            }
            if let message = object["message"] as? String, !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return message
            }
        }
        let text = response.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? "" : String(text.prefix(180))
    }

    private func errorCode(_ value: Any?) -> Int? {
        if let code = PriceJSON.int(value) { return code }
        if let text = value as? String { return Int(text) }
        return nil
    }

    private func suggest(_ listings: [TradeListing]) -> PriceSuggestion? {
        let priced = listings.compactMap(\.price)
        guard !priced.isEmpty else { return nil }
        var counts: [String: Int] = [:]
        for price in priced {
            counts[price.currency, default: 0] += 1
        }
        guard let currency = counts.max(by: { $0.value < $1.value })?.key else { return nil }
        let same = priced.filter { $0.currency == currency }.map(\.amount).sorted()
        guard !same.isEmpty else { return nil }
        let median = same[same.count / 2]
        return PriceSuggestion(
            amount: median,
            currency: currency,
            sampleCount: same.count,
            fixture: false
        )
    }

    private func tradeURL(league: String, queryId: String) -> URL? {
        let encoded = HTTPSupport.encodePathComponent(league)
        return URL(string: "https://www.pathofexile.com/trade2/search/poe2/\(encoded)/\(queryId)")
    }
}
