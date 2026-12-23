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

    var displayTitle: String {
        zhName == enName ? zhName : "\(zhName)    \(enName)"
    }

    var kindTitle: String {
        switch kind {
        case .unique: return "傳奇"
        case .gem: return "技能"
        case .base: return "基底"
        case .other: return "物品"
        }
    }
}

final class ItemNameIndex {
    static let shared = ItemNameIndex()

    private var loaded = false
    private var suggestions: [ItemSuggestion] = []

    func suggest(_ raw: String, limit: Int = 12) -> [ItemSuggestion] {
        loadIfNeeded()
        let query = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        let folded = query.lowercased()
        var ranked: [(Int, Int, ItemSuggestion)] = []
        for item in suggestions {
            let zh = item.zhName
            let en = item.enName.lowercased()
            let rank: Int
            if zh == query || en == folded {
                rank = 0
            } else if zh.hasPrefix(query) || en.hasPrefix(folded) {
                rank = 1
            } else if zh.contains(query) || en.contains(folded) {
                rank = 2
            } else {
                continue
            }
            ranked.append((rank, item.enName.count, item))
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
        let folded = query.lowercased()
        let matches = suggestions.filter { $0.zhName == query || $0.enName.lowercased() == folded }
        let uniqueNames = Set(matches.map { "\($0.namespace)::\($0.enName)" })
        guard uniqueNames.count == 1 else { return nil }
        return matches.first
    }

    func resolvedSelection(text: String, selected: ItemSuggestion?) -> ItemSuggestion? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let selected {
            if trimmed == selected.zhName || trimmed.caseInsensitiveCompare(selected.enName) == .orderedSame || trimmed == selected.displayTitle {
                return selected
            }
        }
        return exactMatch(trimmed)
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
