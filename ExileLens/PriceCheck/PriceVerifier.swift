import Foundation

enum PriceVerifier {
    static var reportURL: URL {
        AppLog.shared.directory.appendingPathComponent("price-check.json")
    }

    @discardableResult
    static func run() -> Bool {
        var checks: [[String: Any]] = []
        var failed = false

        func record(_ name: String, _ ok: Bool, _ detail: String) {
            checks.append(["name": name, "ok": ok, "detail": detail])
            if !ok { failed = true }
            AppLog.shared.write("price verify \(name) \(ok ? "ok" : "FAIL") \(detail)")
        }

        let objectMods = TradeListingParser.parse(PriceFixture.objectOnlyPayload())
        record(
            "object-mods",
            objectMods.first?.mods.contains("Adds 16 to 34 Physical Damage") == true,
            objectMods.first?.mods.joined(separator: " | ") ?? "no listing"
        )

        let stringMods = TradeListingParser.parse(PriceFixture.stringOnlyPayload())
        record(
            "string-mods",
            stringMods.first?.mods.contains("Adds 20 to 40 Physical Damage") == true,
            stringMods.first?.mods.joined(separator: " | ") ?? "no listing"
        )

        let markup = TradeListingParser.modLines([
            ["description": "Adds 2 to 152 [Lightning|Lightning] Damage"],
        ]).map(\.text)
        record("markup", markup == ["Adds 2 to 152 Lightning Damage"], markup.joined(separator: " | "))

        guard let sample = Phase3Verifier.loadSample("zh-real-rare-mace") else {
            record("sample", false, "missing zh-real-rare-mace")
            write(checks, failed: true)
            return false
        }

        switch ItemParser.parseClipboard(sample) {
        case .failure(let error):
            let detail: String
            switch error {
            case .message(let message): detail = message
            }
            record("parse-mace", false, detail)
        case .success(let item):
            record("parse-mace", true, item.name)
            let built = TradeQueryBuilder.build(item: item, overrides: [:], weightedMode: "server", matchMode: .quick)
            let query = built.body["query"] as? [String: Any] ?? [:]
            record("quick-omits-base", query["type"] == nil, "type=\(query["type"] ?? "nil")")
            let looseQuery = (TradeQueryBuilder.build(item: item, overrides: [:], weightedMode: "client", matchMode: .loose).body["query"] as? [String: Any]) ?? [:]
            record("loose-omits-base", looseQuery["type"] == nil, "type=\(looseQuery["type"] ?? "nil")")
            let exactQuery = (TradeQueryBuilder.build(item: item, overrides: [:], weightedMode: "client", matchMode: .exact).body["query"] as? [String: Any]) ?? [:]
            record("exact-keeps-base", exactQuery["type"] as? String == "Strife Pick", "type=\(exactQuery["type"] ?? "nil")")
            let category = (((query["filters"] as? [String: Any])?["type_filters"] as? [String: Any])?["filters"] as? [String: Any])?["category"] as? [String: Any]
            record("category", category?["option"] as? String == "weapon.onemace", "category=\(category?["option"] ?? "nil")")

            var unmapped = item
            unmapped.category = "Rune Dagger Unmapped"
            let unmappedQuery = (TradeQueryBuilder.build(item: unmapped, overrides: [:], weightedMode: "client").body["query"] as? [String: Any]) ?? [:]
            record("unmapped-base", unmappedQuery["type"] as? String == "Strife Pick", "type=\(unmappedQuery["type"] ?? "nil")")

            var unidentified = item
            unidentified.isUnidentified = true
            let unidentifiedQuery = (TradeQueryBuilder.build(item: unidentified, overrides: [:], weightedMode: "client", matchMode: .quick).body["query"] as? [String: Any]) ?? [:]
            record("unidentified-base", unidentifiedQuery["type"] as? String == "Strife Pick", "type=\(unidentifiedQuery["type"] ?? "nil")")

            record("mace-query", true, "filters=\(built.filters.count)")

            if let reduced = item.modifiers.flatMap(\.stats).first(where: { $0.ref == "#% increased Attribute Requirements" }) {
                let text = ItemCheckStyle.statText(reduced)
                record("reduced-text", text == "減少30%能力值需求", text)
                let row = built.filters.first(where: { $0.title == text })
                record(
                    "reduced-search",
                    row?.searchMax != nil && row?.searchMin == nil && (row?.searchMax ?? 0) < 0,
                    "min=\(row?.searchMin.map { String($0) } ?? "nil") max=\(row?.searchMax.map { String($0) } ?? "nil")"
                )
            } else {
                record("reduced-text", false, "stat missing")
            }

            let listing = objectMods.first
            if let listing {
                let hits = ListingMatch.hits(for: item, listing: listing)
                record("match-count", hits.count == 6, "hits=\(hits.count)")
                let title = ItemTranslator.listingTitle(name: listing.itemName, baseType: listing.baseType)
                record("translate-title", title == "Amber Strike 鬥爭鎬", title)
                let translated = listing.modLines.map(ItemTranslator.modifierText)
                record("translate-physical", translated.contains("附加16至34物理傷害"), translated.joined(separator: " | "))
                record("translate-reduced", translated.contains("減少25%能力值需求"), translated.joined(separator: " | "))
                record("translate-grouped", translated.contains(where: { $0.contains("命中值") && $0.contains("112") }), translated.joined(separator: " | "))
                record("keep-rare-name", listing.name.contains("Amber Strike") && ItemTranslator.translatedItemName("Amber Strike") == nil, listing.name)
                let rows = ItemCompare.rows(item: item, listing: listing, filters: built.filters)
                let leftBlank = rows.contains { $0.left == nil && $0.right != nil }
                let rightBlank = rows.contains { $0.left != nil && $0.right == nil }
                record("blank-rows", leftBlank && rightBlank, "leftBlank=\(leftBlank) rightBlank=\(rightBlank)")
                let reduced = rows.first { $0.left?.text == "減少30%能力值需求" }
                record("reduced-arrow", reduced?.direction == .leftBetter, "direction=\(String(describing: reduced?.direction))")
                let crit = rows.first { $0.identity == "crit" }
                record("equal-no-arrow", crit?.direction == nil && crit?.left?.numeric == crit?.right?.numeric, "crit=\(String(describing: crit?.direction))")
                let priceArrow = rows.contains { $0.identity == "price" }
                record("no-price-arrow", !priceArrow, "price row absent")
                let physical = rows.first { $0.identity == "physical" }
                record(
                    "physical-arrow",
                    physical?.direction == .rightBetter,
                    "left=\(physical?.left?.numeric.map { String($0) } ?? "nil") right=\(physical?.right?.numeric.map { String($0) } ?? "nil") direction=\(String(describing: physical?.direction))"
                )
                record("req-level-label", rows.first { $0.identity == "req.level" }?.right?.text == "需求等級", rows.first { $0.identity == "req.level" }?.right?.text ?? "missing")
                let indexes = hits.values.map(\.lineIndex)
                record("match-unique-lines", Set(indexes).count == indexes.count, "lines=\(indexes)")
            } else {
                record("match-count", false, "no object listing")
            }

            let rangeValue = ListingMatch.comparableValue(in: "Adds 2 to 152 Lightning Damage")
            record("range-average", rangeValue == 77, "value=\(rangeValue.map { String($0) } ?? "nil")")
            let hyphenRange = ListingMatch.comparableValue(in: "132-168")
            record("hyphen-range", hyphenRange == 150, "value=\(hyphenRange.map { String($0) } ?? "nil")")
            let negativeRoll = ListingMatch.numbers(in: "-30")
            record("negative-roll", negativeRoll == [-30], "values=\(negativeRoll)")

            let duplicateListing = TradeListing(
                id: "dup",
                name: "dup",
                itemName: "dup",
                baseType: nil,
                rarity: nil,
                itemLevel: nil,
                price: nil,
                account: nil,
                listed: nil,
                properties: [],
                requirements: [],
                modLines: [TradeListingMod(text: "Adds 16 to 34 Physical Damage", hash: nil, tradeId: nil)]
            )
            var doubled = item
            if let physical = item.modifiers.first(where: { modifier in
                modifier.stats.contains(where: { $0.ref == "Adds # to # Physical Damage" })
            }) {
                doubled.modifiers.append(physical)
                let dupHits = ListingMatch.hits(for: doubled, listing: duplicateListing)
                record("no-double-match", dupHits.count == 1, "hits=\(dupHits.count)")
            } else {
                record("no-double-match", false, "physical stat missing")
            }
        }

        switch ItemParser.parseClipboard(attackDamageSample) {
        case .failure(let error):
            let detail: String
            switch error {
            case .message(let message): detail = message
            }
            record("weighted-parse", false, detail)
        case .success(let item):
            let built = TradeQueryBuilder.build(item: item, overrides: [:], weightedMode: "server", matchMode: .quick)
            let damageRows = built.filters.filter { TradeQueryBuilder.flatDamage[$0.id] != nil }
            let minsKept = !damageRows.isEmpty && damageRows.allSatisfy { ($0.searchMin ?? 0) > 0 }
            record("weighted-row-min", minsKept, damageRows.map { "\($0.id)=\($0.searchMin.map { String($0) } ?? "nil")" }.joined(separator: ","))
            let weightedMin = weightedMinimum(built.body)
            record("weighted-min", (weightedMin ?? 0) > 0, "min=\(weightedMin.map(String.init) ?? "nil")")
        }

        let crlf = sample.replacingOccurrences(of: "\n", with: "\r\n")
        switch ItemParser.parseClipboard(crlf) {
        case .success(let item):
            record("crlf", item.name == "凋落 之星", item.name)
        case .failure:
            record("crlf", false, "CRLF parse failed")
        }

        write(checks, failed: failed)
        return !failed
    }

    private static let attackDamageSample = """
    Item Class: Gloves
    Rarity: Rare
    Doom Grip
    Adherent Cuffs
    --------
    Item Level: 80
    --------
    { Prefix Modifier "Heavy" (Tier: 1) — Damage, Physical, Attack }
    Adds 10 to 20 Physical Damage to Attacks
    { Prefix Modifier "Burning" (Tier: 2) — Damage, Fire, Attack }
    Adds 4 to 8 Fire damage to Attacks
    """

    private static func weightedMinimum(_ body: [String: Any]) -> Int? {
        guard let query = body["query"] as? [String: Any],
              let stats = query["stats"] as? [[String: Any]] else { return nil }
        for group in stats where (group["type"] as? String) == "weight2" {
            if let value = group["value"] as? [String: Any] {
                return PriceJSON.int(value["min"])
            }
        }
        return nil
    }

    private static func write(_ checks: [[String: Any]], failed: Bool) {
        let report: [String: Any] = [
            "ok": !failed,
            "checks": checks,
        ]
        if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: reportURL)
        }
    }
}
