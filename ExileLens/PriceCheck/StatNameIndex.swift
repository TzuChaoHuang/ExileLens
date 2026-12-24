import Foundation

struct StatSuggestion: Equatable {
    var tradeId: String
    var group: String
    var zhText: String
    var enText: String
    var qualifier: String

    var currentText: String {
        switch DisplayLanguage.current {
        case .zhHant: return zhText
        case .english: return enText
        }
    }

    var isDisplayable: Bool {
        let text = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return false }
        if text == tradeId { return false }
        if text.contains(tradeId) { return false }
        return true
    }

    var displayText: String {
        let base = currentText
        guard !base.isEmpty else { return "" }
        return qualifier.isEmpty ? base : "\(base) · \(qualifier)"
    }
}

final class StatNameIndex {
    static let shared = StatNameIndex()

    private var loaded = false
    private var stats: [StatSuggestion] = []

    func reload() {
        loaded = false
        stats = []
        loadIfNeeded()
    }

    func suggest(_ raw: String, group: String? = nil, limit: Int = 12) -> [StatSuggestion] {
        loadIfNeeded()
        let query = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        var ranked: [(Int, Int, StatSuggestion)] = []
        for stat in stats {
            if let group, !group.isEmpty, stat.group != group { continue }
            let display = stat.displayText
            guard stat.isDisplayable else { continue }
            let fields = [stat.zhText, stat.enText, stat.displayText].filter { !$0.isEmpty }
            guard fields.contains(where: { TextMatch.contains(query, in: $0) }) else { continue }
            let rank = TextMatch.equals(query, display) || TextMatch.equals(query, stat.zhText) || TextMatch.equals(query, stat.enText) ? 0 : (fields.contains { $0.lowercased().hasPrefix(query.lowercased()) } ? 1 : 2)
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
        return stats.filter(\.isDisplayable).map(\.displayText)
    }

    func suggestion(tradeId: String) -> StatSuggestion? {
        loadIfNeeded()
        if let exact = stats.first(where: { $0.tradeId == tradeId }) { return exact }
        if tradeId.hasPrefix("count:") {
            let first = tradeId.dropFirst(6).split(separator: ",").first.map(String.init) ?? ""
            return suggestion(tradeId: first)
        }
        let hash = tradeId.split(separator: "|").first.map(String.init) ?? tradeId
        return stats.first { $0.tradeId == hash || $0.tradeId.hasPrefix(hash + "|") }
    }

    func displayTitle(tradeId: String, fallback: String) -> String {
        if let suggestion = suggestion(tradeId: tradeId), suggestion.isDisplayable {
            return suggestion.displayText
        }
        let trimmed = fallback.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty, trimmed != tradeId, !trimmed.contains(tradeId) {
            return trimmed
        }
        return DisplayLanguage.current == .english ? "Modifier condition" : "詞綴條件"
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
        var chineseById: [String: String] = [:]
        var refsById: [String: String] = [:]
        var parserIds: [String: String] = [:]
        if let english = try? ParserDataStore.shared.languageData("en") {
            indexStatLabels(english, into: &englishById)
            indexStatRefs(english, into: &refsById)
            indexParserIds(english, into: &parserIds)
        }
        if let chinese = try? ParserDataStore.shared.languageData("cmn-Hant") {
            indexStatLabels(chinese, into: &chineseById)
            if refsById.isEmpty { indexStatRefs(chinese, into: &refsById) }
        }
        var built: [StatSuggestion] = []
        var seen = Set<String>()
        for group in groups {
            let groupId = group["id"] as? String ?? ""
            for entry in group["entries"] as? [[String: Any]] ?? [] {
                guard let tradeId = entry["id"] as? String else { continue }
                let identity = "\(groupId)::\(tradeId)"
                if !seen.insert(identity).inserted { continue }
                let hash = tradeId.split(separator: "|").first.map(String.init) ?? tradeId
                let raw = clean(entry["text"] as? String ?? "")
                var zh = !raw.isEmpty ? raw : (chineseById[tradeId] ?? chineseById[hash] ?? "")
                let officialEnglish = OfficialTradeData.englishStatText(group: groupId, tradeId: tradeId)
                var en = clean(officialEnglish ?? "") 
                if en.isEmpty {
                    en = alignedEnglish(tradeId: tradeId, officialZh: entry["text"] as? String ?? "") ?? englishById[tradeId] ?? englishById[hash] ?? ""
                }
                if let supplied = StatLabelSupplement.chinese(for: tradeId), needsChineseLabel(zh) {
                    zh = clean(supplied)
                }
                if en.isEmpty, let supplied = StatLabelSupplement.english(for: tradeId) {
                    en = clean(supplied)
                }
                if zh.isEmpty { zh = clean(StatLabelSupplement.chinese(for: tradeId) ?? "") }
                if en.isEmpty { en = clean(StatLabelSupplement.english(for: tradeId) ?? "") }
                built.append(StatSuggestion(
                    tradeId: tradeId,
                    group: groupId,
                    zhText: zh,
                    enText: en,
                    qualifier: groupShort(groupId)
                ))
            }
        }
        applyQualifiers(&built, refsById: refsById, parserIds: parserIds)
        distinguishCollisions(&built, refsById: refsById, parserIds: parserIds)
        uniquify(&built, refsById: refsById, parserIds: parserIds)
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
        var refsById: [String: String] = [:]
        for stat in chinese.allStats {
            guard let tradeId = stat.tradeIds["explicit"]?.first ?? stat.tradeIds.values.flatMap({ $0 }).first else { continue }
            if seen.contains(tradeId) { continue }
            seen.insert(tradeId)
            refsById[tradeId] = stat.ref
            built.append(StatSuggestion(
                tradeId: tradeId,
                group: "explicit",
                zhText: displayText(stat),
                enText: displayText(englishByRef[stat.ref] ?? stat),
                qualifier: ""
            ))
        }
        distinguishCollisions(&built, refsById: refsById)
        uniquify(&built, refsById: refsById)
        return built
    }

    private func uniquify(_ stats: inout [StatSuggestion], refsById: [String: String], parserIds: [String: String] = [:]) {
        var counts: [String: Int] = [:]
        for stat in stats where stat.isDisplayable { counts[stat.displayText, default: 0] += 1 }
        for index in stats.indices where stats[index].isDisplayable && (counts[stats[index].displayText] ?? 0) > 1 {
            let parserId = parserIds[stats[index].tradeId] ?? parserIds[hash(stats[index].tradeId)] ?? ""
            let extra = parserQualifier(parserId)
            let fallback = extra.isEmpty ? sourceQualifier(stats[index].tradeId, ref: refsById[stats[index].tradeId] ?? refsById[hash(stats[index].tradeId)], parserId: parserId) : extra
            if !fallback.isEmpty, fallback != stats[index].currentText, !stats[index].qualifier.contains(fallback) {
                stats[index].qualifier = [stats[index].qualifier, fallback].filter { !$0.isEmpty }.joined(separator: " · ")
            }
        }
        counts.removeAll()
        for stat in stats where stat.isDisplayable { counts[stat.displayText, default: 0] += 1 }
        for index in stats.indices where stats[index].isDisplayable && (counts[stats[index].displayText] ?? 0) > 1 {
            let extra = remainingDistinction(stats, index: index, parserIds: parserIds)
            if !extra.isEmpty, extra != stats[index].currentText, !stats[index].qualifier.contains(extra) {
                stats[index].qualifier = [stats[index].qualifier, extra].filter { !$0.isEmpty }.joined(separator: " · ")
            }
        }
    }

    private func applyQualifiers(_ stats: inout [StatSuggestion], refsById: [String: String], parserIds: [String: String]) {
        var labelCounts: [String: Int] = [:]
        for stat in stats {
            labelCounts["\(stat.group)::\(stat.currentText)", default: 0] += 1
        }
        for index in stats.indices {
            var parts = [groupShort(stats[index].group)]
            let currentKey = "\(stats[index].group)::\(stats[index].currentText)"
            if (labelCounts[currentKey] ?? 0) > 1 {
                if let supplied = StatCollisionSupplement.distinction(for: stats[index].tradeId) {
                    parts.append(supplied)
                } else {
                    parts.append(sourceQualifier(stats[index].tradeId, ref: refsById[stats[index].tradeId] ?? refsById[hash(stats[index].tradeId)], parserId: parserIds[stats[index].tradeId] ?? parserIds[hash(stats[index].tradeId)]))
                }
                let marker = markerQualifier(stats[index].zhText)
                if !marker.isEmpty { parts.append(marker) }
            }
            stats[index].qualifier = parts.filter { !$0.isEmpty }.joined(separator: " · ")
        }
    }

    private func distinguishCollisions(_ stats: inout [StatSuggestion], refsById: [String: String], parserIds: [String: String] = [:]) {
        var counts: [String: Int] = [:]
        for stat in stats { counts[stat.displayText, default: 0] += 1 }
        for index in stats.indices where (counts[stats[index].displayText] ?? 0) > 1 {
            let extra = collisionQualifier(stats[index], ref: refsById[stats[index].tradeId] ?? refsById[hash(stats[index].tradeId)], parserId: parserIds[stats[index].tradeId] ?? parserIds[hash(stats[index].tradeId)])
            if !extra.isEmpty, !stats[index].qualifier.contains(extra) {
                stats[index].qualifier = [stats[index].qualifier, extra].filter { !$0.isEmpty }.joined(separator: " · ")
            }
        }
        counts.removeAll()
        for stat in stats where stat.isDisplayable { counts[stat.displayText, default: 0] += 1 }
        for index in stats.indices where stats[index].isDisplayable && (counts[stats[index].displayText] ?? 0) > 1 {
            let extra = parserQualifier(parserIds[stats[index].tradeId] ?? parserIds[hash(stats[index].tradeId)] ?? "")
            let fallback = extra.isEmpty ? remainingDistinction(stats, index: index, parserIds: parserIds) : extra
            if !fallback.isEmpty, !stats[index].qualifier.contains(fallback) {
                stats[index].qualifier = [stats[index].qualifier, fallback].filter { !$0.isEmpty }.joined(separator: " · ")
            }
        }
    }

    private func collisionQualifier(_ stat: StatSuggestion, ref: String?, parserId: String? = nil) -> String {
        switch stat.tradeId {
        case "pseudo.pseudo_total_all_attributes": return UIStrings.text(.statAllAttributes)
        case "pseudo.pseudo_total_attributes": return UIStrings.text(.statAttributeTotal)
        case "pseudo.pseudo_total_all_elemental_resistances": return UIStrings.text(.statAllAttributes)
        case "pseudo.pseudo_total_elemental_resistance": return UIStrings.text(.statAttributeTotal)
        case "skill.lightning_bolt": return UIStrings.text(.statSkillGem)
        case "skill.unique_breach_lightning_bolt": return UIStrings.text(.statUniqueSkill)
        default:
            if stat.tradeId.contains("stat_3831171903|") { return UIStrings.text(.statGranted) }
            if stat.tradeId.contains("unique") { return UIStrings.text(.statUniqueSkill) }
            return sourceQualifier(stat.tradeId, ref: ref, parserId: parserId)
        }
    }

    private func sourceQualifier(_ tradeId: String, ref: String?, parserId: String? = nil) -> String {
        let known = localQualifier(tradeId)
        if !known.isEmpty { return known }
        let fromParser = parserQualifier(parserId ?? "")
        if !fromParser.isEmpty { return fromParser }
        guard let ref, !ref.isEmpty else { return "" }
        let lowered = ref.lowercased()
        if lowered.contains("local") { return UIStrings.text(.statLocal) }
        if lowered.contains("minion") { return UIStrings.text(.statMinion) }
        if lowered.hasPrefix("map_") || lowered.contains("_map_") { return UIStrings.text(.statMap) }
        if lowered.contains("spell") { return UIStrings.text(.statSpell) }
        if lowered.contains("attack") { return UIStrings.text(.statAttack) }
        return ""
    }

    private func parserQualifier(_ parserId: String) -> String {
        let lowered = parserId.lowercased()
        guard !lowered.isEmpty else { return "" }
        if lowered.contains("_ms_") || lowered.hasSuffix("_ms") || lowered.contains("_ms+") || lowered.contains("delay_ms") { return UIStrings.text(.statMilliseconds) }
        if lowered.contains("delay_seconds") || lowered.contains("seconds_+") { return UIStrings.text(.statSeconds) }
        if lowered.contains("powerful_boss") { return UIStrings.text(.statPowerfulBoss) }
        if lowered.contains("additional_charm") { return UIStrings.text(.statAdditional) }
        if lowered.contains("local_") || lowered.hasPrefix("local") { return UIStrings.text(.statLocal) }
        if lowered.contains("staff_mod") || lowered.hasPrefix("staff_") { return UIStrings.text(.statStaff) }
        if lowered.contains("wand_mod") || lowered.hasPrefix("wand_") { return UIStrings.text(.statWand) }
        if lowered.contains("foci_mod") || lowered.contains("focus_mod") { return UIStrings.text(.statFocus) }
        if lowered.contains("gloves") { return UIStrings.text(.statGloves) }
        if lowered.contains("body_armour") || lowered.contains("bodyarmour") { return UIStrings.text(.statChest) }
        if lowered.contains("minion") { return UIStrings.text(.statMinion) }
        if lowered.contains("wendigo") { return UIStrings.text(.statUniqueSkill) }
        if lowered.contains("triggered") { return UIStrings.text(.statTriggered) }
        if lowered.contains("reservation") { return UIStrings.text(.statReservation) }
        if lowered.contains("lightning") { return UIStrings.text(.statLightning) }
        if lowered.contains("cold") { return UIStrings.text(.statCold) }
        if lowered.hasPrefix("map_") || lowered.contains("_map_") || lowered.hasPrefix("maps_") { return UIStrings.text(.statMap) }
        if lowered.contains("charm") { return UIStrings.text(.statCharm) }
        if lowered.contains("flask") { return UIStrings.text(.statFlask) }
        if lowered.contains("jewel") { return UIStrings.text(.statJewel) }
        if lowered.contains("additional_") { return UIStrings.text(.statAdditional) }
        if lowered.hasPrefix("base_") { return UIStrings.text(.statGlobal) }
        if lowered == "skill.blink" || lowered == "skill.corpse_cloud" { return UIStrings.text(.statSkillGem) }
        return ""
    }

    private func remainingDistinction(_ stats: [StatSuggestion], index: Int, parserIds: [String: String]) -> String {
        if let supplied = StatCollisionSupplement.distinction(for: stats[index].tradeId) {
            return supplied
        }
        let parserId = parserIds[stats[index].tradeId] ?? parserIds[hash(stats[index].tradeId)] ?? ""
        let fromParser = parserQualifier(parserId)
        if !fromParser.isEmpty { return fromParser }
        if stats[index].tradeId.contains("stat_3831171903|") { return UIStrings.text(.statGranted) }
        let siblings = stats.enumerated().filter { $0.offset != index && $0.element.displayText == stats[index].displayText }
        if siblings.contains(where: { ($0.element.tradeId.contains("stat_3831171903|")) }) {
            return UIStrings.text(.statInnate)
        }
        let marker = markerQualifier(stats[index].zhText)
        if !marker.isEmpty { return marker }
        if DisplayLanguage.current == .english {
            let other = stats[index].enText
            if other.localizedCaseInsensitiveContains("Causes") { return "Causes" }
            if other.localizedCaseInsensitiveContains("on Hit") { return "On Hit" }
        } else {
            if stats[index].zhText.contains("造成") { return "造成" }
            if stats[index].zhText.contains("擊中") { return "擊中" }
        }
        return ""
    }

    private func refDistinction(_ ref: String) -> String {
        let cleaned = ref
            .replacingOccurrences(of: "#", with: "")
            .replacingOccurrences(of: "%", with: "")
            .replacingOccurrences(of: "+", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return "" }
        let language = DisplayLanguage.current.parserLanguage
        if let data = try? ParserDataStore.shared.languageData(language),
           let stat = data.stat(ref: ref) {
            let text = displayText(stat)
            if !text.isEmpty { return text }
        }
        if DisplayLanguage.current == .english {
            return cleaned
        }
        return UIStrings.text(.statOtherSource)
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

    private func alignedEnglish(tradeId: String, officialZh: String) -> String? {
        let hash = self.hash(tradeId)
        guard let english = try? ParserDataStore.shared.languageData("en"),
              let chinese = try? ParserDataStore.shared.languageData("cmn-Hant"),
              let enStat = english.stat(tradeId: tradeId) ?? english.stat(tradeId: hash),
              let zhStat = chinese.stat(tradeId: tradeId) ?? chinese.stat(tradeId: hash) ?? chinese.stat(ref: enStat.ref) else {
            return nil
        }
        if let option = optionValue(tradeId) {
            if let index = zhStat.matchers.firstIndex(where: { sameOption($0.value, option) }),
               enStat.matchers.indices.contains(index) {
                return clean(enStat.matchers[index].string)
            }
            if let matcher = enStat.matchers.first(where: { sameOption($0.value, option) }) {
                return clean(matcher.string)
            }
        }
        let target = clean(officialZh)
        guard !target.isEmpty else { return nil }
        var bestIndex: Int?
        var bestScore = -1
        for (index, matcher) in zhStat.matchers.enumerated() where !matcher.negate {
            let candidate = clean(matcher.string)
            guard !candidate.isEmpty else { continue }
            var score = 0
            if candidate == target { score = 1000 + candidate.count }
            else if target.contains(candidate) { score = 500 + candidate.count }
            else if candidate.contains(target) { score = 200 + target.count }
            if score > bestScore {
                bestScore = score
                bestIndex = index
            }
        }
        if let bestIndex, enStat.matchers.indices.contains(bestIndex) {
            return clean(enStat.matchers[bestIndex].string)
        }
        return nil
    }

    private func markerQualifier(_ zh: String) -> String {
        if zh.contains("部分") { return UIStrings.text(.statLocal) }
        if zh.contains("全域") { return UIStrings.text(.statGlobal) }
        if zh.contains("地圖") { return UIStrings.text(.statMap) }
        if zh.contains("召喚") || zh.contains("盟友") { return UIStrings.text(.statMinion) }
        if zh.contains("護符") { return UIStrings.text(.statCharm) }
        if zh.contains("藥劑") { return UIStrings.text(.statFlask) }
        if zh.contains("珠寶") { return UIStrings.text(.statJewel) }
        return ""
    }

    private func indexParserIds(_ data: ParserLanguageData, into map: inout [String: String]) {
        for stat in data.allStats where !stat.id.isEmpty {
            for id in stat.tradeIds.values.flatMap({ $0 }) where map[id] == nil {
                map[id] = stat.id
                let hash = self.hash(id)
                if map[hash] == nil { map[hash] = stat.id }
            }
        }
    }

    private func localQualifier(_ tradeId: String) -> String {
        let hash = tradeId.split(separator: ".").last.map(String.init) ?? tradeId
        let bare = hash.split(separator: "|").first.map(String.init) ?? hash
        switch bare {
        case "stat_3484657501", "stat_4052037485", "stat_2375316951": return UIStrings.text(.statLocal)
        case "stat_809229260", "stat_3489782002", "stat_587431675": return UIStrings.text(.statGlobal)
        case "stat_2704225257", "stat_3984865854": return UIStrings.text(.statChest)
        case "stat_3981240776", "stat_1416406066": return UIStrings.text(.statEquipment)
        default:
            if tradeId.contains("unique") { return UIStrings.text(.statUniqueSkill) }
            if bare.contains("local") { return UIStrings.text(.statLocal) }
            return ""
        }
    }

    private func needsChineseLabel(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        let hasChinese = trimmed.unicodeScalars.contains { $0.value >= 0x4E00 && $0.value <= 0x9FFF }
        let hasLatin = trimmed.range(of: #"[A-Za-z]{4,}"#, options: .regularExpression) != nil
        return !hasChinese && hasLatin
    }

    private func indexStatLabels(_ data: ParserLanguageData, into map: inout [String: String]) {
        for stat in data.allStats {
            let fallback = displayText(stat)
            for id in stat.tradeIds.values.flatMap({ $0 }) {
                if map[id] == nil {
                    map[id] = fallback
                }
                for matcher in stat.matchers {
                    guard let value = matcher.value else { continue }
                    let key = "\(id)|\(optionKey(value))"
                    if map[key] == nil {
                        map[key] = clean(matcher.string)
                    }
                }
            }
        }
    }

    private func indexStatRefs(_ data: ParserLanguageData, into map: inout [String: String]) {
        for stat in data.allStats {
            for id in stat.tradeIds.values.flatMap({ $0 }) where map[id] == nil {
                map[id] = stat.ref
            }
        }
    }

    private func hash(_ tradeId: String) -> String {
        tradeId.split(separator: "|").first.map(String.init) ?? tradeId
    }

    private func optionValue(_ tradeId: String) -> Double? {
        guard let raw = tradeId.split(separator: "|").dropFirst().first else { return nil }
        return Double(raw)
    }

    private func sameOption(_ left: Double?, _ right: Double) -> Bool {
        guard let left else { return false }
        return abs(left - right) < 0.000_1
    }

    private func optionKey(_ value: Double) -> String {
        if let integer = SafeNumber.exactInt(value.rounded()), value.rounded() == value {
            return String(integer)
        }
        return String(value)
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
