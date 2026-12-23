import Foundation

struct StatSuggestion: Equatable {
    var tradeId: String
    var zhText: String
    var enText: String

    var displayText: String {
        switch DisplayLanguage.current {
        case .zhHant: return zhText
        case .english: return enText
        }
    }
}

final class StatNameIndex {
    static let shared = StatNameIndex()

    private var loaded = false
    private var stats: [StatSuggestion] = []

    func suggest(_ raw: String, limit: Int = 12) -> [StatSuggestion] {
        loadIfNeeded()
        let query = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        var ranked: [(Int, Int, StatSuggestion)] = []
        for stat in stats {
            let ranks = [
                FuzzyMatch.rank(query: query, candidate: stat.zhText),
                FuzzyMatch.rank(query: query, candidate: stat.enText),
            ].compactMap { $0 }
            guard let rank = ranks.min() else { continue }
            ranked.append((rank, stat.displayText.count, stat))
        }
        ranked.sort { left, right in
            if left.0 != right.0 { return left.0 < right.0 }
            if left.1 != right.1 { return left.1 < right.1 }
            return left.2.tradeId < right.2.tradeId
        }
        return Array(ranked.prefix(limit).map(\.2))
    }

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        guard let chinese = try? ParserDataStore.shared.languageData("cmn-Hant"),
              let english = try? ParserDataStore.shared.languageData("en") else { return }
        var englishByRef: [String: StatRecord] = [:]
        for stat in english.allStats where englishByRef[stat.ref] == nil {
            englishByRef[stat.ref] = stat
        }
        var seen = Set<String>()
        var built: [StatSuggestion] = []
        for stat in chinese.allStats {
            guard let tradeId = preferredTradeId(stat) else { continue }
            if seen.contains(tradeId) { continue }
            seen.insert(tradeId)
            let zh = displayText(stat)
            let en = displayText(englishByRef[stat.ref] ?? stat)
            guard !zh.isEmpty || !en.isEmpty else { continue }
            built.append(StatSuggestion(tradeId: tradeId, zhText: zh.isEmpty ? en : zh, enText: en.isEmpty ? zh : en))
        }
        stats = built
    }

    private func preferredTradeId(_ stat: StatRecord) -> String? {
        if let explicit = stat.tradeIds["explicit"]?.first { return explicit }
        for key in ["pseudo", "implicit", "fractured", "crafted", "enchant", "rune", "desecrated"] {
            if let id = stat.tradeIds[key]?.first { return id }
        }
        return stat.tradeIds.values.flatMap { $0 }.first
    }

    private func displayText(_ stat: StatRecord) -> String {
        let raw = stat.matchers.first?.string ?? stat.ref
        return raw.replacingOccurrences(of: "#", with: "").replacingOccurrences(of: "  ", with: " ").trimmingCharacters(in: .whitespaces)
    }
}
