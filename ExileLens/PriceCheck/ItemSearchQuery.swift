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

enum StatGroupKind: String {
    case and
    case not
    case count
    case weight
}

struct ItemSearchStatFilter: Equatable {
    var tradeId: String
    var title: String
    var min: Double?
    var max: Double?
    var countIds: [String] = []
    var weight: Double?
    var calculatedAggregate: Bool = false
}

struct ItemSearchStatGroup: Equatable {
    var kind: StatGroupKind = .and
    var min: Double?
    var stats: [ItemSearchStatFilter] = []
}

struct ItemSearchFilters {
    var status: String = "securable"
    var rarity: String?
    var category: String?
    var itemLevelMin: Int?
    var itemLevelMax: Int?
    var qualityMin: Int?
    var qualityMax: Int?
    var sort: ItemSearchSort = .priceAsc
    var equipment: [String: (min: Double?, max: Double?)] = [:]
    var requirements: [String: (min: Double?, max: Double?)] = [:]
    var map: [String: (min: Double?, max: Double?)] = [:]
    var ultimatumHint: String?
    var miscNumbers: [String: (min: Double?, max: Double?)] = [:]
    var miscFlags: [String: String] = [:]
    var seller: String?
    var collapse: String?
    var listed: String?
    var saleType: String?
    var feeMin: Double?
    var feeMax: Double?
    var priceMin: Double?
    var priceMax: Double?
    var priceCurrency: String?
    var stats: [ItemSearchStatFilter] = []
    var statGroups: [ItemSearchStatGroup] = []
    var baseName: String?
    var uniqueName: String?
    var uniqueLegacy: Bool = false

    var hasAnyCondition: Bool {
        !(rarity ?? "").isEmpty
            || !(category ?? "").isEmpty
            || itemLevelMin != nil || itemLevelMax != nil
            || qualityMin != nil || qualityMax != nil
            || !equipment.isEmpty || !requirements.isEmpty || !map.isEmpty
            || !(ultimatumHint ?? "").isEmpty
            || !miscNumbers.isEmpty || !miscFlags.isEmpty
            || !(seller ?? "").isEmpty || collapse == "true"
            || !(listed ?? "").isEmpty || saleType != nil
            || feeMin != nil || feeMax != nil
            || priceMin != nil || priceMax != nil
            || !stats.isEmpty
            || statGroups.contains(where: { !$0.stats.isEmpty })
            || !(baseName ?? "").isEmpty
            || !(uniqueName ?? "").isEmpty
            || status != "securable"
    }
}

enum ItemSearchQuery {
    static func body(selection: ItemSuggestion, filters: ItemSearchFilters) -> [String: Any] {
        var next = filters
        if selection.usesNameQuery {
            next.uniqueName = selection.enName
            next.uniqueLegacy = selection.legacy
            if let base = selection.enBase ?? selection.uniqueBase, !base.isEmpty {
                next.baseName = base
            }
        } else {
            next.uniqueName = nil
            next.uniqueLegacy = selection.legacy
            next.baseName = selection.enName
        }
        return body(filters: next)
    }

    static func body(filters: ItemSearchFilters) -> [String: Any] {
        var query = baseQuery(status: filters.status)
        if let name = filters.uniqueName, !name.isEmpty {
            query["name"] = tradeIdentity(name, legacy: filters.uniqueLegacy)
        }
        if let base = filters.baseName, !base.isEmpty {
            if filters.uniqueName == nil, filters.uniqueLegacy {
                query["type"] = tradeIdentity(base, legacy: true)
            } else {
                query["type"] = base
            }
        }
        apply(filters, to: &query)
        return [
            "query": query,
            "sort": ["price": filters.sort.tradeValue],
        ]
    }

    static func tradeName(in body: [String: Any]) -> String? {
        let query = body["query"] as? [String: Any] ?? [:]
        return identityText(query["name"]) ?? identityText(query["type"])
    }

    static func tradeDiscriminator(in body: [String: Any]) -> String? {
        let query = body["query"] as? [String: Any] ?? [:]
        if let name = query["name"] as? [String: Any] { return name["discriminator"] as? String }
        if let type = query["type"] as? [String: Any] { return type["discriminator"] as? String }
        return nil
    }

    static func statIds(in body: [String: Any]) -> [String] {
        let query = body["query"] as? [String: Any] ?? [:]
        let groups = query["stats"] as? [[String: Any]] ?? []
        return groups.flatMap { group in
            (group["filters"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }
        }
    }

    static func statGroups(in body: [String: Any]) -> [[String: Any]] {
        let query = body["query"] as? [String: Any] ?? [:]
        return query["stats"] as? [[String: Any]] ?? []
    }

    private static func tradeIdentity(_ value: String, legacy: Bool) -> Any {
        if legacy {
            return ["option": value, "discriminator": "legacy"]
        }
        return value
    }

    private static func identityText(_ value: Any?) -> String? {
        if let text = value as? String { return text }
        if let object = value as? [String: Any] { return object["option"] as? String }
        return nil
    }

    private static func baseQuery(status: String) -> [String: Any] {
        [
            "status": ["option": status.isEmpty ? "securable" : status],
            "stats": [["type": "and", "filters": []]],
        ]
    }

    private static func apply(_ filters: ItemSearchFilters, to query: inout [String: Any]) {
        var allFilters = query["filters"] as? [String: Any] ?? [:]
        var typeFilters: [String: Any] = [:]
        if let rarity = filters.rarity, !rarity.isEmpty { typeFilters["rarity"] = ["option": rarity] }
        if let category = filters.category, !category.isEmpty { typeFilters["category"] = ["option": category] }
        putRange(&typeFilters, key: "ilvl", min: filters.itemLevelMin.map(Double.init), max: filters.itemLevelMax.map(Double.init))
        putRange(&typeFilters, key: "quality", min: filters.qualityMin.map(Double.init), max: filters.qualityMax.map(Double.init))
        if !typeFilters.isEmpty { allFilters["type_filters"] = ["filters": typeFilters] }

        putGroup(&allFilters, name: "equipment_filters", values: filters.equipment)
        putGroup(&allFilters, name: "req_filters", values: filters.requirements)

        var mapFilters: [String: Any] = [:]
        for (key, range) in filters.map {
            putRange(&mapFilters, key: key, min: range.min, max: range.max)
        }
        if let hint = filters.ultimatumHint, !hint.isEmpty {
            mapFilters["ultimatum_hint"] = ["option": hint]
        }
        if !mapFilters.isEmpty { allFilters["map_filters"] = ["filters": mapFilters] }

        var misc: [String: Any] = [:]
        for (key, range) in filters.miscNumbers {
            putRange(&misc, key: key, min: range.min, max: range.max)
        }
        for (key, value) in filters.miscFlags where !value.isEmpty {
            misc[key] = ["option": value]
        }
        if !misc.isEmpty { allFilters["misc_filters"] = ["filters": misc] }

        var trade: [String: Any] = [:]
        if let seller = filters.seller, !seller.isEmpty { trade["account"] = ["input": seller] }
        if filters.collapse == "true" { trade["collapse"] = ["option": "true"] }
        if let listed = filters.listed, !listed.isEmpty { trade["indexed"] = ["option": listed] }
        if let sale = filters.saleType { trade["sale_type"] = ["option": sale] }
        putRange(&trade, key: "fee", min: filters.feeMin, max: filters.feeMax)
        if filters.priceMin != nil || filters.priceMax != nil || !(filters.priceCurrency ?? "").isEmpty {
            var price: [String: Any] = [:]
            if let currency = filters.priceCurrency, !currency.isEmpty { price["option"] = currency }
            if let min = filters.priceMin { price["min"] = min }
            if let max = filters.priceMax { price["max"] = max }
            trade["price"] = price
        }
        if !trade.isEmpty { allFilters["trade_filters"] = ["filters": trade] }

        if !allFilters.isEmpty { query["filters"] = allFilters }

        var groups = filters.statGroups.filter { !$0.stats.isEmpty }
        if groups.isEmpty, !filters.stats.isEmpty {
            groups = [ItemSearchStatGroup(kind: .and, stats: filters.stats)]
        }
        var encoded: [[String: Any]] = []
        for group in groups {
            encoded.append(contentsOf: encode(group))
        }
        query["stats"] = encoded.isEmpty ? [["type": "and", "filters": []]] : encoded
    }

    private static func encode(_ group: ItemSearchStatGroup) -> [[String: Any]] {
        var andFilters: [[String: Any]] = []
        var extra: [[String: Any]] = []
        for stat in group.stats {
            if !stat.countIds.isEmpty {
                extra.append([
                    "type": "count",
                    "value": ["min": group.kind == .count ? (group.min ?? 1) : 1],
                    "filters": stat.countIds.map { statFilter(id: $0, min: nil, max: nil, weight: nil) },
                ])
                continue
            }
            andFilters.append(statFilter(id: stat.tradeId, min: stat.min, max: stat.max, weight: group.kind == .weight ? (stat.weight ?? 1) : nil))
        }
        var encoded: [[String: Any]] = []
        if !andFilters.isEmpty {
            var object: [String: Any] = ["type": group.kind.rawValue, "filters": andFilters]
            if group.kind == .count || group.kind == .weight {
                var value: [String: Any] = [:]
                if let min = group.min { value["min"] = min }
                else if group.kind == .count { value["min"] = 1 }
                if !value.isEmpty { object["value"] = value }
            }
            encoded.append(object)
        }
        encoded.append(contentsOf: extra)
        return encoded
    }

    private static func statFilter(id: String, min: Double?, max: Double?, weight: Double?) -> [String: Any] {
        var filter: [String: Any] = ["id": id]
        var value: [String: Any] = [:]
        if let min { value["min"] = min }
        if let max { value["max"] = max }
        if let weight { value["weight"] = weight }
        if !value.isEmpty { filter["value"] = value }
        return filter
    }

    private static func putGroup(_ all: inout [String: Any], name: String, values: [String: (min: Double?, max: Double?)]) {
        var filters: [String: Any] = [:]
        for (key, range) in values {
            putRange(&filters, key: key, min: range.min, max: range.max)
        }
        if !filters.isEmpty { all[name] = ["filters": filters] }
    }

    private static func putRange(_ filters: inout [String: Any], key: String, min: Double?, max: Double?) {
        var value: [String: Any] = [:]
        if let min { value["min"] = min }
        if let max { value["max"] = max }
        if !value.isEmpty { filters[key] = value }
    }
}
