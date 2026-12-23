import Foundation

enum TradeListingParser {
    static let modKeys = [
        "enchantMods",
        "implicitMods",
        "runeMods",
        "fracturedMods",
        "explicitMods",
        "craftedMods",
        "desecratedMods",
        "mutatedMods",
    ]

    static func parse(_ json: Any?) -> [TradeListing] {
        guard let object = json as? [String: Any],
              let rows = object["result"] as? [[String: Any]] else { return [] }
        return rows.compactMap(parseRow)
    }

    static func parseRow(_ row: [String: Any]) -> TradeListing? {
        guard let id = row["id"] as? String else { return nil }
        let item = row["item"] as? [String: Any] ?? [:]
        let listing = row["listing"] as? [String: Any] ?? [:]
        let priceObject = listing["price"] as? [String: Any]
        var price: TradeListingPrice?
        if let amount = PriceJSON.double(priceObject?["amount"]),
           let currency = priceObject?["currency"] as? String {
            price = TradeListingPrice(amount: amount, currency: currency)
        }
        let account = (listing["account"] as? [String: Any])?["name"] as? String
        let itemName = (item["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let typeLine = plain(item["typeLine"] as? String ?? "")
        let baseType = plain(item["baseType"] as? String ?? "")
        let displayName: String
        if !itemName.isEmpty, !typeLine.isEmpty, itemName != typeLine {
            displayName = "\(itemName) \(typeLine)"
        } else if !itemName.isEmpty {
            displayName = itemName
        } else if !typeLine.isEmpty {
            displayName = typeLine
        } else {
            displayName = UIStrings.text(.unnamedListing)
        }
        var mods: [TradeListingMod] = []
        for key in modKeys {
            mods.append(contentsOf: modLines(item[key]))
        }
        return TradeListing(
            id: id,
            name: displayName,
            itemName: itemName,
            baseType: baseType.isEmpty ? nil : baseType,
            rarity: item["rarity"] as? String,
            itemLevel: PriceJSON.int(item["ilvl"]),
            price: price,
            account: account,
            listed: listing["indexed"] as? String,
            properties: facts(item["properties"]),
            requirements: facts(item["requirements"]),
            modLines: mods
        )
    }

    static func modLines(_ raw: Any?) -> [TradeListingMod] {
        guard let array = raw as? [Any] else { return [] }
        return array.compactMap { entry in
            if let text = entry as? String {
                let cleaned = plain(text)
                return cleaned.isEmpty ? nil : TradeListingMod(text: cleaned, hash: nil, tradeId: nil)
            }
            if let object = entry as? [String: Any], let description = object["description"] as? String {
                let cleaned = plain(description)
                guard !cleaned.isEmpty else { return nil }
                let hash = object["hash"] as? String
                return TradeListingMod(text: cleaned, hash: hash, tradeId: tradeId(from: hash))
            }
            return nil
        }
    }

    static func tradeId(from hash: String?) -> String? {
        guard var hash, !hash.isEmpty else { return nil }
        if hash.hasPrefix("stat.") {
            hash.removeFirst(5)
        }
        return hash
    }

    static func plain(_ text: String) -> String {
        var result = text
        result = replace(result, pattern: #"\[([^\]|]+)\|([^\]]+)\]"#, template: "$2")
        result = replace(result, pattern: #"\[([^\]]+)\]"#, template: "$1")
        result = replace(result, pattern: #"<[^>]+>"#, template: "")
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func facts(_ raw: Any?) -> [TradeListingFact] {
        guard let rows = raw as? [[String: Any]] else { return [] }
        return rows.compactMap { row in
            let label = plain(row["name"] as? String ?? "")
            var value = ""
            if let values = row["values"] as? [Any], let first = values.first {
                if let pair = first as? [Any], let text = pair.first as? String {
                    value = plain(text)
                } else if let text = first as? String {
                    value = plain(text)
                }
            }
            if label.isEmpty && value.isEmpty { return nil }
            return TradeListingFact(label: label, value: value)
        }
    }

    private static func replace(_ text: String, pattern: String, template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: template)
    }
}
