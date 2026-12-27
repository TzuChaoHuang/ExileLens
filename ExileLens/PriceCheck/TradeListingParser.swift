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
        parseFetch(json) ?? []
    }

    static func parseFetch(_ json: Any?) -> [TradeListing]? {
        guard let object = json as? [String: Any],
              let rows = object["result"] as? [Any] else { return nil }
        var parsed: [TradeListing] = []
        for row in rows {
            guard let object = row as? [String: Any], let listing = parseRow(object) else { return nil }
            parsed.append(listing)
        }
        return parsed
    }

    static func parseRow(_ row: [String: Any]) -> TradeListing? {
        guard let id = row["id"] as? String,
              let item = row["item"] as? [String: Any],
              let listing = row["listing"] as? [String: Any] else { return nil }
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
        let quality = listingQuality(item["properties"])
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
            modLines: mods,
            icon: item["icon"] as? String,
            whisper: listing["whisper"] as? String,
            flags: listingFlags(item),
            quality: quality.value,
            qualityKind: quality.kind,
            sockets: listingSockets(item),
            extended: listingExtended(extended)
        )
    }

    static func modLines(_ raw: Any?, kind: String? = nil, extended: [String: Any]? = nil) -> [TradeListingMod] {
        guard let array = raw as? [Any] else { return [] }
        return array.compactMap { entry in
            if let text = entry as? String {
                let cleaned = plain(text)
                guard !cleaned.isEmpty else { return nil }
                let hashes = identityHashes(text: cleaned, hash: nil, tradeId: nil, kind: kind)
                return TradeListingMod(
                    text: cleaned,
                    hash: nil,
                    tradeId: nil,
                    tier: extendedTier(kind: kind, hashes: hashes, extended: extended),
                    kind: kind
                )
            }
            if let object = entry as? [String: Any], let description = object["description"] as? String {
                let cleaned = plain(description)
                guard !cleaned.isEmpty else { return nil }
                let hash = object["hash"] as? String
                let attached = nestedTier(object["mods"]) ?? normalizedTier(object["tier"])
                let hashes = identityHashes(text: cleaned, hash: hash, tradeId: tradeId(from: hash), kind: kind)
                let tier = attached ?? extendedTier(kind: kind, hashes: hashes, extended: extended)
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

    private static func identityHashes(text: String, hash: String?, tradeId: String?, kind: String?) -> [String] {
        var hashes: [String] = []
        if let hash, !hash.isEmpty { hashes.append(hash) }
        if let tradeId, !tradeId.isEmpty { hashes.append(tradeId) }
        if hashes.isEmpty {
            for stat in ItemTranslator.matchingStats(line: text) {
                if let kind, let ids = stat.tradeIds[kind], !ids.isEmpty {
                    hashes.append(contentsOf: ids)
                } else {
                    hashes.append(contentsOf: stat.tradeIds.values.flatMap { $0 })
                }
            }
        }
        var seen = Set<String>()
        return hashes.filter { seen.insert(normalizedHash($0)).inserted }
    }

    private static func extendedTier(kind: String?, hashes: [String], extended: [String: Any]?) -> String? {
        guard let kind, let extended, !hashes.isEmpty else { return nil }
        let mods = ((extended["mods"] as? [String: Any])?[kind] as? [[String: Any]]) ?? []
        guard !mods.isEmpty else { return nil }
        if let entries = (extended["hashes"] as? [String: Any])?[kind] as? [Any] {
            var labels: [String] = []
            var matchedHashes = Set<String>()
            for entry in entries {
                guard let pair = entry as? [Any], pair.count >= 2, let entryHash = pair[0] as? String else { continue }
                guard hashes.contains(where: { sameHash($0, entryHash) }) else { continue }
                if pair[1] is NSNull { continue }
                guard let indexes = pair[1] as? [Any] else { continue }
                var entryLabels: [String] = []
                for value in indexes {
                    guard let index = PriceJSON.int(value), mods.indices.contains(index),
                          let label = normalizedTier(mods[index]["tier"]) else { continue }
                    if !entryLabels.contains(label) { entryLabels.append(label) }
                    if !labels.contains(label) { labels.append(label) }
                }
                if !entryLabels.isEmpty {
                    matchedHashes.insert(normalizedHash(entryHash))
                }
            }
            if matchedHashes.count > 1 && labels.count > 1 { return nil }
            if labels.count == 1 { return labels[0] }
            if labels.count > 1 { return labels.joined(separator: " + ") }
        }
        let magnitudeMatches = mods.compactMap { mod -> String? in
            let magnitudes = mod["magnitudes"] as? [[String: Any]] ?? []
            let matched = magnitudes.contains { magnitude in
                guard let value = magnitude["hash"] as? String else { return false }
                return hashes.contains(where: { sameHash($0, value) })
            }
            return matched ? normalizedTier(mod["tier"]) : nil
        }
        let unique = Array(Set(magnitudeMatches))
        if unique.count == 1 { return unique[0] }
        return nil
    }

    static func normalizedHash(_ raw: String) -> String {
        raw.hasPrefix("stat.") ? String(raw.dropFirst(5)) : raw
    }

    static func sameHash(_ left: String, _ right: String) -> Bool {
        normalizedHash(left) == normalizedHash(right)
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

    private static func listingFlags(_ item: [String: Any]) -> [String] {
        var flags: [String] = []
        if item["doubleCorrupted"] as? Bool == true {
            flags.append("twice-corrupted")
        } else if item["corrupted"] as? Bool == true {
            flags.append("corrupted")
        }
        let status = ["desecrated", "duplicated", "split", "sanctified", "unmodifiable"]
        for key in status where item[key] as? Bool == true {
            flags.append(key == "duplicated" ? "mirrored" : key)
        }
        let hashes = ((item["extended"] as? [String: Any])?["hashes"] as? [String: Any])?["fractured"] as? [Any]
        if let hashes, !hashes.isEmpty {
            flags.append("fractured")
        }
        if item["identified"] as? Bool == false {
            flags.append("unidentified")
        }
        return flags
    }

    private static func listingQuality(_ raw: Any?) -> (value: Int?, kind: String?) {
        guard let rows = raw as? [[String: Any]] else { return (nil, nil) }
        for row in rows {
            let label = plain(row["name"] as? String ?? "")
            guard label.hasPrefix("Quality") || label.hasPrefix("品質") else { continue }
            var value = ""
            if let values = row["values"] as? [Any], let first = values.first {
                if let pair = first as? [Any], let text = pair.first as? String {
                    value = plain(text)
                } else if let text = first as? String {
                    value = plain(text)
                }
            }
            let digits = value.replacingOccurrences(of: "+", with: "").replacingOccurrences(of: "%", with: "")
            let kind = label.split(separator: "(").dropFirst().first.map { String($0).replacingOccurrences(of: ")", with: "").replacingOccurrences(of: " Modifiers", with: "") }
            return (Int(digits), kind)
        }
        return (nil, nil)
    }

    private static func listingSockets(_ item: [String: Any]) -> Int {
        let sockets = item["sockets"] as? [[String: Any]] ?? []
        return sockets.filter { ($0["type"] as? String) == "rune" || $0["type"] == nil }.count
    }

    private static func listingExtended(_ raw: [String: Any]?) -> [String: Double] {
        guard let raw else { return [:] }
        var values: [String: Double] = [:]
        for key in ["dps", "pdps", "edps", "ar", "ev", "es", "ward", "block", "spirit"] {
            if let number = PriceJSON.double(raw[key]), number > 0 {
                values[key] = number.rounded()
            }
        }
        return values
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
