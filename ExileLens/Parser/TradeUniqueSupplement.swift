import Foundation

enum TradeUniqueSupplement {
    static func missingRecords(language: String, existing: [ItemRecord]) -> [ItemRecord] {
        let chineseItems = language == "cmn-Hant" ? existing : loadItems("cmn-Hant")
        let englishItems = language == "en" ? existing : loadItems("en")
        guard !chineseItems.isEmpty, !englishItems.isEmpty else { return [] }

        var chineseBaseByName: [String: ItemRecord] = [:]
        for item in chineseItems where item.namespace == "ITEM" {
            chineseBaseByName[item.name] = item
        }
        var englishBaseByRef: [String: ItemRecord] = [:]
        for item in englishItems where item.namespace == "ITEM" {
            if englishBaseByRef[item.refName] == nil {
                englishBaseByRef[item.refName] = item
            }
        }

        var existingKeys = Set(existing.compactMap { item -> String? in
            guard item.namespace == "UNIQUE" else { return nil }
            return "\(item.name)::\(item.uniqueBase ?? "")"
        })
        var parserUniqueByNameBase: [String: ItemRecord] = [:]
        var parserNamesByChinese: [String: Set<String>] = [:]
        for item in chineseItems where item.namespace == "UNIQUE" {
            parserUniqueByNameBase["\(item.name)::\(item.uniqueBase ?? "")"] = item
            parserNamesByChinese[item.name, default: []].insert(item.refName)
        }

        let zhGroups = OfficialTradeData.items(language: .zhHant)
        let enGroups = OfficialTradeData.items(language: .english)
        guard !zhGroups.isEmpty, !enGroups.isEmpty else { return [] }

        var added: [ItemRecord] = []
        var addedKeys = Set<String>()
        for group in zhGroups {
            let groupId = group["id"] as? String ?? ""
            let zhEntries = group["entries"] as? [[String: Any]] ?? []
            let enEntries = enGroups.first(where: { ($0["id"] as? String) == groupId })?["entries"] as? [[String: Any]] ?? []
            let englishNames = resolveEnglishNames(
                zhEntries: zhEntries,
                enEntries: enEntries,
                chineseBaseByName: chineseBaseByName,
                parserUniqueByNameBase: parserUniqueByNameBase,
                parserNamesByChinese: parserNamesByChinese
            )
            let zhUniques = zhEntries.filter { (($0["flags"] as? [String: Any])?["unique"] as? Bool) == true }
            for (index, entry) in zhUniques.enumerated() {
                guard let zhName = entry["name"] as? String, !zhName.isEmpty,
                      let zhType = entry["type"] as? String,
                      let englishName = englishNames[index], !englishName.isEmpty,
                      let chineseBase = chineseBaseByName[zhType] else { continue }
                let englishBase = chineseBase.refName
                guard englishBaseByRef[englishBase] != nil else { continue }
                let category = chineseBase.category ?? englishBaseByRef[englishBase]?.category
                if language == "cmn-Hant" {
                    let key = "\(zhName)::\(englishBase)"
                    if !existingKeys.contains(key), addedKeys.insert(key).inserted {
                        added.append(record(name: zhName, refName: englishName, uniqueBase: englishBase, category: category))
                        existingKeys.insert(key)
                    }
                } else if language == "en" {
                    let key = "\(englishName)::\(englishBase)"
                    if !existingKeys.contains(key), addedKeys.insert(key).inserted {
                        added.append(record(name: englishName, refName: englishName, uniqueBase: englishBase, category: category))
                        existingKeys.insert(key)
                    }
                }
            }
        }

        if language == "en" {
            for group in enGroups {
                for entry in group["entries"] as? [[String: Any]] ?? [] {
                    guard ((entry["flags"] as? [String: Any])?["unique"] as? Bool) == true,
                          let englishName = entry["name"] as? String, !englishName.isEmpty,
                          let englishBase = entry["type"] as? String,
                          englishBaseByRef[englishBase] != nil else { continue }
                    let key = "\(englishName)::\(englishBase)"
                    if existingKeys.contains(key) || !addedKeys.insert(key).inserted { continue }
                    added.append(record(
                        name: englishName,
                        refName: englishName,
                        uniqueBase: englishBase,
                        category: englishBaseByRef[englishBase]?.category
                    ))
                    existingKeys.insert(key)
                }
            }
        }
        return added
    }

    private static func record(name: String, refName: String, uniqueBase: String, category: String?) -> ItemRecord {
        var raw: [String: Any] = [
            "name": name,
            "refName": refName,
            "namespace": "UNIQUE",
            "unique": ["base": uniqueBase],
        ]
        if let category {
            raw["craftable"] = ["category": category]
        }
        return ItemRecord(
            name: name,
            refName: refName,
            namespace: "UNIQUE",
            icon: "",
            tags: [],
            category: category,
            uniqueBase: uniqueBase,
            armourAR: nil,
            armourEV: nil,
            armourES: nil,
            mapTier: nil,
            raw: raw
        )
    }

    private static func resolveEnglishNames(
        zhEntries: [[String: Any]],
        enEntries: [[String: Any]],
        chineseBaseByName: [String: ItemRecord],
        parserUniqueByNameBase: [String: ItemRecord],
        parserNamesByChinese: [String: Set<String>]
    ) -> [String?] {
        let zhUniques = zhEntries.filter { (($0["flags"] as? [String: Any])?["unique"] as? Bool) == true }
        let enUniques = enEntries.filter { (($0["flags"] as? [String: Any])?["unique"] as? Bool) == true }
        var names = Array<String?>(repeating: nil, count: zhUniques.count)
        for (index, entry) in zhUniques.enumerated() {
            let zhName = entry["name"] as? String ?? ""
            let englishBase = chineseBaseByName[entry["type"] as? String ?? ""]?.refName ?? ""
            if let record = parserUniqueByNameBase["\(zhName)::\(englishBase)"] {
                names[index] = record.refName
            } else if parserNamesByChinese[zhName]?.count == 1 {
                names[index] = parserNamesByChinese[zhName]?.first
            }
        }
        let bases = Set(zhUniques.compactMap { chineseBaseByName[$0["type"] as? String ?? ""]?.refName })
        for base in bases {
            let zhCurrent = zhUniques.indices.filter {
                chineseBaseByName[zhUniques[$0]["type"] as? String ?? ""]?.refName == base
                    && (zhUniques[$0]["disc"] as? String) != "legacy"
            }
            let enCurrent = enUniques.filter {
                ($0["type"] as? String) == base && ($0["disc"] as? String) != "legacy"
            }
            guard zhCurrent.count == enCurrent.count, !zhCurrent.isEmpty else { continue }
            for (offset, zhIndex) in zhCurrent.enumerated() where names[zhIndex] == nil {
                names[zhIndex] = enCurrent[offset]["name"] as? String
            }
        }
        for (index, entry) in zhUniques.enumerated() where names[index] == nil {
            let zhName = entry["name"] as? String
            let zhType = entry["type"] as? String
            if let match = zhUniques.indices.first(where: {
                names[$0] != nil && zhUniques[$0]["name"] as? String == zhName && zhUniques[$0]["type"] as? String == zhType
            }) {
                names[index] = names[match]
            }
        }
        return names
    }

    private static func loadItems(_ language: String) -> [ItemRecord] {
        let url = BundledDataStore.shared.root.appendingPathComponent("ee2/\(language)/items.ndjson")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        var items: [ItemRecord] = []
        for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
            guard let data = line.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let name = object["name"] as? String,
                  let refName = object["refName"] as? String,
                  let namespace = object["namespace"] as? String else { continue }
            let craftable = object["craftable"] as? [String: Any]
            let unique = object["unique"] as? [String: Any]
            items.append(ItemRecord(
                name: name,
                refName: refName,
                namespace: namespace,
                icon: object["icon"] as? String ?? "",
                tags: object["tags"] as? [String] ?? [],
                category: craftable?["category"] as? String,
                uniqueBase: unique?["base"] as? String,
                armourAR: nil,
                armourEV: nil,
                armourES: nil,
                mapTier: nil,
                raw: object
            ))
        }
        return items
    }
}
