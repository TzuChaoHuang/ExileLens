import Foundation

struct BuiltTradeQuery {
    var body: [String: Any]
    var filters: [PriceFilterRow]
    var note: String?
    var usesWeightedDamage: Bool
}

enum TradeQueryBuilder {
    static let defaultLowerPercent = 15.0

    private static let categoryMap: [String: String] = [
        "Map": "map",
        "Waystone": "map.waystone",
        "Tablet": "map.tablet",
        "Amulet": "accessory.amulet",
        "Belt": "accessory.belt",
        "Ring": "accessory.ring",
        "Body Armour": "armour.chest",
        "Boots": "armour.boots",
        "Gloves": "armour.gloves",
        "Helmet": "armour.helmet",
        "Quiver": "armour.quiver",
        "Shield": "armour.shield",
        "Targe": "armour.targe",
        "CrestShield": "armour.crestshield",
        "Focus": "armour.focus",
        "Buckler": "armour.buckler",
        "Bow": "weapon.bow",
        "Claw": "weapon.claw",
        "Dagger": "weapon.dagger",
        "Rune Dagger": "weapon.runedagger",
        "One Hand Axe": "weapon.oneaxe",
        "One Hand Mace": "weapon.onemace",
        "One Hand Sword": "weapon.onesword",
        "Sceptre": "weapon.sceptre",
        "Staff": "weapon.staff",
        "Two Hand Axe": "weapon.twoaxe",
        "Two Hand Mace": "weapon.twomace",
        "Two Hand Sword": "weapon.twosword",
        "Wand": "weapon.wand",
        "Warstaff": "weapon.warstaff",
        "Crossbow": "weapon.crossbow",
        "Spear": "weapon.spear",
        "Flail": "weapon.flail",
        "Talisman": "weapon.talisman",
        "TrapTool": "weapon.trap",
        "Fishing Rod": "weapon.rod",
        "Jewel": "jewel",
        "Flask": "flask",
        "Charm": "flask.charm",
        "Relic": "sanctum.relic",
        "MapFragment": "map.fragment",
        "Active Skill Gem": "gem.activegem",
        "Support Skill Gem": "gem.supportgem",
        "MetaSkillGem": "gem.metagem",
        "Gem": "gem",
    ]

    private static let resistance: [String: (mult: Double, chaos: Bool)] = [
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

    static let flatDamage: [String: Double] = [
        "explicit.stat_3032590688": 1.33,
        "explicit.stat_1573130764": 1,
        "explicit.stat_4067062424": 1,
        "explicit.stat_1754445556": 1,
        "explicit.stat_674553446": 1,
    ]

    static func tradeTag(for item: ParsedItemResult) -> String? {
        record(for: item)?.raw["tradeTag"] as? String
    }

    static func englishName(for item: ParsedItemResult) -> String {
        record(for: item)?.refName ?? item.infoRef
    }

    static func pinsBaseType(item: ParsedItemResult, matchMode: PriceMatchMode, filters: [PriceFilterRow]? = nil) -> Bool {
        if matchMode == .exact { return true }
        if item.rarity != "Rare" { return true }
        if item.isUnidentified { return true }
        if item.category == "Tablet" || item.category == "Waystone" || item.category == "Map" { return true }
        guard let category = item.category, categoryMap[category] != nil else { return true }
        let rows = filters ?? filterRows(for: item, matchMode: matchMode)
        let searchable = rows.contains { row in
            row.modifierIndex != nil || row.id.hasPrefix("pseudo.") || row.id.hasPrefix("count:")
        }
        return !searchable
    }

    static func englishBase(for item: ParsedItemResult) -> String? {
        if item.infoNamespace == "UNIQUE" {
            if let base = item.baseType,
               let data = try? ParserDataStore.shared.languageData(item.language),
               let found = data.items(namespace: "ITEM", name: base, translated: true)?.first {
                return found.refName
            }
            return record(for: item)?.uniqueBase
        }
        return item.infoRef
    }

    static func build(
        item: ParsedItemResult,
        overrides: [String: Bool],
        weightedMode: String,
        matchMode: PriceMatchMode = .quick
    ) -> BuiltTradeQuery {
        var rows = filterRows(for: item, matchMode: matchMode)
        for index in rows.indices {
            if let enabled = overrides[rows[index].id] {
                rows[index].enabled = enabled
            }
        }

        var query: [String: Any] = [
            "status": ["option": "securable"],
        ]
        if item.rarity == "Unique" {
            query["name"] = englishName(for: item)
        }
        if pinsBaseType(item: item, matchMode: matchMode, filters: rows),
           let base = englishBase(for: item), !base.isEmpty {
            query["type"] = base
        }

        let category = item.category.flatMap { categoryMap[$0] }
        var typeFilters: [String: Any] = [:]
        if let category, category != "gem" {
            typeFilters["category"] = ["option": category]
        }
        if let rarity = tradeRarity(item.rarity) {
            typeFilters["rarity"] = ["option": rarity]
        }
        if matchMode == .exact, let itemLevel = item.itemLevel {
            typeFilters["ilvl"] = ["min": itemLevel]
        }
        if let quality = item.quality, quality > 20 {
            typeFilters["quality"] = ["min": quality]
        }

        var equipment: [String: Any] = [:]
        if let armour = item.armourAR, armour > 0 { equipment["ar"] = ["min": armour] }
        if let evasion = item.armourEV, evasion > 0 { equipment["ev"] = ["min": evasion] }
        if let shield = item.armourES, shield > 0 { equipment["es"] = ["min": shield] }

        var filters: [String: Any] = [:]
        if !typeFilters.isEmpty { filters["type_filters"] = ["filters": typeFilters] }
        if !equipment.isEmpty { filters["equipment_filters"] = ["filters": equipment] }
        if !filters.isEmpty { query["filters"] = filters }

        var stats: [[String: Any]] = []
        var andFilters: [[String: Any]] = []
        var damageFilters: [[String: Any]] = []
        var damageWeight = 0.0
        for row in rows where row.enabled {
            if flatDamage[row.id] != nil {
                damageFilters.append(["id": row.id])
                if let value = row.searchMin, let weight = flatDamage[row.id] {
                    damageWeight += value * weight
                }
                continue
            }
            if row.id.hasPrefix("count:") {
                let ids = row.id.dropFirst(6).split(separator: ",").map(String.init)
                var group: [[String: Any]] = []
                for id in ids {
                    var filter: [String: Any] = ["id": id]
                    if let value = boundValue(row) { filter["value"] = value }
                    group.append(filter)
                }
                if !group.isEmpty {
                    stats.append(["type": "count", "value": ["min": 1], "filters": group])
                }
                continue
            }
            var filter: [String: Any] = ["id": row.id]
            if let value = boundValue(row) {
                filter["value"] = value
            }
            andFilters.append(filter)
        }
        if !andFilters.isEmpty {
            stats.append(["type": "and", "filters": andFilters])
        }
        var usedWeighted = false
        if !damageFilters.isEmpty {
            if weightedMode == "server" {
                usedWeighted = true
                let weighted = damageFilters.map { filter -> [String: Any] in
                    let id = filter["id"] as? String ?? ""
                    return ["id": id, "value": ["weight": flatDamage[id] ?? 1]]
                }
                var weightedValue: [String: Any] = [:]
                if damageWeight > 0 {
                    weightedValue["min"] = Int(damageWeight.rounded())
                }
                stats.append([
                    "type": "weight2",
                    "value": weightedValue,
                    "filters": weighted,
                ])
            } else {
                stats.append(["type": "count", "value": ["min": 1], "filters": damageFilters])
            }
        }
        if !stats.isEmpty { query["stats"] = stats }

        var notes: [String] = []
        if !damageFilters.isEmpty && weightedMode != "server" {
            notes.append("附加傷害目前以「至少有一條」搜尋。加權總和需要交易市集登入。")
        }
        if item.category == "Waystone" || item.category == "Map" {
            notes.append("換界石只用品類與基底搜尋。")
        }

        return BuiltTradeQuery(
            body: ["query": query, "sort": ["price": "asc"]],
            filters: rows,
            note: notes.isEmpty ? nil : notes.joined(separator: " "),
            usesWeightedDamage: usedWeighted
        )
    }

    static func filterRows(for item: ParsedItemResult, matchMode: PriceMatchMode = .quick) -> [PriceFilterRow] {
        var rows: [PriceFilterRow] = []
        var resistanceTotal = 0.0
        var sawChaos = false
        var resistanceRows: [PriceFilterRow] = []

        for (modifierIndex, modifier) in item.modifiers.enumerated() {
            for (statIndex, stat) in modifier.stats.enumerated() {
                let ids = tradeIds(for: modifier, stat: stat)
                guard let primary = ids.first else { continue }
                let hash = primary.split(separator: ".").last.map(String.init) ?? primary
                let value = stat.roll?.value
                let title = ItemCheckStyle.statText(stat)
                let bound = searchBound(item: item, stat: stat, matchMode: matchMode)
                if let rule = resistance[hash], let value {
                    resistanceTotal += value * rule.mult
                    if rule.chaos { sawChaos = true }
                    resistanceRows.append(PriceFilterRow(
                        id: primary,
                        title: title,
                        searchMin: bound.min,
                        searchMax: bound.max,
                        enabled: false,
                        detail: "已併入總抗性",
                        modifierIndex: modifierIndex,
                        statIndex: statIndex
                    ))
                    continue
                }
                let grants = stat.ref.hasPrefix("Grants Skill")
                let rune = modifier.type == "rune" || modifier.type == "added-rune"
                let highTier = modifier.tier == nil || (modifier.tier ?? 99) <= 2
                let enabled = !grants && !rune && (matchMode == .exact || highTier)
                let id = ids.count > 1 ? "count:" + ids.joined(separator: ",") : primary
                let damageMin: Double?
                if flatDamage[primary] != nil {
                    damageMin = value.map { lowered(abs($0), percent: matchMode.lowerPercent) }
                } else {
                    damageMin = bound.min
                }
                rows.append(PriceFilterRow(
                    id: id,
                    title: title,
                    searchMin: damageMin,
                    searchMax: flatDamage[primary] != nil ? nil : bound.max,
                    enabled: enabled,
                    detail: rune ? "符文預設不搜尋" : (grants ? "技能詞綴預設不搜尋" : "搜尋範圍"),
                    modifierIndex: modifierIndex,
                    statIndex: statIndex
                ))
            }
        }

        if !resistanceRows.isEmpty {
            let total = resistanceTotal.rounded()
            rows.append(PriceFilterRow(
                id: "pseudo.pseudo_total_resistance",
                title: "總抗性 \(PriceFormat.amount(total))%",
                searchMin: lowered(total, percent: matchMode.lowerPercent),
                searchMax: nil,
                enabled: true,
                detail: "偽屬性總抗性",
                modifierIndex: nil,
                statIndex: nil
            ))
            if sawChaos {
                rows.append(PriceFilterRow(
                    id: "pseudo.pseudo_total_chaos_resistance",
                    title: "混沌抗性需存在",
                    searchMin: nil,
                    searchMax: nil,
                    enabled: true,
                    detail: "偽屬性",
                    modifierIndex: nil,
                    statIndex: nil
                ))
            }
            rows.append(contentsOf: resistanceRows)
        }
        return rows
    }

    static func better(for stat: ParsedStatLine) -> Int {
        (try? ParserDataStore.shared.languageData("en"))?.stat(ref: stat.ref)?.better ?? 1
    }

    private static func boundValue(_ row: PriceFilterRow) -> [String: Any]? {
        var value: [String: Any] = [:]
        if let min = row.searchMin { value["min"] = min }
        if let max = row.searchMax { value["max"] = max }
        return value.isEmpty ? nil : value
    }

    private static func tradeIds(for modifier: ParsedModifierLine, stat: ParsedStatLine) -> [String] {
        let type = modifier.type == "added-rune" ? "rune" : modifier.type
        var keys: [String]
        switch type {
        case "crafted":
            keys = modifier.stats.count > 1 ? ["crafted"] : ["explicit", "crafted"]
        case "desecrated", "fractured":
            keys = ["explicit", type]
        default:
            keys = [type, "explicit"]
        }
        var ids: [String] = []
        for key in keys {
            for id in stat.tradeIds[key] ?? [] where !ids.contains(id) {
                ids.append(id)
            }
        }
        return ids
    }

    private static func searchBound(
        item: ParsedItemResult,
        stat: ParsedStatLine,
        matchMode: PriceMatchMode
    ) -> (min: Double?, max: Double?) {
        guard let roll = stat.roll else { return (nil, nil) }
        let percent = matchMode.lowerPercent
        if better(for: stat) < 0 {
            if matchMode == .exact || percent == 0 {
                return (nil, roll.value)
            }
            return (nil, relaxedUpper(roll.value, percent: percent))
        }
        if matchMode == .exact {
            return (roll.value, nil)
        }
        if item.rarity == "Unique", roll.hasRange, roll.max > roll.min {
            let delta = (roll.max - roll.min) * (percent / 100)
            return (max(roll.min, min(roll.max, floor(roll.value - delta))), nil)
        }
        return (lowered(roll.value, percent: percent), nil)
    }

    private static func lowered(_ value: Double, percent: Double) -> Double {
        if value < 0 { return value }
        if percent <= 0 { return value }
        return max(0, (value * (1 - percent / 100)).rounded())
    }

    private static func relaxedUpper(_ value: Double, percent: Double) -> Double {
        if percent <= 0 { return value }
        if value < 0 {
            return value * (1 - percent / 100)
        }
        return value * (1 + percent / 100)
    }

    private static func tradeRarity(_ rarity: String?) -> String? {
        switch rarity {
        case "Normal": return "normal"
        case "Magic": return "magic"
        case "Rare": return "rare"
        case "Unique": return "unique"
        default: return nil
        }
    }

    private static func record(for item: ParsedItemResult) -> ItemRecord? {
        guard let data = try? ParserDataStore.shared.languageData("en") else { return nil }
        return data.items(namespace: item.infoNamespace, name: item.infoRef, translated: false)?.first
    }
}
