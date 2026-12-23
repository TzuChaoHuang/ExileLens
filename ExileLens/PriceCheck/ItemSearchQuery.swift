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

struct ItemSearchFilters {
    var rarity: String?
    var category: String?
    var itemLevelMin: Int?
    var qualityMin: Int?
    var sort: ItemSearchSort = .priceAsc
}

enum ItemSearchQuery {
    static func body(selection: ItemSuggestion, filters: ItemSearchFilters) -> [String: Any] {
        var query: [String: Any] = [
            "status": ["option": "securable"],
            "stats": [["type": "and", "filters": []]],
        ]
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
        var built = TradeQueryBuilder.build(item: item, overrides: [:], weightedMode: "client", matchMode: .quick)
        var query = built.body["query"] as? [String: Any] ?? [:]
        apply(filters, to: &query, keepExisting: true)
        built.body["query"] = query
        built.body["sort"] = ["price": filters.sort.tradeValue]
        return built.body
    }

    static func tradeName(in body: [String: Any]) -> String? {
        let query = body["query"] as? [String: Any] ?? [:]
        return (query["name"] as? String) ?? (query["type"] as? String)
    }

    private static func apply(_ filters: ItemSearchFilters, to query: inout [String: Any], keepExisting: Bool = false) {
        var allFilters = query["filters"] as? [String: Any] ?? [:]
        var typeFilters = ((allFilters["type_filters"] as? [String: Any])?["filters"] as? [String: Any]) ?? [:]
        if let rarity = filters.rarity, !rarity.isEmpty {
            typeFilters["rarity"] = ["option": rarity]
        } else if !keepExisting {
            typeFilters.removeValue(forKey: "rarity")
        }
        if let category = filters.category, !category.isEmpty {
            typeFilters["category"] = ["option": category]
        }
        if let itemLevel = filters.itemLevelMin, itemLevel > 0 {
            typeFilters["ilvl"] = ["min": itemLevel]
        }
        if let quality = filters.qualityMin, quality > 0 {
            typeFilters["quality"] = ["min": quality]
        }
        if !typeFilters.isEmpty {
            allFilters["type_filters"] = ["filters": typeFilters]
        }
        if !allFilters.isEmpty {
            query["filters"] = allFilters
        }
    }
}
