import Foundation

enum ItemSearchSort: String {
    case priceAsc
    case priceDesc

    var tradeValue: String {
        switch self {
        case .priceAsc: return "asc"
        case .priceDesc: return "desc"
        }
    }
}

struct ItemSearchStatFilter: Equatable {
    var tradeId: String
    var title: String
    var min: Double?
    var max: Double?
}

struct ItemSearchFilters {
    var rarity: String?
    var category: String?
    var itemLevelMin: Int?
    var qualityMin: Int?
    var sort: ItemSearchSort = .priceAsc
    var armourMin: Int?
    var evasionMin: Int?
    var energyShieldMin: Int?
    var dpsMin: Int?
    var blockMin: Int?
    var priceMin: Double?
    var priceMax: Double?
    var stats: [ItemSearchStatFilter] = []

    var hasAnyCondition: Bool {
        !(rarity ?? "").isEmpty
            || !(category ?? "").isEmpty
            || (itemLevelMin ?? 0) > 0
            || (qualityMin ?? 0) > 0
            || (armourMin ?? 0) > 0
            || (evasionMin ?? 0) > 0
            || (energyShieldMin ?? 0) > 0
            || (dpsMin ?? 0) > 0
            || (blockMin ?? 0) > 0
            || priceMin != nil
            || priceMax != nil
            || !stats.isEmpty
    }
}

enum ItemSearchQuery {
    static func body(selection: ItemSuggestion, filters: ItemSearchFilters) -> [String: Any] {
        var query = baseQuery()
        if selection.usesNameQuery {
            query["name"] = selection.enName
        } else {
            query["type"] = selection.enName
        }
        apply(filters, to: &query)
        return [
            "query": query,
            "sort": ["price": filters.sort.tradeValue],
        ]
    }

    static func body(item: ParsedItemResult, filters: ItemSearchFilters) -> [String: Any] {
        var query = baseQuery()
        if item.rarity == "Unique" {
            query["name"] = TradeQueryBuilder.englishName(for: item)
        } else if let base = TradeQueryBuilder.englishBase(for: item), !base.isEmpty {
            query["type"] = base
        }
        apply(filters, to: &query)
        return [
            "query": query,
            "sort": ["price": filters.sort.tradeValue],
        ]
    }

    static func body(filters: ItemSearchFilters) -> [String: Any] {
        var query = baseQuery()
        apply(filters, to: &query)
        return [
            "query": query,
            "sort": ["price": filters.sort.tradeValue],
        ]
    }

    static func tradeName(in body: [String: Any]) -> String? {
        let query = body["query"] as? [String: Any] ?? [:]
        return (query["name"] as? String) ?? (query["type"] as? String)
    }

    static func statIds(in body: [String: Any]) -> [String] {
        let query = body["query"] as? [String: Any] ?? [:]
        let groups = query["stats"] as? [[String: Any]] ?? []
        return groups.flatMap { group in
            (group["filters"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }
        }
    }

    private static func baseQuery() -> [String: Any] {
        [
            "status": ["option": "securable"],
            "stats": [["type": "and", "filters": []]],
        ]
    }

    private static func apply(_ filters: ItemSearchFilters, to query: inout [String: Any]) {
        var allFilters = query["filters"] as? [String: Any] ?? [:]
        var typeFilters = ((allFilters["type_filters"] as? [String: Any])?["filters"] as? [String: Any]) ?? [:]
        if let rarity = filters.rarity, !rarity.isEmpty {
            typeFilters["rarity"] = ["option": rarity]
        } else {
            typeFilters.removeValue(forKey: "rarity")
        }
        if let category = filters.category, !category.isEmpty {
            typeFilters["category"] = ["option": category]
        } else {
            typeFilters.removeValue(forKey: "category")
        }
        if let itemLevel = filters.itemLevelMin, itemLevel > 0 {
            typeFilters["ilvl"] = ["min": itemLevel]
        } else {
            typeFilters.removeValue(forKey: "ilvl")
        }
        if let quality = filters.qualityMin, quality > 0 {
            typeFilters["quality"] = ["min": quality]
        } else {
            typeFilters.removeValue(forKey: "quality")
        }
        if !typeFilters.isEmpty {
            allFilters["type_filters"] = ["filters": typeFilters]
        } else {
            allFilters.removeValue(forKey: "type_filters")
        }

        var equipment: [String: Any] = [:]
        if let armour = filters.armourMin, armour > 0 { equipment["ar"] = ["min": armour] }
        if let evasion = filters.evasionMin, evasion > 0 { equipment["ev"] = ["min": evasion] }
        if let shield = filters.energyShieldMin, shield > 0 { equipment["es"] = ["min": shield] }
        if let dps = filters.dpsMin, dps > 0 { equipment["dps"] = ["min": dps] }
        if let block = filters.blockMin, block > 0 { equipment["block"] = ["min": block] }
        if !equipment.isEmpty {
            allFilters["equipment_filters"] = ["filters": equipment]
        } else {
            allFilters.removeValue(forKey: "equipment_filters")
        }

        var tradeFilters: [String: Any] = [:]
        if filters.priceMin != nil || filters.priceMax != nil {
            var price: [String: Any] = [:]
            if let min = filters.priceMin { price["min"] = min }
            if let max = filters.priceMax { price["max"] = max }
            tradeFilters["price"] = price
        }
        if !tradeFilters.isEmpty {
            allFilters["trade_filters"] = ["filters": tradeFilters]
        } else {
            allFilters.removeValue(forKey: "trade_filters")
        }

        if !allFilters.isEmpty {
            query["filters"] = allFilters
        } else {
            query.removeValue(forKey: "filters")
        }

        var statFilters: [[String: Any]] = []
        for stat in filters.stats {
            var filter: [String: Any] = ["id": stat.tradeId]
            var value: [String: Any] = [:]
            if let min = stat.min { value["min"] = min }
            if let max = stat.max { value["max"] = max }
            if !value.isEmpty { filter["value"] = value }
            statFilters.append(filter)
        }
        query["stats"] = [["type": "and", "filters": statFilters]]
    }
}
