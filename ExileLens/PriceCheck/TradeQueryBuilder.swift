import Foundation

struct BuiltTradeQuery {
    var body: [String: Any]
    var filters: [PriceFilterRow]
    var note: String?
    var usesWeightedDamage: Bool
}

enum TradeQueryBuilder {
    static let defaultLowerPercent = 10.0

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

    static func categoryId(for category: String) -> String? {
        categoryMap[category]
    }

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
            if let supplied = item.baseType, !supplied.isEmpty {
                return nil
            }
            return record(for: item)?.uniqueBase
        }
        return item.infoRef
    }

    static func build(
        item: ParsedItemResult,
        overrides: [String: Bool],
        weightedMode: String,
        matchMode: PriceMatchMode = .quick,
        highTierOnly: Bool = false
    ) -> BuiltTradeQuery {
        var rows = filterRows(for: item, matchMode: matchMode, highTierOnly: highTierOnly)
        for index in rows.indices {
            if let enabled = overrides[rows[index].rowId] {
                rows[index].enabled = enabled
            }
        }
        refreshResistanceAggregate(item: item, rows: &rows, matchMode: matchMode)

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
        var equipment: [String: Any] = [:]
        for row in rows where row.enabled {
            if row.id == "type.ilvl", let min = row.searchMin {
                typeFilters["ilvl"] = ["min": min]
            }
            if row.id == "type.quality", let min = row.searchMin {
                typeFilters["quality"] = ["min": min]
            }
            if row.id.hasPrefix("equipment."), let key = row.id.split(separator: ".").last, let min = row.searchMin {
                equipment[String(key)] = ["min": min]
            }
        }

        var filters: [String: Any] = [:]
        if !typeFilters.isEmpty { filters["type_filters"] = ["filters": typeFilters] }
        if !equipment.isEmpty { filters["equipment_filters"] = ["filters": equipment] }
        if !filters.isEmpty { query["filters"] = filters }

        var stats: [[String: Any]] = []
        var andFilters: [[String: Any]] = []
        var damageFilters: [[String: Any]] = []
        var damageWeight = 0.0
        var grouped: [String: PriceFilterRow] = [:]
        var groupedOrder: [String] = []
        for row in rows where row.enabled {
            if row.id.hasPrefix("equipment.") || row.id.hasPrefix("type.") { continue }
            if flatDamage[row.id] != nil {
                if grouped[row.id] == nil { groupedOrder.append(row.id) }
                grouped[row.id] = stricter(grouped[row.id], row)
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
            if grouped[row.id] == nil { groupedOrder.append(row.id) }
            grouped[row.id] = stricter(grouped[row.id], row)
        }
        for id in groupedOrder {
            guard let row = grouped[id] else { continue }
            if flatDamage[id] != nil {
                damageFilters.append(["id": id])
                if let value = row.searchMin, let weight = flatDamage[id] {
                    damageWeight += value * weight
                }
                continue
            }
            var filter: [String: Any] = ["id": id]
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
                if damageWeight > 0, let minimum = SafeNumber.exactInt(damageWeight.rounded()) {
                    weightedValue["min"] = minimum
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
            notes.append(UIStrings.text(.damageSearchNote))
        }
        if item.category == "Waystone" || item.category == "Map" {
            notes.append(UIStrings.text(.waystoneSearchNote))
        }

        return BuiltTradeQuery(
            body: ["query": query, "sort": ["price": "asc"]],
            filters: rows,
            note: notes.isEmpty ? nil : notes.joined(separator: " "),
            usesWeightedDamage: usedWeighted
        )
    }

    static func filterRows(for item: ParsedItemResult, matchMode: PriceMatchMode = .quick, highTierOnly: Bool = false) -> [PriceFilterRow] {
        var rows: [PriceFilterRow] = conditionRows(for: item, matchMode: matchMode)
        var resistanceTotal = 0.0
        var sawChaos = false
        var resistanceRows: [PriceFilterRow] = []

        for (modifierIndex, modifier) in item.modifiers.enumerated() {
            for (statIndex, stat) in modifier.stats.enumerated() {
                let ids = tradeIds(for: modifier, stat: stat)
                guard let primary = ids.first else { continue }
                let hash = primary.split(separator: ".").last.map(String.init) ?? primary
                let value = stat.roll?.value
                let title = ItemTranslator.displayedStat(stat, clipboardLanguage: item.language)
                let bound = searchBound(item: item, stat: stat, matchMode: matchMode)
                let grants = stat.ref.hasPrefix("Grants Skill")
                let rune = modifier.type == "rune" || modifier.type == "added-rune"
                let highTier = modifier.tier == nil || (modifier.tier ?? 99) <= 2
                let enabled = !grants && !rune && (!highTierOnly || highTier)
                if let rule = resistance[hash], let value {
                    if enabled {
                        resistanceTotal += value * rule.mult
                        if rule.chaos { sawChaos = true }
                    }
                    resistanceRows.append(PriceFilterRow(
                        id: primary,
                        rowId: "mod.\(modifierIndex).\(statIndex)",
                        title: title,
                        searchMin: bound.min,
                        searchMax: bound.max,
                        enabled: enabled,
                        detail: enabled ? UIStrings.text(.resistanceDetail) : (highTierOnly && !highTier ? UIStrings.text(.excludedHighTier) : UIStrings.text(.searchScope)),
                        modifierIndex: modifierIndex,
                        statIndex: statIndex
                    ))
                    continue
                }
                let id = ids.count > 1 ? "count:" + ids.joined(separator: ",") : primary
                let excludedDetail: String
                if rune {
                    excludedDetail = UIStrings.text(.excludedRune)
                } else if grants {
                    excludedDetail = UIStrings.text(.excludedSkill)
                } else if highTierOnly && !highTier {
                    excludedDetail = UIStrings.text(.excludedHighTier)
                } else {
                    excludedDetail = UIStrings.text(.searchScope)
                }
                let damageMin: Double?
                if flatDamage[primary] != nil {
                    damageMin = value.map { lowered(abs($0), percent: matchMode.lowerPercent) }
                } else {
                    damageMin = bound.min
                }
                rows.append(PriceFilterRow(
                    id: id,
                    rowId: "mod.\(modifierIndex).\(statIndex)",
                    title: title,
                    searchMin: damageMin,
                    searchMax: flatDamage[primary] != nil ? nil : bound.max,
                    enabled: enabled,
                    detail: excludedDetail,
                    modifierIndex: modifierIndex,
                    statIndex: statIndex
                ))
            }
        }

        if !resistanceRows.isEmpty {
            let total = resistanceTotal.rounded()
            rows.append(PriceFilterRow(
                id: "pseudo.pseudo_total_resistance",
                rowId: "pseudo.pseudo_total_resistance",
                title: "\(UIStrings.text(.calculatedResistance)) \(PriceFormat.amount(total))%",
                searchMin: lowered(total, percent: matchMode.lowerPercent),
                searchMax: nil,
                enabled: true,
                detail: UIStrings.text(.pseudoTotalResistanceDetail),
                modifierIndex: nil,
                statIndex: nil
            ))
            if sawChaos {
                rows.append(PriceFilterRow(
                    id: "pseudo.pseudo_total_chaos_resistance",
                    rowId: "pseudo.pseudo_total_chaos_resistance",
                    title: UIStrings.text(.chaosResistancePresent),
                    searchMin: nil,
                    searchMax: nil,
                    enabled: true,
                    detail: UIStrings.text(.pseudoDetail),
                    modifierIndex: nil,
                    statIndex: nil
                ))
            }
            rows.append(contentsOf: resistanceRows)
        }
        refreshResistanceAggregate(item: item, rows: &rows, matchMode: matchMode)
        return rows
    }

    static func isResistance(_ row: PriceFilterRow) -> Bool {
        let hash = row.id.split(separator: ".").last.map(String.init) ?? row.id
        return resistance[hash] != nil
    }

    private static func refreshResistanceAggregate(item: ParsedItemResult, rows: inout [PriceFilterRow], matchMode: PriceMatchMode) {
        var total = 0.0
        var sawChaos = false
        var contributors = 0
        for row in rows where isResistance(row) && row.enabled {
            guard let modifierIndex = row.modifierIndex, let statIndex = row.statIndex,
                  item.modifiers.indices.contains(modifierIndex),
                  item.modifiers[modifierIndex].stats.indices.contains(statIndex),
                  let value = item.modifiers[modifierIndex].stats[statIndex].roll?.value else { continue }
            let hash = row.id.split(separator: ".").last.map(String.init) ?? row.id
            guard let rule = resistance[hash] else { continue }
            total += value * rule.mult
            if rule.chaos { sawChaos = true }
            contributors += 1
        }
        if let index = rows.firstIndex(where: { $0.rowId == "pseudo.pseudo_total_resistance" }) {
            let rounded = total.rounded()
            rows[index].title = "\(UIStrings.text(.calculatedResistance)) \(PriceFormat.amount(rounded))%"
            rows[index].searchMin = contributors == 0 ? nil : lowered(rounded, percent: matchMode.lowerPercent)
            if contributors == 0 { rows[index].enabled = false }
        }
        if let index = rows.firstIndex(where: { $0.rowId == "pseudo.pseudo_total_chaos_resistance" }), !sawChaos {
            rows[index].enabled = false
        }
    }

    static func better(for stat: ParsedStatLine) -> Int {
        (try? ParserDataStore.shared.languageData("en"))?.stat(ref: stat.ref)?.better ?? 1
    }

    private static func conditionRows(for item: ParsedItemResult, matchMode: PriceMatchMode) -> [PriceFilterRow] {
        var rows: [PriceFilterRow] = []
        if let itemLevel = item.itemLevel {
            rows.append(PriceFilterRow(
                id: "type.ilvl",
                rowId: "type.ilvl",
                title: "\(UIStrings.text(.itemLevel)) \(itemLevel)",
                searchMin: Double(itemLevel),
                searchMax: nil,
                enabled: matchMode == .exact,
                detail: matchMode == .exact ? UIStrings.text(.itemLevelExactDetail) : UIStrings.text(.itemLevelDefaultDetail),
                modifierIndex: nil,
                statIndex: nil
            ))
        }
        if let quality = item.quality, quality > 0 {
            let enabled = matchMode == .exact || quality > 20
            rows.append(PriceFilterRow(
                id: "type.quality",
                rowId: "type.quality",
                title: "\(UIStrings.text(.quality)) \(quality)%",
                searchMin: Double(quality),
                searchMax: nil,
                enabled: enabled,
                detail: enabled ? UIStrings.text(.qualityFloorDetail) : UIStrings.text(.qualityDefaultDetail),
                modifierIndex: nil,
                statIndex: nil
            ))
        }
        if let armour = item.armourAR, armour > 0 {
            rows.append(equipmentRow(id: "ar", title: "\(UIStrings.text(.armourValue)) \(armour)", value: armour))
        }
        if let evasion = item.armourEV, evasion > 0 {
            rows.append(equipmentRow(id: "ev", title: "\(UIStrings.text(.evasionValue)) \(evasion)", value: evasion))
        }
        if let shield = item.armourES, shield > 0 {
            rows.append(equipmentRow(id: "es", title: "\(UIStrings.text(.energyShieldValue)) \(shield)", value: shield))
        }
        return rows
    }

    private static func equipmentRow(id: String, title: String, value: Int) -> PriceFilterRow {
        PriceFilterRow(
            id: "equipment.\(id)",
            rowId: "equipment.\(id)",
            title: title,
            searchMin: Double(value),
            searchMax: nil,
            enabled: true,
            detail: UIStrings.text(.equipmentValueDetail),
            modifierIndex: nil,
            statIndex: nil
        )
    }

    private static func stricter(_ current: PriceFilterRow?, _ next: PriceFilterRow) -> PriceFilterRow {
        guard var current else { return next }
        if let nextMin = next.searchMin {
            current.searchMin = max(current.searchMin ?? nextMin, nextMin)
        }
        if let nextMax = next.searchMax {
            current.searchMax = min(current.searchMax ?? nextMax, nextMax)
        }
        return current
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
                ids.append(qualifiedTradeId(id, option: stat.roll?.option))
            }
        }
        return ids
    }

    static func qualifiedTradeId(_ id: String, option: Double?) -> String {
        guard let option, let key = SafeNumber.exactInt(option.rounded()), abs(option - Double(key)) < 0.000_1 else { return id }
        if id.contains("|") { return id }
        let qualified = "\(id)|\(key)"
        return OfficialTradeData.hasStat(qualified) ? qualified : id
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
