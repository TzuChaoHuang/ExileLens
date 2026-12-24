import Foundation

enum TradeItemSupplement {
    static func missingRecords(language: String, existing: [ItemRecord]) -> [ItemRecord] {
        guard language == "en" else { return [] }
        let name = "Runeforged Sturdy Crossbow"
        if existing.contains(where: { $0.namespace == "ITEM" && ($0.name == name || $0.refName == name) }) {
            return []
        }
        guard let sturdy = existing.first(where: { $0.namespace == "ITEM" && $0.refName == "Sturdy Crossbow" }) else {
            return []
        }
        var raw = sturdy.raw
        raw["name"] = name
        raw["refName"] = name
        var tags = sturdy.tags
        if !tags.contains("runeforged") { tags.append("runeforged") }
        raw["tags"] = tags
        return [
            ItemRecord(
                name: name,
                refName: name,
                namespace: "ITEM",
                icon: sturdy.icon,
                tags: tags,
                category: sturdy.category ?? "Crossbow",
                uniqueBase: nil,
                armourAR: sturdy.armourAR,
                armourEV: sturdy.armourEV,
                armourES: sturdy.armourES,
                mapTier: sturdy.mapTier,
                raw: raw
            )
        ]
    }
}
