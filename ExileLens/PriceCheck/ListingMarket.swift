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

    static let damageWeights: [String: Double] = [
        "phys": 1.33,
        "fire": 1,
        "cold": 1,
        "lightning": 1,
        "chaos": 1,
    ]

    private static let cacheLock = NSLock()
    private static var listingProfileCache: [String: [ListingDamageTag]] = [:]
    private static var groupedCache: [String: (highly: [TradeListing], similar: [TradeListing], plain: [TradeListing])] = [:]

    static func arranged(item: ParsedItemResult?, listings: [TradeListing], filters: [PriceFilterRow] = []) -> [TradeListing] {
        let groups = grouped(item: item, listings: listings, filters: filters)
        if groups.highly.isEmpty && groups.similar.isEmpty {
            return groups.plain
        }
        return groups.highly + groups.similar
    }

    static func grouped(item: ParsedItemResult?, listings: [TradeListing], filters: [PriceFilterRow] = []) -> (highly: [TradeListing], similar: [TradeListing], plain: [TradeListing]) {
        let key = groupedCacheKey(item: item, listings: listings, filters: filters)
        cacheLock.lock()
        let cached = groupedCache[key]
        cacheLock.unlock()
        if let cached { return cached }
        guard let item else {
            let plain = ([], [], listings)
            cacheLock.lock()
            groupedCache[key] = plain
            cacheLock.unlock()
            return plain
        }
        let profile = itemProfile(item, filters: filters)
        guard !profile.isEmpty else {
            let plain = ([], [], listings)
            cacheLock.lock()
            groupedCache[key] = plain
            cacheLock.unlock()
            return plain
        }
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
        let groups = (highly, similar + other, [TradeListing]())
        cacheLock.lock()
        groupedCache[key] = groups
        cacheLock.unlock()
        return groups
    }

    static func suggestion(item: ParsedItemResult?, listings: [TradeListing], filters: [PriceFilterRow] = []) -> PriceSuggestion? {
        let groups = grouped(item: item, listings: listings, filters: filters)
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

    static func itemProfile(_ item: ParsedItemResult, filters: [PriceFilterRow] = []) -> [ListingDamageTag] {
        let active = activeFilters(item: item, filters: filters)
        var tags: [ListingDamageTag] = []
        for row in active where row.enabled {
            guard let modifierIndex = row.modifierIndex, let statIndex = row.statIndex,
                  item.modifiers.indices.contains(modifierIndex),
                  item.modifiers[modifierIndex].stats.indices.contains(statIndex) else { continue }
            let modifier = item.modifiers[modifierIndex]
            if modifier.type == "rune" || modifier.type == "added-rune" { continue }
            let stat = modifier.stats[statIndex]
            if let tag = damageTag(ref: stat.ref, tradeIds: [row.id] + stat.tradeIds.values.flatMap { $0 }) {
                tags.append(tag)
            }
        }
        return tags
    }

    static func listingProfile(_ listing: TradeListing) -> [ListingDamageTag] {
        let key = listingCacheKey(listing)
        cacheLock.lock()
        let cached = listingProfileCache[key]
        cacheLock.unlock()
        if let cached { return cached }
        var tags: [ListingDamageTag] = []
        for mod in listing.modLines {
            if isRuneMod(mod) { continue }
            if let tradeId = mod.tradeId, let element = explicitAttackFlat(tradeId) {
                tags.append(ListingDamageTag(form: "flat", element: element))
                continue
            }
            if let resolved = ItemTranslator.resolve(mod),
               let tag = damageTag(ref: resolved.ref, tradeIds: resolved.tradeIds["explicit"] ?? []) {
                tags.append(tag)
                continue
            }
            if let tag = percentTag(in: mod.text) {
                tags.append(tag)
            }
        }
        cacheLock.lock()
        listingProfileCache[key] = tags
        cacheLock.unlock()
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

    static func weaponDPS(_ item: ParsedItemResult) -> Double? {
        TradeQueryBuilder.weaponDPS(item)
    }

    private static func floor(item: ParsedItemResult?, listings: [TradeListing], filters: [PriceFilterRow]) -> PriceSuggestion? {
        let priced = listings.filter { $0.price != nil }
        guard let first = priced.first?.price else { return nil }
        let same = priced.filter { $0.price?.currency == first.currency }
        guard !same.isEmpty else { return nil }

        if let item, let myDPS = weaponDPS(item), myDPS > 0 {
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
            sampleCount: cheapest.count,
            fixture: false,
            basisKind: .median
        )
    }

    private static func fit(item: ParsedItemResult?, listing: TradeListing, filters: [PriceFilterRow]) -> Double? {
        guard let item else { return nil }
        let active = activeFilters(item: item, filters: filters)
        var dims: [(relative: Double, weight: Double)] = []
        for key in ["es", "ar", "ev", "ward", "dps", "pdps", "edps", "spirit", "block"] {
            guard let row = active.first(where: { $0.rowId == "equipment.\(key)" && $0.enabled }),
                  let mine = row.searchMin, mine > 0,
                  let theirs = listing.extended[key], theirs > 0 else { continue }
            dims.append(((theirs - mine) / max(abs(mine), 0.000_001), 1))
        }
        if active.contains(where: { $0.rowId == "pseudo.pseudo_total_resistance" && $0.enabled }),
           let mine = ResistanceMath.itemTotal(item),
           let theirs = ResistanceMath.listingTotal(listing) {
            dims.append(((theirs - mine) / max(abs(mine), 0.000_001), 1))
        }
        if let mine = addedDamageTotal(item: item, filters: active),
           let theirs = listingDamageTotal(listing) {
            dims.append(((theirs - mine) / max(abs(mine), 0.000_001), 0.8))
        }
        if let sockets = item.socketCount, sockets > 0, listing.sockets > 0 {
            dims.append((Double(listing.sockets - sockets) * 0.08, 1))
        }
        guard !dims.isEmpty else { return nil }
        var weight = 0.0
        var gap = 0.0
        var dist = 0.0
        for dim in dims {
            weight += dim.weight
            gap += dim.relative * dim.weight
            dist += abs(dim.relative) * dim.weight
        }
        let miss = min(3, missingStrictCount(item: item, listing: listing, filters: active))
        return gap / weight - 0.04 * Double(miss)
    }

    private static func activeFilters(item: ParsedItemResult, filters: [PriceFilterRow]) -> [PriceFilterRow] {
        filters.isEmpty ? TradeQueryBuilder.filterRows(for: item) : filters
    }

    private static func addedDamageTotal(item: ParsedItemResult, filters: [PriceFilterRow]) -> Double? {
        var total = 0.0
        var any = false
        for row in filters where row.enabled {
            guard let modifierIndex = row.modifierIndex, let statIndex = row.statIndex,
                  item.modifiers.indices.contains(modifierIndex),
                  item.modifiers[modifierIndex].stats.indices.contains(statIndex) else { continue }
            let modifier = item.modifiers[modifierIndex]
            if modifier.type == "rune" || modifier.type == "added-rune" { continue }
            let stat = modifier.stats[statIndex]
            guard let tag = damageTag(ref: stat.ref, tradeIds: [row.id] + stat.tradeIds.values.flatMap { $0 }),
                  tag.form == "flat",
                  let value = stat.roll?.value else { continue }
            total += value * (damageWeights[tag.element] ?? 1)
            any = true
        }
        return any ? (total * 10).rounded() / 10 : nil
    }

    private static func listingDamageTotal(_ listing: TradeListing) -> Double? {
        var total = 0.0
        var any = false
        for mod in listing.modLines {
            if isRuneMod(mod) { continue }
            let tradeId = mod.tradeId ?? mod.hash.flatMap { TradeListingParser.tradeId(from: $0) }
            guard let tradeId, let element = explicitAttackFlat(tradeId) else { continue }
            guard let value = ListingMatch.comparableValue(in: mod.text) else { continue }
            total += value * (damageWeights[element] ?? 1)
            any = true
        }
        return any ? (total * 10).rounded() / 10 : nil
    }

    private static func missingStrictCount(item: ParsedItemResult, listing: TradeListing, filters: [PriceFilterRow]) -> Int {
        let hashes = Set(listing.modLines.compactMap { mod -> String? in
            if let tradeId = mod.tradeId { return ResistanceMath.hash(of: tradeId) }
            if let hash = mod.hash { return ResistanceMath.hash(of: hash) }
            return nil
        })
        let norms = Set(listing.modLines.map { normalized($0.text) })
        var missing = 0
        var seen = Set<String>()
        for row in filters where row.enabled && row.modifierIndex != nil && !row.id.hasPrefix("pseudo.") {
            if row.id.hasPrefix("count:") { continue }
            if TradeQueryBuilder.flatDamage[row.id] != nil { continue }
            if !seen.insert(row.id).inserted { continue }
            let hash = ResistanceMath.hash(of: row.id)
            if hashes.contains(hash) { continue }
            if norms.contains(normalized(row.title)) { continue }
            missing += 1
        }
        _ = item
        return missing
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
            if let element = explicitAttackFlat(tradeId) {
                return ListingDamageTag(form: "flat", element: element)
            }
        }
        return percentTag(in: ref)
    }

    private static func explicitAttackFlat(_ tradeId: String) -> String? {
        let bare = tradeId.split(separator: "|").first.map(String.init) ?? tradeId
        guard bare.hasPrefix("explicit.") else { return nil }
        return attackFlat[ResistanceMath.hash(of: bare)]
    }

    private static func isRuneMod(_ mod: TradeListingMod) -> Bool {
        if mod.kind == "rune" { return true }
        if let tradeId = mod.tradeId, tradeId.hasPrefix("rune.") || tradeId.hasPrefix("added-rune.") { return true }
        if let hash = mod.hash, hash.contains(".rune.") || hash.hasPrefix("rune.") { return true }
        return false
    }

    private static func listingCacheKey(_ listing: TradeListing) -> String {
        listing.id + "|" + listing.modLines.map { "\($0.kind ?? "")|\($0.tradeId ?? "")|\($0.text)" }.joined(separator: ";")
    }

    private static func groupedCacheKey(item: ParsedItemResult?, listings: [TradeListing], filters: [PriceFilterRow]) -> String {
        let itemKey = item.map { "\($0.rawText.hashValue)|\($0.category ?? "")" } ?? "none"
        let filterKey = filters.map { "\($0.rowId)=\($0.enabled)" }.joined(separator: ",")
        let listingKey = listings.map(listingCacheKey).joined(separator: ",")
        return "\(itemKey)#\(filterKey)#\(listingKey)"
    }

    private static func percentTag(in text: String) -> ListingDamageTag? {
        if text.range(of: #"^#% increased (Physical|Fire|Cold|Lightning|Chaos) Damage$"#, options: .regularExpression) != nil
            || text.range(of: #"(\d+)% increased (Physical|Fire|Cold|Lightning|Chaos) Damage$"#, options: .regularExpression) != nil {
            if text.contains("Physical") { return ListingDamageTag(form: "percent", element: "phys") }
            if text.contains("Fire") { return ListingDamageTag(form: "percent", element: "fire") }
            if text.contains("Cold") { return ListingDamageTag(form: "percent", element: "cold") }
            if text.contains("Lightning") { return ListingDamageTag(form: "percent", element: "lightning") }
            if text.contains("Chaos") { return ListingDamageTag(form: "percent", element: "chaos") }
        }
        return nil
    }

    private static func normalized(_ text: String) -> String {
        text.replacingOccurrences(of: #"[+-]?\d+(?:\.\d+)?"#, with: "#", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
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
