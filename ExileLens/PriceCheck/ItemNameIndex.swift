import Foundation

struct ItemSuggestion: Equatable {
    enum Kind: String {
        case unique
        case gem
        case base
        case other
    }

    var zhName: String
    var enName: String
    var zhBase: String?
    var enBase: String?
    var namespace: String
    var category: String?
    var uniqueBase: String?
    var kind: Kind

    var usesNameQuery: Bool { namespace == "UNIQUE" }

    var displayName: String {
        switch DisplayLanguage.current {
        case .zhHant:
            if kind == .unique, let zhBase, !zhBase.isEmpty, !zhName.contains(zhBase) { return "\(zhName) \(zhBase)" }
            return zhName
        case .english:
            if kind == .unique, let enBase, !enBase.isEmpty, !enName.contains(enBase) { return "\(enName) \(enBase)" }
            return enName
        }
    }

    var displayTitle: String { displayName }

    var kindTitle: String {
        switch kind {
        case .unique: return DisplayLanguage.current == .zhHant ? "傳奇" : "Unique"
        case .gem: return DisplayLanguage.current == .zhHant ? "技能" : "Gem"
        case .base: return DisplayLanguage.current == .zhHant ? "基底" : "Base"
        case .other: return DisplayLanguage.current == .zhHant ? "物品" : "Item"
        }
    }
}

final class ItemNameIndex {
    static let shared = ItemNameIndex()

    private var loaded = false
    private var suggestions: [ItemSuggestion] = []

    func suggest(_ raw: String, limit: Int = 20) -> [ItemSuggestion] {
        loadIfNeeded()
        let query = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        var ranked: [(Int, Int, ItemSuggestion)] = []
        for item in suggestions {
            let ranks = [
                rank(query, item.displayName),
                rank(query, item.zhName),
                rank(query, item.enName),
                rank(query, item.zhBase ?? ""),
                rank(query, item.enBase ?? ""),
                FuzzyMatch.rank(query: query, candidate: TradeCategoryCatalog.label(forItemCategory: item.category)),
            ].compactMap { $0 }
            guard let rank = ranks.min() else { continue }
            ranked.append((rank, item.displayName.count, item))
        }
        ranked.sort { left, right in
            if left.0 != right.0 { return left.0 < right.0 }
            if left.1 != right.1 { return left.1 < right.1 }
            return left.2.displayName < right.2.displayName
        }
        var seen = Set<String>()
        var result: [ItemSuggestion] = []
        for entry in ranked {
            let key = "\(entry.2.namespace)::\(entry.2.enName)::\(entry.2.enBase ?? "")::\(entry.2.displayName)"
            if seen.contains(key) { continue }
            seen.insert(key)
            result.append(entry.2)
            if result.count == limit { break }
        }
        return result
    }

    func exactMatch(_ raw: String) -> ItemSuggestion? {
        loadIfNeeded()
        let query = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return nil }
        let folded = compact(query)
        let matches = suggestions.filter {
            compact($0.displayName) == folded
                || compact($0.zhName) == folded
                || compact($0.enName) == folded
        }
        let uniqueKeys = Set(matches.map { "\($0.namespace)::\($0.enName)::\($0.enBase ?? "")" })
        guard uniqueKeys.count == 1 else { return nil }
        return matches.first
    }

    func resolvedSelection(text: String, selected: ItemSuggestion?) -> ItemSuggestion? {
        if let selected { return selected }
        return exactMatch(text)
    }

    private func rank(_ query: String, _ candidate: String) -> Int? {
        guard !candidate.isEmpty else { return nil }
        if let direct = FuzzyMatch.rank(query: query, candidate: candidate) { return direct }
        let compactQuery = compact(query)
        let compactCandidate = compact(candidate)
        if compactCandidate == compactQuery { return 0 }
        if compactCandidate.contains(compactQuery), compactQuery.count >= 2 { return 2 }
        return nil
    }

    private func compact(_ text: String) -> String {
        FuzzyMatch.normalize(text).replacingOccurrences(of: " ", with: "")
    }

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        let official = officialSuggestions()
        suggestions = official.isEmpty ? bundledSuggestions() : official
    }

    private func officialSuggestions() -> [ItemSuggestion] {
        guard let chinese = try? ParserDataStore.shared.languageData("cmn-Hant"),
              let english = try? ParserDataStore.shared.languageData("en") else { return [] }
        var baseByChinese: [String: ItemRecord] = [:]
        for item in chinese.items where item.namespace == "ITEM" || item.namespace == "GEM" {
            baseByChinese[item.name] = item
        }
        var uniqueByNameBase: [String: ItemRecord] = [:]
        for item in chinese.items where item.namespace == "UNIQUE" {
            uniqueByNameBase["\(item.name)::\(item.uniqueBase ?? "")"] = item
        }
        var built: [ItemSuggestion] = []
        for group in OfficialTradeData.items(language: .zhHant) {
            for entry in group["entries"] as? [[String: Any]] ?? [] {
                let zhType = entry["type"] as? String ?? ""
                let zhName = entry["name"] as? String
                let unique = ((entry["flags"] as? [String: Any])?["unique"] as? Bool) == true
                if unique, let zhName {
                    let base = baseByChinese[zhType]
                    let englishBase = base?.refName ?? ""
                    guard let uniqueRecord = uniqueByNameBase["\(zhName)::\(englishBase)"] ?? chinese.items.first(where: { $0.namespace == "UNIQUE" && $0.name == zhName && ($0.uniqueBase == englishBase || englishBase.isEmpty) }) else { continue }
                    let legacy = (entry["disc"] as? String) == "legacy"
                    let zhLabel = (entry["text"] as? String) ?? "\(zhName) \(zhType)"
                    built.append(ItemSuggestion(
                        zhName: legacy ? zhLabel : zhName,
                        enName: uniqueRecord.refName,
                        zhBase: zhType,
                        enBase: englishBase.isEmpty ? uniqueRecord.uniqueBase : englishBase,
                        namespace: "UNIQUE",
                        category: base?.category,
                        uniqueBase: englishBase.isEmpty ? uniqueRecord.uniqueBase : englishBase,
                        kind: .unique
                    ))
                } else if !zhType.isEmpty, let record = baseByChinese[zhType] {
                    built.append(ItemSuggestion(
                        zhName: zhType,
                        enName: record.refName,
                        zhBase: nil,
                        enBase: nil,
                        namespace: record.namespace,
                        category: record.category,
                        uniqueBase: nil,
                        kind: record.namespace == "GEM" ? .gem : .base
                    ))
                }
            }
        }
        _ = english
        return built
    }

    private func bundledSuggestions() -> [ItemSuggestion] {
        guard let chinese = try? ParserDataStore.shared.languageData("cmn-Hant"),
              let english = try? ParserDataStore.shared.languageData("en") else { return [] }
        var englishByKey: [String: ItemRecord] = [:]
        for item in english.items {
            englishByKey["\(item.namespace)::\(item.refName)"] = item
        }
        var chineseBase: [String: String] = [:]
        for item in chinese.items where item.namespace == "ITEM" {
            chineseBase[item.refName] = item.name
        }
        var built: [ItemSuggestion] = []
        for item in chinese.items {
            let englishItem = englishByKey["\(item.namespace)::\(item.refName)"]
            let enName = englishItem?.refName ?? item.refName
            guard !enName.isEmpty else { continue }
            let enBase = item.uniqueBase ?? englishItem?.uniqueBase
            built.append(ItemSuggestion(
                zhName: item.name,
                enName: enName,
                zhBase: enBase.flatMap { chineseBase[$0] },
                enBase: enBase,
                namespace: item.namespace,
                category: item.category ?? englishItem?.category,
                uniqueBase: enBase,
                kind: item.namespace == "UNIQUE" ? .unique : (item.namespace == "GEM" ? .gem : .base)
            ))
        }
        return built
    }
}
