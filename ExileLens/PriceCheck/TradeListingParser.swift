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
        let extended = item["extended"] as? [String: Any]
        for key in modKeys {
            mods.append(contentsOf: modLines(item[key], kind: kind(for: key), extended: extended))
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

    static func modLines(_ raw: Any?, kind: String? = nil, extended: [String: Any]? = nil) -> [TradeListingMod] {
        guard let array = raw as? [Any] else { return [] }
        return array.enumerated().compactMap { index, entry in
            if let text = entry as? String {
                let cleaned = plain(text)
                guard !cleaned.isEmpty else { return nil }
                return TradeListingMod(
                    text: cleaned,
                    hash: nil,
                    tradeId: nil,
                    tier: extendedTier(kind: kind, displayIndex: index, hash: nil, extended: extended),
                    kind: kind
                )
            }
            if let object = entry as? [String: Any], let description = object["description"] as? String {
                let cleaned = plain(description)
                guard !cleaned.isEmpty else { return nil }
                let hash = object["hash"] as? String
                let tier = nestedTier(object["mods"])
                    ?? normalizedTier(object["tier"])
                    ?? extendedTier(kind: kind, displayIndex: index, hash: hash, extended: extended)
                return TradeListingMod(text: cleaned, hash: hash, tradeId: tradeId(from: hash), tier: tier, kind: kind)
            }
            return nil
        }
    }

    static func kind(for key: String) -> String {
        if key.hasSuffix("Mods") {
            return String(key.dropLast(4))
        }
        return key
    }

    private static func nestedTier(_ raw: Any?) -> String? {
        guard let mods = raw as? [[String: Any]] else { return nil }
        let labels = mods.compactMap { normalizedTier($0["tier"]) }
        return labels.isEmpty ? nil : labels.joined(separator: " + ")
    }

    private static func extendedTier(kind: String?, displayIndex: Int, hash: String?, extended: [String: Any]?) -> String? {
        guard let kind, let extended else { return nil }
        let mods = ((extended["mods"] as? [String: Any])?[kind] as? [[String: Any]]) ?? []
        guard !mods.isEmpty else { return nil }
        if let hashes = (extended["hashes"] as? [String: Any])?[kind] as? [Any],
           hashes.indices.contains(displayIndex),
           let entry = hashes[displayIndex] as? [Any],
           entry.count >= 2 {
            if entry[1] is NSNull { return nil }
            if let indexes = entry[1] as? [Any] {
                let labels = indexes.compactMap { value -> String? in
                    guard let index = PriceJSON.int(value), mods.indices.contains(index) else { return nil }
                    return normalizedTier(mods[index]["tier"])
                }
                if !labels.isEmpty { return labels.joined(separator: " + ") }
            }
        }
        if let hash, !hash.isEmpty {
            let bare = hash.hasPrefix("stat.") ? String(hash.dropFirst(5)) : hash
            let matches = mods.compactMap { mod -> String? in
                let magnitudes = mod["magnitudes"] as? [[String: Any]] ?? []
                let matched = magnitudes.contains { magnitude in
                    let value = magnitude["hash"] as? String ?? ""
                    return value == hash || value == bare || "stat.\(value)" == hash
                }
                return matched ? normalizedTier(mod["tier"]) : nil
            }
            if matches.count == 1 { return matches[0] }
        }
        return nil
    }

    static func normalizedTier(_ raw: Any?) -> String? {
        let text: String
        if let value = raw as? String {
            text = value
        } else if let value = PriceJSON.int(raw) {
            text = String(value)
        } else {
            return nil
        }
        let parts = text.split(separator: "+").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !parts.isEmpty else { return nil }
        let labels = parts.map { part -> String in
            let upper = part.uppercased()
            if upper.range(of: #"^[PST]\d+$"#, options: .regularExpression) != nil {
                return upper
            }
            return part
        }
        return labels.joined(separator: " + ")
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
