import Foundation

enum ListingSimilarity: String {
    case highly
    case similar
    case other
}

struct ListingDamageTag: Equatable {
    var form: String
    var element: String
}

enum ListingMarket {
    static let pageSize = 10
    static let weaponDPSExponent = 2.5
    static let nudgeCap = 0.10

    static let attackFlat: [String: String] = [
        "stat_3032590688": "phys",
        "stat_1573130764": "fire",
        "stat_4067062424": "cold",
        "stat_1754445556": "lightning",
        "stat_674553446": "chaos",
    ]

    static func arranged(item: ParsedItemResult?, listings: [TradeListing]) -> [TradeListing] {
        let groups = grouped(item: item, listings: listings)
        if groups.highly.isEmpty && groups.similar.isEmpty {
            return groups.plain
        }
        return groups.highly + groups.similar
    }

    static func grouped(item: ParsedItemResult?, listings: [TradeListing]) -> (highly: [TradeListing], similar: [TradeListing], plain: [TradeListing]) {
        guard let item else { return ([], [], listings) }
        let profile = itemProfile(item)
        guard !profile.isEmpty else { return ([], [], listings) }
        var highly: [TradeListing] = []
        var similar: [TradeListing] = []
        var other: [TradeListing] = []
        for listing in listings {
            switch classify(profile, listingProfile(listing)) {
            case .highly: highly.append(listing)
            case .similar: similar.append(listing)
            case .other: other.append(listing)
            }
        }
        return (highly, similar + other, [])
    }

    static func suggestion(item: ParsedItemResult?, listings: [TradeListing], filters: [PriceFilterRow] = []) -> PriceSuggestion? {
        let groups = grouped(item: item, listings: listings)
        let top = !groups.highly.isEmpty ? groups.highly : (!groups.plain.isEmpty ? groups.plain : groups.similar)
        return floor(item: item, listings: top, filters: filters)
    }

    static func classify(_ item: [ListingDamageTag], _ candidate: [ListingDamageTag]) -> ListingSimilarity {
        let left = signature(item)
        let right = signature(candidate)
        if left.pattern == "none" && right.pattern == "none" { return .other }
        if left.hasPhys == right.hasPhys && left.pattern == right.pattern { return .highly }
        if left.count > 0 && right.count > 0 { return .similar }
        return .other
    }

    static func itemProfile(_ item: ParsedItemResult) -> [ListingDamageTag] {
        var tags: [ListingDamageTag] = []
        for modifier in item.modifiers {
            for stat in modifier.stats {
                if let tag = damageTag(ref: stat.ref, tradeIds: stat.tradeIds.values.flatMap { $0 }) {
                    tags.append(tag)
                }
            }
        }
        return tags
    }

    static func listingProfile(_ listing: TradeListing) -> [ListingDamageTag] {
        var tags: [ListingDamageTag] = []
        for mod in listing.modLines {
            if let tradeId = mod.tradeId, let element = attackFlat[ResistanceMath.hash(of: tradeId)] {
                tags.append(ListingDamageTag(form: "flat", element: element))
                continue
            }
            if let resolved = ItemTranslator.resolve(mod),
               let tag = damageTag(ref: resolved.ref, tradeIds: resolved.tradeIds.values.flatMap { $0 }) {
                tags.append(tag)
                continue
            }
            if let tag = percentTag(in: mod.text) {
                tags.append(tag)
            }
        }
        return tags
    }

    static func listedAge(_ indexed: String?) -> String? {
        guard let indexed, let date = isoDate(indexed) else { return nil }
        let seconds = max(0, Int(Date().timeIntervalSince(date)))
        if seconds < 60 { return UIStrings.format(.listedAgeSeconds, seconds) }
        if seconds < 3600 { return UIStrings.format(.listedAgeMinutes, seconds / 60) }
        if seconds < 86400 { return UIStrings.format(.listedAgeHours, seconds / 3600) }
        return UIStrings.format(.listedAgeDays, seconds / 86400)
    }

    private static func floor(item: ParsedItemResult?, listings: [TradeListing], filters: [PriceFilterRow]) -> PriceSuggestion? {
        let priced = listings.filter { $0.price != nil }
        guard let first = priced.first?.price else { return nil }
        let same = priced.filter { $0.price?.currency == first.currency }
        guard !same.isEmpty else { return nil }

        if let item, let myDPS = itemDPS(item, filters: filters) {
            let candidates = same.filter { ($0.extended["dps"] ?? 0) > 0 }
            if !candidates.isEmpty {
                var best: (implied: Double, listing: TradeListing)?
                for listing in candidates {
                    guard let price = listing.price, let their = listing.extended["dps"], their > 0 else { continue }
                    let implied = price.amount * pow(myDPS / their, weaponDPSExponent)
                    if best == nil || implied < best!.implied {
                        best = (implied, listing)
                    }
                }
                if let best {
                    return PriceSuggestion(
                        amount: roundAmount(best.implied),
                        currency: first.currency,
                        sampleCount: same.count,
                        fixture: false,
                        basisKind: .floor
                    )
                }
            }
        }

        let scored = same.compactMap { listing -> (listing: TradeListing, amount: Double, gap: Double)? in
            guard let amount = listing.price?.amount, let fit = fit(item: item, listing: listing, filters: filters) else { return nil }
            return (listing, amount, fit)
        }
        if !scored.isEmpty {
            let epsilon = 0.03
            let better = scored.filter { $0.gap >= -epsilon }.sorted { $0.amount < $1.amount }
            let worse = scored.filter { $0.gap < -epsilon }.sorted { $0.amount > $1.amount }
            let ceil = better.first
            let support = worse.first
            if let ceil, let support, ceil.amount > support.amount {
                let gapAbove = ceil.gap
                let gapBelow = abs(support.gap)
                let t = gapBelow / ((gapBelow + max(gapAbove, 0)) == 0 ? 1 : (gapBelow + max(gapAbove, 0)))
                let amount = support.amount + t * (ceil.amount - support.amount)
                return PriceSuggestion(amount: roundAmount(amount), currency: first.currency, sampleCount: same.count, fixture: false, basisKind: .floor)
            }
            if let ceil {
                let edge = min(nudgeCap, max(0, ceil.gap))
                return PriceSuggestion(amount: roundAmount(ceil.amount * (1 - edge)), currency: first.currency, sampleCount: same.count, fixture: false, basisKind: .floor)
            }
            if let support {
                let edge = min(nudgeCap, abs(support.gap))
                return PriceSuggestion(amount: roundAmount(support.amount * (1 + edge)), currency: first.currency, sampleCount: same.count, fixture: false, basisKind: .floor)
            }
        }

        let amounts = same.compactMap(\.price?.amount)
        let cheapest = Array(amounts.prefix(3))
        guard !cheapest.isEmpty else { return nil }
        return PriceSuggestion(
            amount: cheapest[(cheapest.count - 1) / 2],
            currency: first.currency,
            sampleCount: same.count,
            fixture: false,
            basisKind: .median
        )
    }

    private static func fit(item: ParsedItemResult?, listing: TradeListing, filters: [PriceFilterRow]) -> Double? {
        guard let item else { return nil }
        var dims: [(mine: Double, theirs: Double, weight: Double, relative: Double?)] = []
        for key in ["es", "ar", "ev", "ward", "dps", "pdps", "edps", "spirit", "block"] {
            guard let theirs = listing.extended[key], theirs > 0 else { continue }
            let mine = itemProperty(item, key: key, filters: filters)
            guard let mine, mine > 0 else { continue }
            dims.append((mine, theirs, 1, nil))
        }
        if let mine = ResistanceMath.itemTotal(item), let theirs = ResistanceMath.listingTotal(listing) {
            dims.append((mine, theirs, 1, nil))
        }
        if let sockets = item.socketCount, sockets > 0, listing.sockets > 0 {
            dims.append((Double(sockets), Double(listing.sockets), 1, Double(listing.sockets - sockets) * 0.08))
        }
        guard !dims.isEmpty else { return nil }
        var weight = 0.0
        var gap = 0.0
        for dim in dims {
            let relative = dim.relative ?? ((dim.theirs - dim.mine) / max(abs(dim.mine), 0.000_001))
            weight += dim.weight
            gap += relative * dim.weight
        }
        return gap / weight
    }

    private static func itemDPS(_ item: ParsedItemResult, filters: [PriceFilterRow]) -> Double? {
        if let row = filters.first(where: { $0.rowId == "equipment.dps" }), let value = row.searchMin, value > 0 {
            return value
        }
        let built = TradeQueryBuilder.filterRows(for: item)
        return built.first(where: { $0.rowId == "equipment.dps" })?.searchMin
    }

    private static func itemProperty(_ item: ParsedItemResult, key: String, filters: [PriceFilterRow]) -> Double? {
        if let row = filters.first(where: { $0.rowId == "equipment.\(key)" }), let value = row.searchMin {
            return value
        }
        switch key {
        case "ar": return item.armourAR.map(Double.init)
        case "ev": return item.armourEV.map(Double.init)
        case "es": return item.armourES.map(Double.init)
        case "ward": return item.armourRW.map(Double.init)
        case "block": return item.armourBLOCK.map(Double.init)
        default: return nil
        }
    }

    private static func signature(_ profile: [ListingDamageTag]) -> (hasPhys: Bool, pattern: String, count: Int) {
        let damage = profile.filter { !$0.form.isEmpty && !$0.element.isEmpty }
        let hasPhys = damage.contains { $0.element == "phys" }
        let percent = damage.filter { $0.form == "percent" }.map(\.element).sorted()
        let flat = damage.filter { $0.form == "flat" }.map(\.element).sorted()
        let pattern: String
        if damage.isEmpty {
            pattern = "none"
        } else if percent.isEmpty || flat.isEmpty {
            pattern = "single"
        } else {
            pattern = percent == flat ? "matched" : "mismatched"
        }
        return (hasPhys, pattern, damage.count)
    }

    private static func damageTag(ref: String, tradeIds: [String]) -> ListingDamageTag? {
        for tradeId in tradeIds {
            if let element = attackFlat[ResistanceMath.hash(of: tradeId)] {
                return ListingDamageTag(form: "flat", element: element)
            }
        }
        return percentTag(in: ref)
    }

    private static func percentTag(in text: String) -> ListingDamageTag? {
        let pattern = #"^#% increased (Physical|Fire|Cold|Lightning|Chaos) Damage$"#
        if let match = text.range(of: pattern, options: .regularExpression) {
            let value = String(text[match])
            if value.contains("Physical") { return ListingDamageTag(form: "percent", element: "phys") }
            if value.contains("Fire") { return ListingDamageTag(form: "percent", element: "fire") }
            if value.contains("Cold") { return ListingDamageTag(form: "percent", element: "cold") }
            if value.contains("Lightning") { return ListingDamageTag(form: "percent", element: "lightning") }
            if value.contains("Chaos") { return ListingDamageTag(form: "percent", element: "chaos") }
        }
        let listing = #"(\d+)% increased (Physical|Fire|Cold|Lightning|Chaos) Damage$"#
        if text.range(of: listing, options: .regularExpression) != nil {
            if text.contains("Physical") { return ListingDamageTag(form: "percent", element: "phys") }
            if text.contains("Fire") { return ListingDamageTag(form: "percent", element: "fire") }
            if text.contains("Cold") { return ListingDamageTag(form: "percent", element: "cold") }
            if text.contains("Lightning") { return ListingDamageTag(form: "percent", element: "lightning") }
            if text.contains("Chaos") { return ListingDamageTag(form: "percent", element: "chaos") }
        }
        return nil
    }

    private static func roundAmount(_ value: Double) -> Double {
        value >= 100 ? value.rounded() : (value * 10).rounded() / 10
    }

    private static func isoDate(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text)
    }
}
