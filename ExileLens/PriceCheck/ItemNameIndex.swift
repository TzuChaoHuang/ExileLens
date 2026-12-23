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
    var namespace: String
    var category: String?
    var uniqueBase: String?
    var kind: Kind

    var usesNameQuery: Bool { namespace == "UNIQUE" }

    var displayName: String {
        switch DisplayLanguage.current {
        case .zhHant: return zhName
        case .english: return enName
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
                FuzzyMatch.rank(query: query, candidate: item.zhName),
                FuzzyMatch.rank(query: query, candidate: item.enName),
                FuzzyMatch.rank(query: query, candidate: TradeCategoryCatalog.label(forItemCategory: item.category)),
            ].compactMap { $0 }
            guard let rank = ranks.min() else { continue }
            ranked.append((rank, item.displayName.count, item))
        }
        ranked.sort { left, right in
            if left.0 != right.0 { return left.0 < right.0 }
            if left.1 != right.1 { return left.1 < right.1 }
            return left.2.enName < right.2.enName
        }
        var seen = Set<String>()
        var result: [ItemSuggestion] = []
        for entry in ranked {
            let key = "\(entry.2.namespace)::\(entry.2.enName)"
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
        let folded = FuzzyMatch.normalize(query)
        let matches = suggestions.filter {
            FuzzyMatch.normalize($0.zhName) == folded || FuzzyMatch.normalize($0.enName) == folded
        }
        let uniqueNames = Set(matches.map { "\($0.namespace)::\($0.enName)" })
        guard uniqueNames.count == 1 else { return nil }
        return matches.first
    }

    func resolvedSelection(text: String, selected: ItemSuggestion?) -> ItemSuggestion? {
        if let selected { return selected }
        return exactMatch(text)
    }

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        guard let chinese = try? ParserDataStore.shared.languageData("cmn-Hant"),
              let english = try? ParserDataStore.shared.languageData("en") else { return }
        var englishByKey: [String: ItemRecord] = [:]
        for item in english.items {
            englishByKey["\(item.namespace)::\(item.refName)"] = item
        }
        var built: [ItemSuggestion] = []
        var seen = Set<String>()
        for item in chinese.items {
            let key = "\(item.namespace)::\(item.refName)"
            if seen.contains(key) { continue }
            seen.insert(key)
            let englishItem = englishByKey[key]
            let enName = englishItem?.refName ?? item.refName
            guard !enName.isEmpty else { continue }
            built.append(ItemSuggestion(
                zhName: item.name,
                enName: enName,
                namespace: item.namespace,
                category: item.category ?? englishItem?.category,
                uniqueBase: item.uniqueBase ?? englishItem?.uniqueBase,
                kind: kind(for: item.namespace)
            ))
        }
        suggestions = built
    }

    private func kind(for namespace: String) -> ItemSuggestion.Kind {
        switch namespace {
        case "UNIQUE": return .unique
        case "GEM": return .gem
        case "ITEM": return .base
        default: return .other
        }
    }
}
