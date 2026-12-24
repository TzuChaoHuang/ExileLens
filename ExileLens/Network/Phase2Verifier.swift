import Foundation

enum Phase2Verifier {
    static var reportURL: URL {
        AppLog.shared.directory.appendingPathComponent("phase2-network.json")
    }

    static func run() async -> [String: Any] {
        var report: [String: Any] = [
            "startedAt": isoNow(),
            "sessionCookiePresent": await MainActor.run { TradeSession.shared.sessionCookiePresent() },
            "sessionCookieNote": "POESESSID can be present on the sign-in page before login.",
        ]

        do {
            let data = try BundledDataStore.shared.verify()
            report["bundledData"] = [
                "ok": true,
                "overlayRepo": data.manifest.overlay.repo,
                "overlayCommit": data.manifest.overlay.commit,
                "overlayVersion": data.manifest.overlay.version,
                "ee2Repo": data.manifest.ee2.repo,
                "ee2Commit": data.manifest.ee2.commit,
                "ee2Languages": data.manifest.ee2.languages,
                "indexFormat": data.manifest.ee2.indexFormat,
                "indexReason": data.manifest.ee2.indexReason,
                "overlayFiles": data.overlayFiles,
                "chineseItemClass": data.chineseItemClass,
                "chineseRarity": data.chineseRarity,
                "wisdomScrollName": data.wisdomScrollName,
                "wisdomScrollRef": data.wisdomScrollRef,
                "wisdomScrollLine": data.wisdomScrollLine,
            ]
        } catch {
            report["bundledData"] = ["ok": false, "error": error.localizedDescription]
        }

        let scout = ScoutClient()
        let cx = CurrencyExchangeClient()
        let trade = Trade2Client()

        let leaguesResponse = await capture("poe2scout.leagues") { try await scout.leagues() }
        report["poe2scoutLeagues"] = leaguesResponse.record
        let league = currentLeague(from: leaguesResponse.response) ?? "Conquerors of Wraeclast"
        report["selectedLeague"] = league

        report["poe2scoutRealms"] = await capture("poe2scout.realms") { try await scout.realms() }.record
        report["poe2scoutCategories"] = await capture("poe2scout.categories") { try await scout.categories(league: league) }.record
        report["poe2scoutPrices"] = await capture("poe2scout.prices") { try await scout.currencies(league: league, category: "currency") }.record
        report["poe2scoutSnapshotPairs"] = await capture("poe2scout.snapshotPairs") { try await scout.snapshotPairs(league: league) }.record

        do {
            let recent = try await cx.recentSummary()
            report["currencyExchange"] = describe(
                name: "cx.summary",
                response: recent.response,
                extra: [
                    "hour": recent.hour,
                    "marketCount": cx.marketCount(recent.response),
                    "nextChangeId": (recent.response.json as? [String: Any])?["next_change_id"] as Any,
                    "topLevelKeys": topLevelKeys(recent.response.json),
                ]
            )
        } catch {
            report["currencyExchange"] = ["ok": false, "error": error.localizedDescription]
        }

        let tradeLeagues = await capture("trade2.leagues") { try await trade.leagues() }
        report["trade2Leagues"] = tradeLeagues.record

        let search = await capture("trade2.search") {
            try await trade.search(league: league, query: Trade2Client.defaultSearchQuery())
        }
        report["trade2Search"] = search.record

        if let searchJSON = search.response?.json as? [String: Any],
           let queryId = searchJSON["id"] as? String,
           let ids = searchJSON["result"] as? [String],
           !ids.isEmpty {
            report["trade2Fetch"] = await capture("trade2.fetch") {
                try await trade.fetch(ids: Array(ids.prefix(10)), queryId: queryId)
            }.record
        } else {
            report["trade2Fetch"] = [
                "ok": false,
                "skipped": true,
                "reason": "search did not return a query id and listing ids, so fetch was not called",
                "searchStatus": search.response?.status as Any,
            ]
        }

        report["trade2Exchange"] = await capture("trade2.exchange") {
            try await trade.exchange(league: league, have: "exalted", want: "divine")
        }.record

        report["trade2RateLimit"] = [
            "search": await TradeRateLimiter.shared.snapshot(policy: "trade-search-request-limit"),
            "fetch": await TradeRateLimiter.shared.snapshot(policy: "trade-fetch-request-limit"),
            "exchange": await TradeRateLimiter.shared.snapshot(policy: "trade-exchange-request-limit"),
            "leagues": await TradeRateLimiter.shared.snapshot(policy: "trade-data-request-limit"),
        ]
        report["webViewPage"] = await MainActor.run { TradeWebFetcher.shared.lastPageSummary }
        report["finishedAt"] = isoNow()
        report["sessionCookiePresentAfter"] = await MainActor.run { TradeSession.shared.sessionCookiePresent() }
        report["pathOfExileCookieNames"] = await MainActor.run { TradeSession.shared.pathOfExileCookieNames() }
        write(report)
        return report
    }

    static func summaryText(_ report: [String: Any]) -> String {
        let keys = [
            "bundledData",
            "poe2scoutLeagues",
            "poe2scoutRealms",
            "poe2scoutCategories",
            "poe2scoutPrices",
            "poe2scoutSnapshotPairs",
            "currencyExchange",
            "trade2Leagues",
            "trade2Search",
            "trade2Fetch",
            "trade2Exchange",
        ]
        var lines: [String] = [UIStrings.text(.networkSummaryTitle), UIStrings.format(.networkLeague, "\(report["selectedLeague"] ?? "")"), ""]
        for key in keys {
            guard let item = report[key] as? [String: Any] else { continue }
            let ok = (item["ok"] as? Bool) == true ? UIStrings.text(.checkSuccess) : UIStrings.text(.checkIncomplete)
            let status = item["status"].map { " HTTP \($0)" } ?? ""
            let detail = item["detail"] as? String ?? item["error"] as? String ?? item["reason"] as? String ?? ""
            lines.append("\(key)：\(ok)\(status) \(detail)")
        }
        lines.append("")
        lines.append(UIStrings.format(.checkLog, reportURL.path))
        return lines.joined(separator: "\n")
    }

    private static func capture(_ name: String, _ work: () async throws -> HTTPResponse) async -> (record: [String: Any], response: HTTPResponse?) {
        do {
            let response = try await work()
            return (describe(name: name, response: response), response)
        } catch {
            return (["ok": false, "name": name, "error": error.localizedDescription], nil)
        }
    }

    private static func describe(name: String, response: HTTPResponse, extra: [String: Any] = [:]) -> [String: Any] {
        var record: [String: Any] = [
            "name": name,
            "ok": response.status == 200,
            "status": response.status,
            "bytes": response.data.count,
            "url": response.url?.absoluteString ?? "",
            "topLevelKeys": topLevelKeys(response.json),
            "rateLimitPolicy": response.header("x-rate-limit-policy") ?? "",
            "rateLimitRules": response.header("x-rate-limit-ip") ?? "",
            "rateLimitState": response.header("x-rate-limit-ip-state") ?? "",
            "retryAfter": response.header("retry-after") ?? "",
            "cfMitigated": response.header("cf-mitigated") ?? "",
            "detail": detail(for: response),
            "bodyPreview": String(response.text.prefix(400)),
        ]
        for (key, value) in extra {
            record[key] = value
        }
        return record
    }

    private static func detail(for response: HTTPResponse) -> String {
        if let object = response.json as? [String: Any] {
            if let error = object["error"] as? [String: Any] {
                return "error \(error["code"] ?? "") \(error["message"] ?? "")"
            }
            if let result = object["result"] as? [Any] {
                let total = object["total"] ?? result.count
                return "result \(result.count) total \(total)"
            }
            if let items = object["Items"] as? [Any] {
                return "Items \(items.count) Total \(object["Total"] ?? items.count)"
            }
            if let markets = object["markets"] as? [Any] {
                return "markets \(markets.count)"
            }
            return "keys \(object.keys.sorted().joined(separator: ","))"
        }
        if let list = response.json as? [Any] {
            return "list \(list.count)"
        }
        return String(response.text.prefix(160))
    }

    private static func topLevelKeys(_ json: Any?) -> [String] {
        if let object = json as? [String: Any] {
            return object.keys.sorted()
        }
        if json is [Any] {
            return ["<array>"]
        }
        return []
    }

    private static func currentLeague(from response: HTTPResponse?) -> String? {
        guard let list = response?.json as? [[String: Any]] else { return nil }
        if let current = list.first(where: { ($0["IsCurrent"] as? Bool) == true && (($0["Value"] as? String)?.hasPrefix("HC ") == false) }) {
            return current["Value"] as? String
        }
        return list.first?["Value"] as? String
    }

    private static func write(_ report: [String: Any]) {
        guard JSONSerialization.isValidJSONObject(report),
              let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) else {
            return
        }
        try? data.write(to: reportURL, options: .atomic)
        AppLog.shared.write("phase2 verification wrote \(reportURL.path)")
    }

    private static func isoNow() -> String {
        ISO8601DateFormatter().string(from: Date())
    }
}
