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
            return (.failed(PriceCheckFailure(
                title: UIStrings.text(.exaltedUnitTitle),
                detail: UIStrings.text(.exaltedUnitDetail),
                needsLogin: false
            )), [])
        }

        return await search(item: item, overrides: overrides, matchMode: matchMode, highTierOnly: highTierOnly)
    }

    func search(body: [String: Any]) async -> PriceCheckPhase {
        do {
            let league = try await currency.currentLeague()
            return await listings(league: league, body: body, note: nil)
        } catch {
            return .failed(PriceCheckFailure(
                title: UIStrings.text(.priceCheckFailed),
                detail: error.localizedDescription,
                needsLogin: false
            ))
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
            let league = try await currency.currentLeague()
            var built = preview
            if builtUsesDamage(item: item, overrides: overrides, matchMode: matchMode, highTierOnly: highTierOnly) {
                let weighted = TradeQueryBuilder.build(item: item, overrides: overrides, weightedMode: "server", matchMode: matchMode, highTierOnly: highTierOnly)
                let weightedResponse = try await trade.search(league: league, query: weighted.body)
                if weightedResponse.status == 200 {
                    built = weighted
                    let phase = await listings(league: league, response: weightedResponse, note: built.note)
                    return (phase, built.filters)
                } else if isComplexQuery(weightedResponse) || weightedResponse.status == 400 {
                    built = preview
                } else {
                    built = weighted
                    let phase = await listings(league: league, response: weightedResponse, note: built.note)
                    return (phase, built.filters)
                }
            }
            let phase = await listings(league: league, body: built.body, note: built.note)
            return (phase, built.filters)
        } catch {
            return (.failed(PriceCheckFailure(
                title: UIStrings.text(.priceCheckFailed),
                detail: error.localizedDescription,
                needsLogin: false
            )), preview.filters)
        }
    }

    private func listings(league: String, body: [String: Any], note: String?) async -> PriceCheckPhase {
        do {
            let response = try await trade.search(league: league, query: body)
            return await listings(league: league, response: response, note: note)
        } catch {
            return .failed(PriceCheckFailure(
                title: UIStrings.text(.priceCheckFailed),
                detail: error.localizedDescription,
                needsLogin: false
            ))
        }
    }

    private func listings(league: String, response: HTTPResponse, note: String?) async -> PriceCheckPhase {
        if let failure = failure(from: response) {
            return .failed(failure)
        }
        guard let object = response.json as? [String: Any],
              let queryId = object["id"] as? String else {
            return .failed(PriceCheckFailure(
                title: UIStrings.text(.tradeNoQueryId),
                detail: UIStrings.text(.tradeNoQueryDetail),
                needsLogin: false
            ))
        }
        let total = PriceJSON.int(object["total"]) ?? 0
        let ids = (object["result"] as? [String]) ?? []
        if total == 0 || ids.isEmpty {
            return .listings(TradePriceResult(
                league: league,
                queryId: queryId,
                total: 0,
                listings: [],
                suggestion: nil,
                note: note,
                tradeURL: tradeURL(league: league, queryId: queryId)
            ))
        }
        do {
            let fetch = try await trade.fetch(ids: Array(ids.prefix(10)), queryId: queryId)
            if let failure = failure(from: fetch) {
                return .failed(failure)
            }
            let listings = TradeListingParser.parse(fetch.json)
            return .listings(TradePriceResult(
                league: league,
                queryId: queryId,
                total: total,
                listings: listings,
                suggestion: suggest(listings),
                note: note,
                tradeURL: tradeURL(league: league, queryId: queryId)
            ))
        } catch {
            return .failed(PriceCheckFailure(
                title: UIStrings.text(.priceCheckFailed),
                detail: error.localizedDescription,
                needsLogin: false
            ))
        }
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
            return PriceCheckFailure(title: UIStrings.text(.rateLimitedTitle), detail: UIStrings.text(.rateLimitedDetail), needsLogin: false)
        }
        let message = errorMessage(response)
        let login = response.status == 401
            || response.status == 403
            || message.localizedCaseInsensitiveContains("log")
            || message.contains("登入")
        if login {
            return PriceCheckFailure(
                title: UIStrings.text(.tradeLoginRequiredTitle),
                detail: UIStrings.format(.tradeLoginRequiredDetail, response.status, message),
                needsLogin: true
            )
        }
        return PriceCheckFailure(title: UIStrings.text(.tradeSearchFailed), detail: "HTTP \(response.status). \(message)", needsLogin: false)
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
        return text.isEmpty ? UIStrings.text(.noErrorDetail) : String(text.prefix(180))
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
            basis: UIStrings.format(.medianBasis, same.count, PriceFormat.currencyName(currency))
        )
    }

    private func tradeURL(league: String, queryId: String) -> URL? {
        let encoded = HTTPSupport.encodePathComponent(league)
        return URL(string: "https://www.pathofexile.com/trade2/search/poe2/\(encoded)/\(queryId)")
    }
}
