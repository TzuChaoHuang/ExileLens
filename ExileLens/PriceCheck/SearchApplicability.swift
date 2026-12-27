import Foundation

enum SearchApplicability {
    static func groups(for category: String?) -> [String] {
        guard let category, !category.isEmpty else {
            return ["type", "equipment", "requirements", "endgame", "misc", "trade"]
        }
        if category.hasPrefix("map") { return ["type", "endgame", "misc", "trade"] }
        if category.hasPrefix("weapon") || category.hasPrefix("armour") || category.hasPrefix("accessory") || category == "jewel" {
            return ["type", "equipment", "requirements", "misc", "trade"]
        }
        if category.hasPrefix("gem") { return ["type", "misc", "trade"] }
        return ["type", "misc", "trade"]
    }

    static func equipmentKeys(for category: String?) -> Set<String> {
        guard let category, !category.isEmpty else {
            return weaponKeys(crossbow: true, sceptre: true).union(armourKeys(block: true, spirit: true, focus: false))
        }
        if category == "weapon" || category == "weapon.onemelee" || category == "weapon.twomelee" || category == "weapon.ranged" || category == "weapon.caster" {
            let crossbow = category == "weapon" || category == "weapon.ranged"
            let sceptre = category == "weapon" || category == "weapon.caster"
            return weaponKeys(crossbow: crossbow, sceptre: sceptre)
        }
        if category.hasPrefix("weapon.") {
            return weaponKeys(crossbow: category == "weapon.crossbow", sceptre: category == "weapon.sceptre")
        }
        if category == "armour" {
            return armourKeys(block: true, spirit: true, focus: false)
        }
        if category == "armour.helmet" || category == "armour.gloves" || category == "armour.boots" || category == "armour.quiver" {
            return armourKeys(block: false, spirit: false, focus: false)
        }
        if category == "armour.chest" {
            return armourKeys(block: false, spirit: true, focus: false)
        }
        if category == "armour.focus" {
            return armourKeys(block: false, spirit: false, focus: true)
        }
        if category.hasPrefix("armour.") {
            return armourKeys(block: true, spirit: false, focus: false)
        }
        if category.hasPrefix("accessory") {
            return ["spirit", "rune_sockets", "total_augment_sockets"]
        }
        if category == "jewel" {
            return []
        }
        return []
    }

    static func miscNumberKeys(for category: String?) -> Set<String> {
        guard let category, !category.isEmpty else {
            return ["gem_level", "gem_sockets", "area_level", "stack_size", "sanctum_gold", "unidentified_tier"]
        }
        if category.hasPrefix("gem") { return ["gem_level", "gem_sockets"] }
        if category == "map.barya" { return ["sanctum_gold", "area_level"] }
        if category.hasPrefix("map") { return ["area_level"] }
        if category.hasPrefix("currency") || category == "card" { return ["stack_size"] }
        if category == "jewel" || category.hasPrefix("flask") || category.hasPrefix("weapon") || category.hasPrefix("armour") || category.hasPrefix("accessory") || category == "sanctum.relic" {
            return ["unidentified_tier"]
        }
        return []
    }

    static func miscFlagKeys(for category: String?) -> Set<String> {
        let equipment: Set<String> = [
            "identified", "fractured_item", "corrupted", "sanctified", "twice_corrupted",
            "mutated", "veiled", "desecrated", "crafted", "foreseeing", "mirrored",
        ]
        guard let category, !category.isEmpty else {
            return equipment.union(["corrupted"])
        }
        if category.hasPrefix("gem") { return ["corrupted"] }
        if category.hasPrefix("map") || category.hasPrefix("currency") || category == "card" { return ["corrupted"] }
        return equipment
    }

    private static func weaponKeys(crossbow: Bool, sceptre: Bool) -> Set<String> {
        var keys: Set<String> = ["damage", "aps", "crit", "dps", "pdps", "edps", "rune_sockets", "total_augment_sockets"]
        if crossbow { keys.insert("reload_time") }
        if sceptre { keys.insert("spirit") }
        return keys
    }

    private static func armourKeys(block: Bool, spirit: Bool, focus: Bool) -> Set<String> {
        var keys: Set<String> = focus ? ["es", "rune_sockets", "total_augment_sockets"] : ["ar", "ev", "es", "ward", "rune_sockets", "total_augment_sockets"]
        if block { keys.insert("block") }
        if spirit { keys.insert("spirit") }
        return keys
    }
}

enum ResistanceMath {
    static let rules: [String: (mult: Double, chaos: Bool)] = [
        "stat_2923486259": (1, true),
        "stat_3372524247": (1, false),
        "stat_4220027924": (1, false),
        "stat_1671376347": (1, false),
        "stat_2901986750": (3, false),
        "stat_2915988346": (2, false),
        "stat_3441501978": (2, false),
        "stat_4277795662": (2, false),
        "stat_378817135": (2, true),
        "stat_3393628375": (2, true),
        "stat_3465022881": (2, true),
    ]

    static func hash(of tradeId: String) -> String {
        let bare = tradeId.split(separator: "|").first.map(String.init) ?? tradeId
        return bare.split(separator: ".").last.map(String.init) ?? bare
    }

    static func isResistance(_ tradeId: String) -> Bool {
        rules[hash(of: tradeId)] != nil
    }

    static func contribution(tradeId: String, minimum: Double?) -> Double {
        guard let minimum, let rule = rules[hash(of: tradeId)] else { return 0 }
        return minimum * rule.mult
    }

    static func effectiveValue(roll: ParsedRoll, modifier: ParsedModifierLine) -> Double {
        guard let incr = modifier.rollIncr, !roll.unscalable else { return roll.value }
        return increased(roll.value, incr, roll.dp)
    }

    static func itemTotal(_ item: ParsedItemResult) -> Double? {
        var total = 0.0
        var any = false
        for modifier in item.modifiers {
            if modifier.type == "rune" || modifier.type == "added-rune" { continue }
            for stat in modifier.stats {
                guard let rule = rule(for: stat), let roll = stat.roll else { continue }
                total += effectiveValue(roll: roll, modifier: modifier) * rule.mult
                any = true
            }
        }
        return any ? total.rounded() : nil
    }

    static func searchTotal(item: ParsedItemResult, filters: [PriceFilterRow]) -> Double? {
        var total = 0.0
        var any = false
        var sawResistance = false
        for row in filters where TradeQueryBuilder.isResistance(row) {
            sawResistance = true
            if row.detail == UIStrings.text(.excludedHighTier) { continue }
            guard let modifierIndex = row.modifierIndex, let statIndex = row.statIndex,
                  item.modifiers.indices.contains(modifierIndex),
                  item.modifiers[modifierIndex].stats.indices.contains(statIndex),
                  let roll = item.modifiers[modifierIndex].stats[statIndex].roll,
                  let rule = rules[hash(of: row.id)] else { continue }
            let modifier = item.modifiers[modifierIndex]
            if modifier.type == "rune" || modifier.type == "added-rune" { continue }
            total += effectiveValue(roll: roll, modifier: modifier) * rule.mult
            any = true
        }
        if any { return total.rounded() }
        return sawResistance ? 0 : nil
    }

    static func listingTotal(_ listing: TradeListing) -> Double? {
        var total = 0.0
        var any = false
        for mod in listing.modLines {
            if mod.kind == "rune" { continue }
            guard let rule = listingRule(mod), let value = ListingMatch.comparableValue(in: mod.text) else { continue }
            total += value * rule.mult
            any = true
        }
        return any ? total.rounded() : nil
    }

    static func rule(for stat: ParsedStatLine) -> (mult: Double, chaos: Bool)? {
        for tradeId in stat.tradeIds.values.flatMap({ $0 }) {
            if let rule = rules[hash(of: tradeId)] { return rule }
        }
        return nil
    }

    private static func listingRule(_ mod: TradeListingMod) -> (mult: Double, chaos: Bool)? {
        if let tradeId = mod.tradeId, let rule = rules[hash(of: tradeId)] { return rule }
        if let hash = mod.hash, let rule = rules[Self.hash(of: hash)] { return rule }
        guard let stat = ItemTranslator.resolve(mod) else { return nil }
        for tradeId in stat.tradeIds.values.flatMap({ $0 }) {
            if let rule = rules[hash(of: tradeId)] { return rule }
        }
        return nil
    }

    private static func increased(_ value: Double, _ percent: Double, _ dp: Bool) -> Double {
        let result = value + (value * percent) / 100
        let rounding = pow(10.0, dp ? 2.0 : 0.0)
        let scaled = (result + Double.ulpOfOne) * rounding
        return trunc(scaled) / rounding
    }
}
