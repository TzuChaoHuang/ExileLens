import Foundation

enum CompareDirection: Equatable {
    case leftBetter
    case rightBetter
}

struct CompareSide: Equatable {
    var tier: String
    var text: String
    var value: String
    var bound: String
    var filterIds: [String]
    var enabled: Bool
    var numeric: Double?
    var betterHigh: Bool?
}

struct CompareRow: Equatable {
    var identity: String
    var left: CompareSide?
    var right: CompareSide?
    var direction: CompareDirection?
}

enum ItemCompare {
    static func rows(item: ParsedItemResult, listing: TradeListing, filters: [PriceFilterRow]) -> [CompareRow] {
        var rows: [CompareRow] = []
        rows.append(contentsOf: propertyRows(item: item, listing: listing))
        if let resistance = totalResistanceRow(item: item, listing: listing) {
            rows.append(resistance)
        }
        rows.append(contentsOf: modifierRows(item: item, listing: listing, filters: filters))
        return rows.map(withDirection)
    }

    static func direction(left: Double?, right: Double?, betterHigh: Bool?) -> CompareDirection? {
        guard let left, let right, let betterHigh, left != right else { return nil }
        let leftIsBetter = betterHigh ? left > right : left < right
        return leftIsBetter ? .leftBetter : .rightBetter
    }

    private static func withDirection(_ row: CompareRow) -> CompareRow {
        var row = row
        row.direction = direction(
            left: row.left?.numeric,
            right: row.right?.numeric,
            betterHigh: row.left?.betterHigh ?? row.right?.betterHigh
        )
        return row
    }

    private static func propertyRows(item: ParsedItemResult, listing: TradeListing) -> [CompareRow] {
        var left = leftProperties(item)
        var right = rightProperties(listing, item: item)
        var rows: [CompareRow] = []
        var usedRight = Set<String>()
        for property in left {
            let match = right.first { $0.identity == property.identity && !usedRight.contains($0.identity) }
            if let match { usedRight.insert(match.identity) }
            rows.append(CompareRow(identity: property.identity, left: property.side, right: match?.side, direction: nil))
        }
        for property in right where !usedRight.contains(property.identity) {
            rows.append(CompareRow(identity: property.identity, left: nil, right: property.side, direction: nil))
        }
        return rows
    }

    private static func totalResistanceRow(item: ParsedItemResult, listing: TradeListing) -> CompareRow? {
        let leftTotal = ResistanceMath.itemTotal(item)
        let rightTotal = ResistanceMath.listingTotal(listing)
        guard leftTotal != nil || rightTotal != nil else { return nil }
        let signedDifference: String
        if let leftTotal, let rightTotal, leftTotal != rightTotal {
            let delta = leftTotal - rightTotal
            signedDifference = delta > 0 ? "+\(ItemCheckStyle.format(delta))" : ItemCheckStyle.format(delta)
        } else {
            signedDifference = ""
        }
        let left = leftTotal.map { total in
            CompareSide(
                tier: UIStrings.text(.statPseudo),
                text: UIStrings.text(.totalResistance),
                value: "\(ItemCheckStyle.format(total))%",
                bound: signedDifference,
                filterIds: [],
                enabled: true,
                numeric: total,
                betterHigh: true
            )
        }
        let right = rightTotal.map { total in
            CompareSide(
                tier: UIStrings.text(.statPseudo),
                text: UIStrings.text(.totalResistance),
                value: "\(ItemCheckStyle.format(total))%",
                bound: "",
                filterIds: [],
                enabled: true,
                numeric: total,
                betterHigh: true
            )
        }
        return CompareRow(identity: "totalResistance", left: left, right: right, direction: nil)
    }

    private static func modifierRows(item: ParsedItemResult, listing: TradeListing, filters: [PriceFilterRow]) -> [CompareRow] {
        let hits = ListingMatch.hits(for: item, listing: listing)
        var used = Set<Int>()
        var rows: [CompareRow] = []
        for (modifierIndex, modifier) in item.modifiers.enumerated() {
            for (statIndex, stat) in modifier.stats.enumerated() {
                let key = "\(modifierIndex).\(statIndex)"
                let hit = hits[key]
                if let hit { used.insert(hit.lineIndex) }
                let filter = filterRow(filters, modifierIndex: modifierIndex, statIndex: statIndex)
                let left = CompareSide(
                    tier: ItemCheckStyle.tierLabel(modifier),
                    text: ItemTranslator.displayedStat(stat, clipboardLanguage: item.language),
                    value: leftValue(stat),
                    bound: boundText(filter),
                    filterIds: toggleIds(filters, modifierIndex: modifierIndex, statIndex: statIndex),
                    enabled: filter?.enabled ?? false,
                    numeric: ListingMatch.checkedValue(stat),
                    betterHigh: ItemTranslator.better(for: stat.ref) >= 0
                )
                let right: CompareSide?
                if let hit {
                    let mod = listing.modLines[hit.lineIndex]
                    right = CompareSide(
                        tier: ItemCheckStyle.listingTierLabel(mod, rarity: listing.rarity),
                        text: ItemTranslator.modifierText(mod),
                        value: rightValue(hit.value, ref: stat.ref),
                        bound: "",
                        filterIds: [],
                        enabled: true,
                        numeric: hit.value,
                        betterHigh: ItemTranslator.better(for: stat.ref) >= 0
                    )
                } else {
                    right = nil
                }
                rows.append(CompareRow(identity: "stat:\(stat.ref):\(modifierIndex):\(statIndex)", left: left, right: right, direction: nil))
            }
        }
        for (index, mod) in listing.modLines.enumerated() where !used.contains(index) {
            let resolved = ItemTranslator.resolve(mod)
            let ref = resolved?.ref
            rows.append(CompareRow(
                identity: "listing:\(ref ?? mod.text):\(index)",
                left: nil,
                right: CompareSide(
                    tier: ItemCheckStyle.listingTierLabel(mod, rarity: listing.rarity),
                    text: ItemTranslator.modifierText(mod),
                    value: rightValue(ref.flatMap { ListingMatch.canonicalValue(in: mod.text, ref: $0) } ?? ListingMatch.comparableValue(in: mod.text), ref: ref),
                    bound: "",
                    filterIds: [],
                    enabled: true,
                    numeric: ref.flatMap { ListingMatch.canonicalValue(in: mod.text, ref: $0) },
                    betterHigh: ref.map { ItemTranslator.better(for: $0) >= 0 }
                ),
                direction: nil
            ))
        }
        return rows
    }

    private static func leftProperties(_ item: ParsedItemResult) -> [(identity: String, side: CompareSide)] {
        var rows: [(String, CompareSide)] = []
        func add(_ identity: String, _ label: String, _ value: String) {
            rows.append((identity, CompareSide(
                tier: "",
                text: label,
                value: value,
                bound: "",
                filterIds: [],
                enabled: true,
                numeric: ListingMatch.comparableValue(in: value),
                betterHigh: PropertyIdentity.higherIsBetter(identity)
            )))
        }
        add("rarity", UIStrings.text(.rarity), ItemCheckStyle.rarityTitle(item.rarity))
        if let itemLevel = item.itemLevel {
            add("itemLevel", UIStrings.text(.itemLevel), String(itemLevel))
        }
        if let requires = item.requires {
            add("req.level", UIStrings.text(.requiredLevel), String(requires.level))
            if requires.str > 0 { add("req.str", UIStrings.text(.strength), String(requires.str)) }
            if requires.dex > 0 { add("req.dex", UIStrings.text(.dexterity), String(requires.dex)) }
            if requires.int > 0 { add("req.int", UIStrings.text(.intelligence), String(requires.int)) }
        }
        for property in ItemClipboardFacts.rows(from: item.rawText) {
            guard let identity = propertyIdentity(property.label, item: item),
                  identity != "itemLevel", identity != "quality" else { continue }
            add(identity, PropertyIdentity.label(identity), ItemClipboardFacts.displayedValue(property.value))
        }
        if let quality = item.quality {
            add("quality", UIStrings.text(.quality), "\(quality)%")
        }
        return rows
    }

    private static func rightProperties(_ listing: TradeListing, item: ParsedItemResult) -> [(identity: String, side: CompareSide)] {
        var rows: [(String, CompareSide)] = []
        func add(_ identity: String, _ label: String, _ value: String) {
            rows.append((identity, CompareSide(
                tier: "",
                text: label,
                value: value,
                bound: "",
                filterIds: [],
                enabled: true,
                numeric: ListingMatch.comparableValue(in: value),
                betterHigh: PropertyIdentity.higherIsBetter(identity)
            )))
        }
        if let rarity = listing.rarity {
            add("rarity", UIStrings.text(.rarity), ItemCheckStyle.rarityTitle(rarity))
        }
        if let itemLevel = listing.itemLevel {
            add("itemLevel", UIStrings.text(.itemLevel), String(itemLevel))
        }
        for fact in listing.requirements {
            let identity = PropertyIdentity.id(for: fact.label) ?? "req:\(fact.label)"
            add(identity, PropertyIdentity.id(for: fact.label) == nil ? ItemTranslator.requirementLabel(fact.label) : PropertyIdentity.label(identity), fact.value)
        }
        for fact in listing.properties {
            let identity = listingIdentity(fact.label, item: item)
            let label = identity.hasPrefix("prop:") ? ItemTranslator.propertyLabel(fact.label) : PropertyIdentity.label(identity)
            add(identity, label, ItemClipboardFacts.displayedValue(fact.value))
        }
        return rows
    }

    private static func propertyIdentity(_ label: String, item: ParsedItemResult) -> String? {
        if isGem(item), label == "Level" || label == "等級" { return "gemLevel" }
        if ItemClipboardFacts.accepts(label), label.hasPrefix("Quality") || label.hasPrefix("品質") { return "quality" }
        return PropertyIdentity.id(for: label)
    }

    private static func listingIdentity(_ label: String, item: ParsedItemResult) -> String {
        if isGem(item), label == "Level" || label == "等級" { return "gemLevel" }
        return PropertyIdentity.id(for: label) ?? "prop:\(label)"
    }

    private static func isGem(_ item: ParsedItemResult) -> Bool {
        item.category == "Gem" || item.category == "Support Gem" || item.category == "Meta Gem" || item.category == "UncutSkillGem"
    }

    private static func leftValue(_ stat: ParsedStatLine) -> String {
        if let roll = stat.roll, let range = ItemCheckStyle.rangeText(roll, matcher: stat.matcher) {
            return range
        }
        if let roll = stat.roll {
            return ItemCheckStyle.format(ItemCheckStyle.displayValue(roll.value, matcher: stat.matcher))
        }
        return ""
    }

    private static func rightValue(_ value: Double?, ref: String?) -> String {
        guard let value else { return "" }
        if let ref, ItemTranslator.better(for: ref) < 0 || value < 0 {
            return ItemCheckStyle.format(abs(value))
        }
        return ItemCheckStyle.format(value)
    }

    private static func filterRow(_ filters: [PriceFilterRow], modifierIndex: Int, statIndex: Int) -> PriceFilterRow? {
        filters.first(where: { $0.modifierIndex == modifierIndex && $0.statIndex == statIndex })
    }

    private static func toggleIds(_ filters: [PriceFilterRow], modifierIndex: Int, statIndex: Int) -> [String] {
        if let direct = filters.first(where: { $0.modifierIndex == modifierIndex && $0.statIndex == statIndex }) {
            return [direct.rowId]
        }
        return []
    }

    private static func boundText(_ filter: PriceFilterRow?) -> String {
        guard let filter else { return "" }
        if let max = filter.searchMax {
            if max < 0 { return "≥ \(PriceFormat.amount(abs(max)))" }
            return "≤ \(PriceFormat.amount(max))"
        }
        if let min = filter.searchMin {
            return "≥ \(PriceFormat.amount(min))"
        }
        return filter.enabled ? UIStrings.text(.present) : ""
    }
}
