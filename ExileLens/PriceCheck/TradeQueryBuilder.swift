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

    static func categoryId(for category: String) -> String? {
        categoryMap[category]
    }

    static func tradeTag(for item: ParsedItemResult) -> String? {
        record(for: item)?.raw["tradeTag"] as? String
    }

    static func englishName(for item: ParsedItemResult) -> String {
        record(for: item)?.refName ?? item.infoRef
    }

    static func unidentifiedUniqueName(for item: ParsedItemResult) -> String? {
        guard item.isUnidentified, item.rarity == "Unique" else { return nil }
        guard let base = englishBase(for: item), !base.isEmpty else { return nil }
        guard let data = try? ParserDataStore.shared.languageData("en") else { return nil }
        var names: [String] = []
        var seen = Set<String>()
        for record in data.items where record.namespace == "UNIQUE" && record.uniqueBase == base {
            let ref = record.refName.isEmpty ? record.name : record.refName
            if seen.insert(ref).inserted {
                names.append(ref)
            }
        }
        return names.count == 1 ? names[0] : nil
    }

    static func pinsBaseType(item: ParsedItemResult, matchMode: PriceMatchMode, filters: [PriceFilterRow]? = nil) -> Bool {
        if matchMode == .exact { return true }
        if item.isUnidentified { return true }
        if item.category == "Tablet" || isTablet(item) { return true }
        if isGem(item) { return true }
        if item.category == "Map", !isWaystone(item) { return true }
        guard let category = item.category, categoryMap[category] != nil else { return true }
        let rows = filters ?? filterRows(for: item, matchMode: matchMode)
        let searchable = rows.contains { row in
            row.modifierIndex != nil
                || row.id.hasPrefix("pseudo.")
                || row.id.hasPrefix("count:")
                || row.id.hasPrefix("equipment.")
                || row.id.hasPrefix("map.")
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
            if item.isUnidentified {
                if let resolved = unidentifiedUniqueName(for: item) {
                    query["name"] = resolved
                }
            } else {
                query["name"] = englishName(for: item)
            }
        }
        if pinsBaseType(item: item, matchMode: matchMode, filters: rows),
           let base = englishBase(for: item), !base.isEmpty {
            query["type"] = base
        }

        let category = tradeCategory(for: item)
        var typeFilters: [String: Any] = [:]
        if let category, category != "gem" {
            typeFilters["category"] = ["option": category]
        }
        if let rarity = tradeRarity(item.rarity) {
            typeFilters["rarity"] = ["option": rarity]
        }
        var equipment: [String: Any] = [:]
        var mapFilters: [String: Any] = [:]
        var miscFilters: [String: Any] = [:]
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
            if row.id.hasPrefix("map."), let key = row.id.split(separator: ".").last, let min = row.searchMin {
                mapFilters[String(key)] = ["min": min]
            }
            if row.id == "misc.gem_level", let min = row.searchMin {
                var range: [String: Any] = ["min": min]
                if let max = row.searchMax { range["max"] = max }
                miscFilters["gem_level"] = range
            }
            if row.id == "misc.identified" {
                miscFilters["identified"] = ["option": "false"]
            }
            if row.id == "misc.corrupted" {
                miscFilters["corrupted"] = ["option": "false"]
            }
            if row.id == "misc.unidentified_tier", let min = row.searchMin {
                miscFilters["unidentified_tier"] = ["min": min, "max": row.searchMax ?? min]
            }
        }

        var filters: [String: Any] = [:]
        if !typeFilters.isEmpty { filters["type_filters"] = ["filters": typeFilters] }
        if !equipment.isEmpty { filters["equipment_filters"] = ["filters": equipment] }
        if !mapFilters.isEmpty { filters["map_filters"] = ["filters": mapFilters] }
        if !miscFilters.isEmpty { filters["misc_filters"] = ["filters": miscFilters] }
        if !filters.isEmpty { query["filters"] = filters }

        var stats: [[String: Any]] = []
        var andFilters: [[String: Any]] = []
        var damageFilters: [[String: Any]] = []
        var damageWeight = 0.0
        var grouped: [String: PriceFilterRow] = [:]
        var groupedOrder: [String] = []
        for row in rows where row.enabled {
            if row.id.hasPrefix("equipment.") || row.id.hasPrefix("type.") || row.id.hasPrefix("map.") || row.id.hasPrefix("misc.") { continue }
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
        if isWaystone(item) {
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
                let recipeOff = defaultOffRecipe(item: item, ref: stat.ref)
                let fixedUnique = item.rarity == "Unique"
                    && uniqueRangesKnown(item)
                    && stat.roll != nil
                    && stat.roll?.min == stat.roll?.max
                    && !isOptionStat(stat)
                let waystoneOrGem = isWaystone(item) || isGem(item)
                let enabled = !grants && !rune && !recipeOff && !fixedUnique && !waystoneOrGem && (!highTierOnly || highTier)
                if let rule = resistance[hash], let roll = stat.roll, !rune {
                    let effective = ResistanceMath.effectiveValue(roll: roll, modifier: modifier)
                    if enabled {
                        resistanceTotal += effective * rule.mult
                    }
                    if rule.chaos { sawChaos = true }
                    resistanceRows.append(PriceFilterRow(
                        id: primary,
                        rowId: "mod.\(modifierIndex).\(statIndex)",
                        title: title,
                        searchMin: bound.min,
                        searchMax: bound.max,
                        enabled: false,
                        detail: highTierOnly && !highTier ? UIStrings.text(.excludedHighTier) : UIStrings.text(.resistanceDetail),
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
        for row in rows where isResistance(row) && row.detail != UIStrings.text(.excludedHighTier) {
            guard let modifierIndex = row.modifierIndex, let statIndex = row.statIndex,
                  item.modifiers.indices.contains(modifierIndex),
                  item.modifiers[modifierIndex].stats.indices.contains(statIndex),
                  let roll = item.modifiers[modifierIndex].stats[statIndex].roll else { continue }
            let modifier = item.modifiers[modifierIndex]
            if modifier.type == "rune" || modifier.type == "added-rune" { continue }
            let hash = row.id.split(separator: ".").last.map(String.init) ?? row.id
            guard let rule = resistance[hash] else { continue }
            total += ResistanceMath.effectiveValue(roll: roll, modifier: modifier) * rule.mult
            if rule.chaos { sawChaos = true }
            contributors += 1
        }
        if let index = rows.firstIndex(where: { $0.rowId == "pseudo.pseudo_total_resistance" }) {
            let rounded = total.rounded()
            rows[index].title = "\(UIStrings.text(.calculatedResistance)) \(PriceFormat.amount(rounded))%"
            rows[index].searchMin = contributors == 0 ? nil : lowered(rounded, percent: matchMode.lowerPercent)
            if contributors == 0 { rows[index].enabled = false }
        }
        if sawChaos, rows.firstIndex(where: { $0.rowId == "pseudo.pseudo_total_chaos_resistance" }) == nil,
           let totalIndex = rows.firstIndex(where: { $0.rowId == "pseudo.pseudo_total_resistance" }) {
            rows.insert(
                PriceFilterRow(
                    id: "pseudo.pseudo_total_chaos_resistance",
                    rowId: "pseudo.pseudo_total_chaos_resistance",
                    title: UIStrings.text(.chaosResistancePresent),
                    searchMin: nil,
                    searchMax: nil,
                    enabled: true,
                    detail: UIStrings.text(.pseudoDetail),
                    modifierIndex: nil,
                    statIndex: nil
                ),
                at: totalIndex + 1
            )
        }
        if let index = rows.firstIndex(where: { $0.rowId == "pseudo.pseudo_total_chaos_resistance" }), !sawChaos {
            rows[index].enabled = false
        }
    }

    static func weaponDPS(_ item: ParsedItemResult) -> Double? {
        guard item.rarity != "Unique" else { return nil }
        let category = item.category.flatMap { categoryMap[$0] } ?? ""
        guard category.hasPrefix("weapon.") else { return nil }
        let aps = clipboardNumber(item, identities: ["aps"]) ?? 0
        guard aps > 0 else { return nil }
        let physHit = weaponPhysicalHit(item)
        let elementalHit = averageDamage(item, identities: ["elemental"]) ?? elementalSum(item)
        let dps = (physHit + elementalHit) * aps
        return dps > 0 ? (dps * 10).rounded() / 10 : nil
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
                enabled: true,
                detail: matchMode == .exact ? UIStrings.text(.itemLevelExactDetail) : UIStrings.text(.itemLevelDefaultDetail),
                modifierIndex: nil,
                statIndex: nil
            ))
        }
        if let quality = item.quality, quality > 0 {
            rows.append(PriceFilterRow(
                id: "type.quality",
                rowId: "type.quality",
                title: "\(UIStrings.text(.quality)) \(quality)%",
                searchMin: Double(quality),
                searchMax: nil,
                enabled: true,
                detail: UIStrings.text(.qualityFloorDetail),
                modifierIndex: nil,
                statIndex: nil
            ))
        }
        if let armour = item.armourAR, armour > 0 {
            let value = scaledEquipment(Double(armour), item: item, defence: .armour)
            rows.append(equipmentRow(id: "ar", title: "\(UIStrings.text(.armourValue)) \(value)", value: value, item: item, matchMode: matchMode))
        }
        if let evasion = item.armourEV, evasion > 0 {
            let value = scaledEquipment(Double(evasion), item: item, defence: .evasion)
            rows.append(equipmentRow(id: "ev", title: "\(UIStrings.text(.evasionValue)) \(value)", value: value, item: item, matchMode: matchMode))
        }
        if let shield = item.armourES, shield > 0 {
            let value = scaledEquipment(Double(shield), item: item, defence: .energyShield)
            rows.append(equipmentRow(id: "es", title: "\(UIStrings.text(.energyShieldValue)) \(value)", value: value, item: item, matchMode: matchMode))
        }
        if let ward = item.armourRW, ward > 0 {
            rows.append(equipmentRow(id: "ward", title: "\(PropertyIdentity.label("ward")) \(ward)", value: ward, item: item, matchMode: matchMode))
        }
        if let block = item.armourBLOCK, block > 0 {
            rows.append(equipmentRow(id: "block", title: "\(PropertyIdentity.label("block")) \(block)", value: block, item: item, matchMode: matchMode))
        }
        if let spirit = clipboardNumber(item, identities: ["spirit"]), spirit > 0 {
            rows.append(equipmentRow(id: "spirit", title: "\(PropertyIdentity.label("spirit")) \(Int(spirit.rounded()))", value: Int(spirit.rounded()), item: item, matchMode: matchMode))
        }
        appendWeaponRows(item: item, matchMode: matchMode, rows: &rows)
        appendWaystoneRows(item: item, matchMode: matchMode, rows: &rows)
        appendSocketRow(item: item, rows: &rows)
        if let gemLevel = item.gemLevel {
            rows.append(PriceFilterRow(
                id: "misc.gem_level",
                rowId: "misc.gem_level",
                title: "\(PropertyIdentity.label("gemLevel")) \(gemLevel)",
                searchMin: Double(gemLevel),
                searchMax: Double(gemLevel),
                enabled: true,
                detail: UIStrings.text(.searchScope),
                modifierIndex: nil,
                statIndex: nil
            ))
        }
        if item.isUnidentified {
            rows.append(PriceFilterRow(
                id: "misc.identified",
                rowId: "misc.identified",
                title: UIStrings.text(.rarity),
                searchMin: nil,
                searchMax: nil,
                enabled: true,
                detail: UIStrings.text(.searchScope),
                modifierIndex: nil,
                statIndex: nil
            ))
            if let tier = item.unidentifiedTier, tier >= 5 {
                rows.append(PriceFilterRow(
                    id: "misc.unidentified_tier",
                    rowId: "misc.unidentified_tier",
                    title: "\(tier)",
                    searchMin: Double(tier),
                    searchMax: Double(tier),
                    enabled: true,
                    detail: UIStrings.text(.searchScope),
                    modifierIndex: nil,
                    statIndex: nil
                ))
            }
        }
        if item.isExceptional && item.rarity == "Normal" {
            rows.append(PriceFilterRow(
                id: "misc.corrupted",
                rowId: "misc.corrupted",
                title: UIStrings.text(.searchScope),
                searchMin: nil,
                searchMax: nil,
                enabled: true,
                detail: UIStrings.text(.searchScope),
                modifierIndex: nil,
                statIndex: nil
            ))
        }
        return rows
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

    private static func uniqueRangesKnown(_ item: ParsedItemResult) -> Bool {
        item.rawText.range(of: #"\(-?\d+(?:\.\d+)?--?\d+(?:\.\d+)?\)"#, options: .regularExpression) != nil
    }

    private static func isOptionStat(_ stat: ParsedStatLine) -> Bool {
        guard let option = stat.roll?.option else { return false }
        if (try? ParserDataStore.shared.languageData("en"))?.stat(ref: stat.ref)?.tradeOption == true {
            return true
        }
        for ids in stat.tradeIds.values {
            for id in ids where !id.contains("|") {
                if qualifiedTradeId(id, option: option) != id { return true }
            }
        }
        return false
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
        if matchMode == .exact {
            return (roll.value, nil)
        }
        if item.rarity == "Unique", roll.hasRange, roll.max > roll.min {
            let better = better(for: stat)
            if better == 0 { return (roll.value, nil) }
            if better == 1 && roll.value >= roll.max { return (roll.value, nil) }
            if better == -1 && roll.value <= roll.min { return (roll.value, nil) }
            let delta = (roll.max - roll.min) * (percent / 100)
            if better == -1 {
                return (max(roll.min, min(roll.max, ceil(roll.value + delta))), nil)
            }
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

    static func tradeCategory(for item: ParsedItemResult) -> String? {
        if isWaystone(item) { return "map.waystone" }
        if isTablet(item) { return "map.tablet" }
        return item.category.flatMap { categoryMap[$0] }
    }

    private static func isWaystone(_ item: ParsedItemResult) -> Bool {
        if item.category == "Waystone" { return true }
        if item.mapMonsterLevel != nil || item.mapRevives != nil || item.mapPackSize != nil { return true }
        return item.infoRef.localizedCaseInsensitiveContains("Waystone")
    }

    private static func isTablet(_ item: ParsedItemResult) -> Bool {
        item.category == "Tablet" || item.infoRef.localizedCaseInsensitiveContains("Tablet")
    }

    private static func isGem(_ item: ParsedItemResult) -> Bool {
        item.category == "Gem" || item.category == "Support Gem" || item.category == "Meta Gem" || item.category == "UncutSkillGem"
            || item.category == "Active Skill Gem" || item.category == "Support Skill Gem" || item.category == "MetaSkillGem"
    }

    private static let defenceRefs: Set<String> = [
        "# to Armour", "#% increased Armour", "#% increased Armour and Energy Shield", "#% increased Armour and Evasion",
        "#% increased Armour, Evasion and Energy Shield",
        "# to Evasion Rating", "#% increased Evasion Rating", "#% increased Evasion and Energy Shield",
        "# to maximum Energy Shield", "#% increased Energy Shield",
    ]

    private static let damageRefs: Set<String> = [
        "Adds # to # Physical Damage", "#% increased Physical Damage",
        "Adds # to # Fire Damage", "Adds # to # Cold Damage", "Adds # to # Lightning Damage", "Adds # to # Chaos Damage",
    ]

    private static func defaultOffRecipe(item: ParsedItemResult, ref: String) -> Bool {
        let category = item.category.flatMap { categoryMap[$0] } ?? ""
        let armour = category.hasPrefix("armour.") && category != "armour.quiver"
        if armour && defenceRefs.contains(ref) { return item.armourAR != nil || item.armourEV != nil || item.armourES != nil }
        if category.hasPrefix("weapon."), martial(item), damageRefs.contains(ref) { return true }
        return false
    }

    private static func martial(_ item: ParsedItemResult) -> Bool {
        guard item.rarity != "Unique" else { return false }
        let aps = clipboardNumber(item, identities: ["aps"]) ?? 0
        let phys = averageDamage(item, identities: ["physical"]) ?? 0
        let elemental = averageDamage(item, identities: ["elemental"]) ?? elementalSum(item)
        return phys * aps >= 50 || elemental * aps >= 50
    }

    private static func elementalSum(_ item: ParsedItemResult) -> Double {
        ["fire", "cold", "lightning"].compactMap { averageDamage(item, identities: [$0]) }.reduce(0, +)
    }

    private static func appendWeaponRows(item: ParsedItemResult, matchMode: PriceMatchMode, rows: inout [PriceFilterRow]) {
        guard item.rarity != "Unique" else { return }
        let category = item.category.flatMap { categoryMap[$0] } ?? ""
        guard category.hasPrefix("weapon.") else { return }
        let aps = clipboardNumber(item, identities: ["aps"]) ?? 0
        guard aps > 0 else { return }
        let physHit = weaponPhysicalHit(item)
        let elementalHit = averageDamage(item, identities: ["elemental"]) ?? elementalSum(item)
        let pdps = physHit * aps
        let edps = elementalHit * aps
        if pdps >= 50 {
            rows.append(decimalEquipmentRow(id: "pdps", title: "\(PropertyIdentity.label("physical")) DPS \(PriceFormat.amount(pdps))", value: pdps, item: item, matchMode: matchMode))
        }
        if edps >= 50 {
            rows.append(decimalEquipmentRow(id: "edps", title: "\(PropertyIdentity.label("elemental")) DPS \(PriceFormat.amount(edps))", value: edps, item: item, matchMode: matchMode))
        }
        if pdps + edps >= 100 {
            rows.append(decimalEquipmentRow(id: "dps", title: "\(UIStrings.text(.damagePerSecond)) \(PriceFormat.amount(pdps + edps))", value: pdps + edps, item: item, matchMode: matchMode))
        }
    }

    private static func appendWaystoneRows(item: ParsedItemResult, matchMode: PriceMatchMode, rows: inout [PriceFilterRow]) {
        guard isWaystone(item) else { return }
        func add(_ key: String, _ label: String, _ value: Int?, exact: Bool, enabled: Bool) {
            guard let value else { return }
            let minimum = exact ? Double(value) : lowered(Double(value), percent: matchMode.lowerPercent)
            rows.append(PriceFilterRow(
                id: "map.\(key)",
                rowId: "map.\(key)",
                title: "\(label) \(value)",
                searchMin: minimum,
                searchMax: nil,
                enabled: enabled,
                detail: UIStrings.text(.searchScope),
                modifierIndex: nil,
                statIndex: nil
            ))
        }
        add("map_tier", PropertyIdentity.label("mapTier"), item.mapTier, exact: true, enabled: true)
        add("map_iir", PropertyIdentity.label("itemRarity"), item.mapItemRarity, exact: false, enabled: true)
        add("map_packsize", PropertyIdentity.label("packSize"), item.mapPackSize, exact: false, enabled: true)
        add("map_rare_monsters", PropertyIdentity.label("monsterRarity"), item.mapMonsterRarity, exact: false, enabled: true)
        add("map_magic_monsters", PropertyIdentity.label("effectiveness"), item.mapEffectiveness, exact: false, enabled: true)
        add("map_bonus", PropertyIdentity.label("dropChance"), item.mapDropChance, exact: false, enabled: true)
        add("map_revives", PropertyIdentity.label("revives"), item.mapRevives, exact: true, enabled: false)
    }

    private static func appendSocketRow(item: ParsedItemResult, rows: inout [PriceFilterRow]) {
        guard let current = item.socketCount, current > 0 else { return }
        let normal = baseSockets(item)
        let enabled = current > normal || item.isCorrupted
        rows.append(equipmentRow(id: "rune_sockets", title: "\(PropertyIdentity.label("sockets")) \(current)", value: current, enabled: enabled, exact: true))
    }

    private static func baseSockets(_ item: ParsedItemResult) -> Int {
        if item.infoRef == "Darkness Enthroned" { return 2 }
        if item.infoRef == "Grasping Ring" || item.infoRef == "Corona Amulet" { return 1 }
        switch item.category {
        case "Body Armour", "Two Hand Axe", "Two Hand Mace", "Two Hand Sword", "Crossbow", "Bow", "Warstaff", "Staff", "Talisman":
            return 2
        case "Helmet", "Shield", "Gloves", "Boots", "One Hand Axe", "One Hand Mace", "One Hand Sword", "Claw", "Dagger", "Focus", "Spear", "Flail", "Wand", "Buckler", "Sceptre":
            return 1
        default:
            return 0
        }
    }

    private enum DefenceStat {
        case armour
        case evasion
        case energyShield
    }

    private static func scaledEquipment(_ value: Double, item: ParsedItemResult, defence: DefenceStat) -> Int {
        let scaled = runeFilledDefence(qualityScaled(value, item: item), item: item, defence: defence)
        return Int(scaled.rounded())
    }

    private static func qualityScaled(_ value: Double, item: ParsedItemResult) -> Double {
        guard value > 0 else { return value }
        let current = Double(item.quality ?? 0)
        let modifiable = item.rarity != "Unique" && !item.isCorrupted && !item.isMirrored && !item.isSanctified
        let target = modifiable ? max(20, current) : current
        guard target != current else { return value }
        return value * (1 + target / 100) / (1 + current / 100)
    }

    // Overlay defaults assume empty augment sockets hold Greater Iron Runes.
    // Those runes are increased-physical mods, so they add to the item's
    // existing increased sum instead of multiplying the printed hit.
    private static func weaponPhysicalHit(_ item: ParsedItemResult) -> Double {
        let printed = averageDamage(item, identities: ["physical"]) ?? 0
        return runeFilledPhysical(qualityScaled(printed, item: item), item: item)
    }

    private static func runeFilledPhysical(_ raw: Double, item: ParsedItemResult) -> Double {
        guard raw > 0 else { return raw }
        let runeIncr = assumedRunePhysicalIncrease(item)
        guard runeIncr > 0 else { return raw }
        let incr = increasedPhysical(item)
        return raw * ((1 + (incr + runeIncr) / 100) / (1 + incr / 100))
    }

    private static func assumedRunePhysicalIncrease(_ item: ParsedItemResult) -> Double {
        guard assumesRuneFill(item) else { return 0 }
        let category = item.category ?? ""
        if category == "Wand" || category == "Staff" || category == "Sceptre" { return 0 }
        let empty = emptyAugmentSockets(item)
        guard empty > 0 else { return 0 }
        return greaterIronPercent(category: category, matching: { $0.localizedCaseInsensitiveContains("Physical Damage") }) * Double(empty)
    }

    private static func runeFilledDefence(_ raw: Double, item: ParsedItemResult, defence: DefenceStat) -> Double {
        guard raw > 0 else { return raw }
        let runeIncr = assumedRuneDefenceIncrease(item)
        guard runeIncr > 0 else { return raw }
        let incr = increasedDefence(item, defence: defence)
        return raw * ((1 + (incr + runeIncr) / 100) / (1 + incr / 100))
    }

    private static func assumedRuneDefenceIncrease(_ item: ParsedItemResult) -> Double {
        guard assumesRuneFill(item) else { return 0 }
        let category = item.category ?? ""
        if category == "Wand" || category == "Staff" || category == "Sceptre" { return 0 }
        let empty = emptyAugmentSockets(item)
        guard empty > 0 else { return 0 }
        return greaterIronPercent(category: category, matching: {
            $0.localizedCaseInsensitiveContains("Armour")
                || $0.localizedCaseInsensitiveContains("Evasion")
                || $0.localizedCaseInsensitiveContains("Energy Shield")
        }) * Double(empty)
    }

    private static func assumesRuneFill(_ item: ParsedItemResult) -> Bool {
        !(item.isExceptional && item.rarity == "Normal")
    }

    private static func emptyAugmentSockets(_ item: ParsedItemResult) -> Int {
        let normal = baseSockets(item)
        let current = item.socketCount ?? 0
        guard normal > 0 || current > 0 else { return 0 }
        let modifiable = item.rarity != "Unique" && !item.isCorrupted && !item.isMirrored && !item.isSanctified && !item.isUnmodifiable
        if item.socketCount == nil && !modifiable { return 0 }
        // Overlay counts a socket as filled only for a parsed rune augment.
        // Any such rune sets empty to 0; added-rune lines do not.
        if item.modifiers.contains(where: { $0.type == "rune" && !$0.stats.isEmpty }) { return 0 }
        return max(normal, current)
    }

    private static func increasedDefence(_ item: ParsedItemResult, defence: DefenceStat) -> Double {
        let refs: Set<String>
        switch defence {
        case .armour:
            refs = [
                "#% increased Armour",
                "#% increased Armour and Energy Shield",
                "#% increased Armour and Evasion",
                "#% increased Armour, Evasion and Energy Shield",
            ]
        case .evasion:
            refs = [
                "#% increased Evasion Rating",
                "#% increased Armour and Evasion",
                "#% increased Evasion and Energy Shield",
                "#% increased Armour, Evasion and Energy Shield",
            ]
        case .energyShield:
            refs = [
                "#% increased Energy Shield",
                "#% increased Armour and Energy Shield",
                "#% increased Evasion and Energy Shield",
                "#% increased Armour, Evasion and Energy Shield",
            ]
        }
        return item.modifiers.reduce(0) { total, modifier in
            total + modifier.stats.reduce(0) { sum, stat in
                guard refs.contains(stat.ref) else { return sum }
                return sum + (stat.roll?.value ?? 0)
            }
        }
    }

    private static func increasedPhysical(_ item: ParsedItemResult) -> Double {
        item.modifiers.reduce(0) { total, modifier in
            total + modifier.stats.reduce(0) { sum, stat in
                guard stat.ref == "#% increased Physical Damage" else { return sum }
                return sum + (stat.roll?.value ?? 0)
            }
        }
    }

    private static func greaterIronPercent(category: String, matching: (String) -> Bool) -> Double {
        guard let data = try? ParserDataStore.shared.languageData("en"),
              let record = data.items(namespace: "ITEM", name: "Greater Iron Rune", translated: false)?.first,
              let augments = record.raw["augment"] as? [[String: Any]] else {
            if matching("Physical Damage") { return martialIronCategories.contains(category) ? 18 : 0 }
            return defenceIronCategories.contains(category) ? 18 : 0
        }
        for entry in augments {
            let categories = entry["categories"] as? [String] ?? []
            guard categories.contains(category) else { continue }
            let text = (entry["string"] as? String) ?? ""
            guard matching(text) else { continue }
            if let values = entry["values"] as? [Any], let first = values.first {
                if let number = first as? NSNumber { return number.doubleValue }
                if let number = first as? Double { return number }
                if let number = first as? Int { return Double(number) }
            }
        }
        return 0
    }

    private static let martialIronCategories: Set<String> = [
        "Bow", "Claw", "Crossbow", "Dagger", "Flail", "One Hand Axe", "One Hand Mace",
        "One Hand Sword", "Spear", "Talisman", "Two Hand Axe", "Two Hand Mace",
        "Two Hand Sword", "Warstaff",
    ]

    private static let defenceIronCategories: Set<String> = [
        "Helmet", "Body Armour", "Boots", "Gloves", "Buckler", "Focus", "Shield",
    ]

    private static func clipboardNumber(_ item: ParsedItemResult, identities: [String]) -> Double? {
        for row in ItemClipboardFacts.rows(from: item.rawText) {
            guard let identity = PropertyIdentity.id(for: row.label), identities.contains(identity) else { continue }
            return ListingMatch.comparableValue(in: row.value)
        }
        return nil
    }

    private static func averageDamage(_ item: ParsedItemResult, identities: [String]) -> Double? {
        for row in ItemClipboardFacts.rows(from: item.rawText) {
            guard let identity = PropertyIdentity.id(for: row.label), identities.contains(identity) else { continue }
            let chunks = row.value.split { $0 == "," || $0 == "，" }.map(String.init)
            var total = 0.0
            var any = false
            for chunk in chunks {
                let numbers = chunk.split { !$0.isNumber && $0 != "." }.compactMap { Double($0) }
                guard let first = numbers.first else { continue }
                total += numbers.count >= 2 ? (first + numbers[1]) / 2 : first
                any = true
            }
            return any ? total : nil
        }
        return nil
    }

    private static func decimalEquipmentRow(id: String, title: String, value: Double, item: ParsedItemResult, matchMode: PriceMatchMode) -> PriceFilterRow {
        let effective = (value * 10).rounded() / 10
        return PriceFilterRow(
            id: "equipment.\(id)",
            rowId: "equipment.\(id)",
            title: title,
            searchMin: equipmentSearchMin(effective, item: item, matchMode: matchMode, exact: false),
            searchMax: nil,
            enabled: true,
            detail: UIStrings.text(.equipmentValueDetail),
            modifierIndex: nil,
            statIndex: nil,
            effectiveValue: effective
        )
    }

    private static func equipmentRow(id: String, title: String, value: Int, enabled: Bool = true, exact: Bool = false, item: ParsedItemResult? = nil, matchMode: PriceMatchMode = .quick) -> PriceFilterRow {
        let effective = Double(value)
        let searchMin: Double
        if exact {
            searchMin = effective
        } else if let item {
            searchMin = equipmentSearchMin(effective, item: item, matchMode: matchMode, exact: false)
        } else {
            searchMin = effective
        }
        return PriceFilterRow(
            id: "equipment.\(id)",
            rowId: "equipment.\(id)",
            title: title,
            searchMin: searchMin,
            searchMax: nil,
            enabled: enabled,
            detail: UIStrings.text(.equipmentValueDetail),
            modifierIndex: nil,
            statIndex: nil,
            effectiveValue: effective
        )
    }

    private static func equipmentSearchMin(_ value: Double, item: ParsedItemResult, matchMode: PriceMatchMode, exact: Bool) -> Double {
        if exact || (item.isExceptional && item.rarity == "Normal") { return value }
        return lowered(value, percent: matchMode.lowerPercent)
    }
}
