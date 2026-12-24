import Foundation

struct StatSuggestion: Equatable {
    var tradeId: String
    var group: String
    var zhText: String
    var enText: String
    var qualifier: String

    var displayText: String {
        let base: String
        switch DisplayLanguage.current {
        case .zhHant: base = zhText
        case .english: base = enText
        }
        return qualifier.isEmpty ? base : "\(base) · \(qualifier)"
    }
}

final class StatNameIndex {
    static let shared = StatNameIndex()

    private var loaded = false
    private var stats: [StatSuggestion] = []

    func suggest(_ raw: String, group: String? = nil, limit: Int = 12) -> [StatSuggestion] {
        loadIfNeeded()
        let query = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        var ranked: [(Int, Int, StatSuggestion)] = []
        for stat in stats {
            if let group, !group.isEmpty, stat.group != group { continue }
            let ranks = [
                FuzzyMatch.rank(query: query, candidate: stat.zhText),
                FuzzyMatch.rank(query: query, candidate: stat.enText),
                FuzzyMatch.rank(query: query, candidate: stat.displayText),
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
        let official = officialStats()
        stats = official.isEmpty ? bundledStats() : official
    }

    private func officialStats() -> [StatSuggestion] {
        let groups = OfficialTradeData.statsZH()
        guard !groups.isEmpty else { return [] }
        var englishById: [String: String] = [:]
        if let english = try? ParserDataStore.shared.languageData("en") {
            for stat in english.allStats {
                let text = displayText(stat)
                for id in stat.tradeIds.values.flatMap({ $0 }) where englishById[id] == nil {
                    englishById[id] = text
                }
            }
        }
        var built: [StatSuggestion] = []
        var labelCounts: [String: Int] = [:]
        for group in groups {
            let groupId = group["id"] as? String ?? ""
            let groupLabel = group["label"] as? String ?? groupId
            for entry in group["entries"] as? [[String: Any]] ?? [] {
                guard let tradeId = entry["id"] as? String else { continue }
                let raw = entry["text"] as? String ?? tradeId
                let zh = clean(raw)
                labelCounts["\(groupId)::\(zh)", default: 0] += 1
                built.append(StatSuggestion(
                    tradeId: tradeId,
                    group: groupId,
                    zhText: zh,
                    enText: englishById[tradeId.split(separator: "|").first.map(String.init) ?? tradeId] ?? zh,
                    qualifier: groupLabel
                ))
            }
        }
        for index in built.indices {
            let key = "\(built[index].group)::\(built[index].zhText)"
            var parts = [groupShort(built[index].group)]
            if (labelCounts[key] ?? 0) > 1 {
                parts.append(localQualifier(built[index].tradeId))
            }
            built[index].qualifier = parts.filter { !$0.isEmpty }.joined(separator: " · ")
        }
        return built
    }

    private func bundledStats() -> [StatSuggestion] {
        guard let chinese = try? ParserDataStore.shared.languageData("cmn-Hant"),
              let english = try? ParserDataStore.shared.languageData("en") else { return [] }
        var englishByRef: [String: StatRecord] = [:]
        for stat in english.allStats where englishByRef[stat.ref] == nil {
            englishByRef[stat.ref] = stat
        }
        var built: [StatSuggestion] = []
        var seen = Set<String>()
        for stat in chinese.allStats {
            guard let tradeId = stat.tradeIds["explicit"]?.first ?? stat.tradeIds.values.flatMap({ $0 }).first else { continue }
            if seen.contains(tradeId) { continue }
            seen.insert(tradeId)
            built.append(StatSuggestion(
                tradeId: tradeId,
                group: "explicit",
                zhText: displayText(stat),
                enText: displayText(englishByRef[stat.ref] ?? stat),
                qualifier: localQualifier(tradeId)
            ))
        }
        return built
    }

    private func groupShort(_ group: String) -> String {
        switch group {
        case "pseudo": return "偽"
        case "explicit": return "隨機"
        case "implicit": return "固定"
        case "fractured": return "破裂"
        case "crafted": return "工藝"
        case "enchant": return "附魔"
        case "rune": return "增幅"
        case "desecrated": return "褻瀆"
        case "sanctum": return "聖域"
        case "skill": return "技能"
        default: return group
        }
    }

    private func localQualifier(_ tradeId: String) -> String {
        let hash = tradeId.split(separator: ".").last.map(String.init) ?? tradeId
        switch hash {
        case "stat_3484657501", "stat_4052037485": return "局部"
        case "stat_809229260", "stat_3489782002": return "全域"
        case "stat_2704225257": return "胸甲"
        case "stat_3981240776": return "裝備"
        case "stat_1416406066": return "裝備"
        case "stat_3984865854": return "胸甲"
        default: return String(hash.suffix(4))
        }
    }

    private func displayText(_ stat: StatRecord) -> String {
        clean(stat.matchers.first?.string ?? stat.ref)
    }

    private func clean(_ raw: String) -> String {
        raw.replacingOccurrences(of: "#", with: "")
            .replacingOccurrences(of: "+", with: "")
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
