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
}
