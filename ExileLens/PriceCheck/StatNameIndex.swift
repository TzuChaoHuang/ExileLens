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
            let display = DisplayLanguage.current == .zhHant ? stat.displayText : stat.enText
            let fields = DisplayLanguage.current == .zhHant ? [stat.zhText, stat.displayText] : [stat.enText, stat.displayText]
            guard fields.contains(where: { TextMatch.contains(query, in: $0) }) else { continue }
            let rank = TextMatch.equals(query, display) ? 0 : (display.lowercased().hasPrefix(query.lowercased()) ? 1 : 2)
            ranked.append((rank, display.count, stat))
        }
        ranked.sort { left, right in
            if left.0 != right.0 { return left.0 < right.0 }
            if left.1 != right.1 { return left.1 < right.1 }
            return left.2.tradeId < right.2.tradeId
        }
        return Array(ranked.prefix(limit).map(\.2))
    }

    func allDisplayTexts() -> [String] {
        loadIfNeeded()
        return stats.map(\.displayText)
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
                    qualifier: groupShort(groupId)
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
        distinguishCollisions(&built)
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
        distinguishCollisions(&built)
        return built
    }

    private func distinguishCollisions(_ stats: inout [StatSuggestion]) {
        var counts: [String: Int] = [:]
        for stat in stats { counts[stat.displayText, default: 0] += 1 }
        for index in stats.indices where (counts[stats[index].displayText] ?? 0) > 1 {
            let extra = collisionQualifier(stats[index])
            if !extra.isEmpty, !stats[index].qualifier.contains(extra) {
                stats[index].qualifier = [stats[index].qualifier, extra].filter { !$0.isEmpty }.joined(separator: " · ")
            }
        }
        counts.removeAll()
        for stat in stats { counts[stat.displayText, default: 0] += 1 }
        for index in stats.indices where (counts[stats[index].displayText] ?? 0) > 1 {
            let english = stats[index].enText
            if !english.isEmpty, english != stats[index].zhText, !stats[index].qualifier.contains(english) {
                stats[index].qualifier = [stats[index].qualifier, english].filter { !$0.isEmpty }.joined(separator: " · ")
            }
        }
        counts.removeAll()
        for stat in stats { counts[stat.displayText, default: 0] += 1 }
        for index in stats.indices where (counts[stats[index].displayText] ?? 0) > 1 {
            if !stats[index].qualifier.contains(stats[index].tradeId) {
                stats[index].qualifier = [stats[index].qualifier, stats[index].tradeId].filter { !$0.isEmpty }.joined(separator: " · ")
            }
        }
    }

    private func collisionQualifier(_ stat: StatSuggestion) -> String {
        switch stat.tradeId {
        case "pseudo.pseudo_total_all_attributes": return UIStrings.text(.statAllAttributes)
        case "pseudo.pseudo_total_attributes": return UIStrings.text(.statAttributeTotal)
        case "skill.lightning_bolt": return UIStrings.text(.statSkillGem)
        case "skill.unique_breach_lightning_bolt": return UIStrings.text(.statUniqueSkill)
        default:
            if stat.tradeId.contains("unique") { return UIStrings.text(.statUniqueSkill) }
            return ""
        }
    }

    private func groupShort(_ group: String) -> String {
        switch group {
        case "pseudo": return UIStrings.text(.statPseudo)
        case "explicit": return UIStrings.text(.statExplicit)
        case "implicit": return UIStrings.text(.kindImplicit)
        case "fractured": return UIStrings.text(.kindFractured)
        case "crafted": return UIStrings.text(.kindCrafted)
        case "enchant": return UIStrings.text(.kindEnchant)
        case "rune": return UIStrings.text(.kindRune)
        case "desecrated": return UIStrings.text(.kindDesecrated)
        case "sanctum": return UIStrings.text(.statSanctum)
        case "skill": return UIStrings.text(.statSkill)
        default: return group
        }
    }

    private func localQualifier(_ tradeId: String) -> String {
        let hash = tradeId.split(separator: ".").last.map(String.init) ?? tradeId
        let bare = hash.split(separator: "|").first.map(String.init) ?? hash
        switch bare {
        case "stat_3484657501", "stat_4052037485": return UIStrings.text(.statLocal)
        case "stat_809229260", "stat_3489782002": return UIStrings.text(.statGlobal)
        case "stat_2704225257", "stat_3984865854": return UIStrings.text(.statChest)
        case "stat_3981240776", "stat_1416406066": return UIStrings.text(.statEquipment)
        default:
            if tradeId.contains("unique") { return UIStrings.text(.statUniqueSkill) }
            if bare.contains("local") { return UIStrings.text(.statLocal) }
            return UIStrings.text(.statOtherSource)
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
