import Foundation

enum ItemTranslator {
    static func itemName(_ englishOrLocal: String) -> String {
        localizedName(englishOrLocal)
    }

    static func localizedName(_ raw: String, namespace: String? = nil) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return raw }
        let namespaces = namespace.map { [$0] } ?? ["UNIQUE", "ITEM", "GEM"]
        let current = DisplayLanguage.current.parserLanguage
        if let data = try? ParserDataStore.shared.languageData(current) {
            for ns in namespaces {
                if let found = data.items(namespace: ns, name: trimmed, translated: true)?.first {
                    return found.name
                }
                if let found = data.items(namespace: ns, name: trimmed, translated: false)?.first {
                    return found.name
                }
            }
        }
        for language in ["en", "cmn-Hant"] where language != current {
            guard let other = try? ParserDataStore.shared.languageData(language) else { continue }
            for ns in namespaces {
                let record = other.items(namespace: ns, name: trimmed, translated: true)?.first
                    ?? other.items(namespace: ns, name: trimmed, translated: false)?.first
                guard let record else { continue }
                if let data = try? ParserDataStore.shared.languageData(current),
                   let localized = data.items(namespace: ns, name: record.refName, translated: false)?.first {
                    return localized.name
                }
            }
        }
        return trimmed
    }

    static func displayedItemName(_ item: ParsedItemResult) -> String {
        if item.infoNamespace == "UNIQUE" {
            return localizedName(item.name, namespace: "UNIQUE")
        }
        return localizedName(item.name)
    }

    static func displayedBase(_ item: ParsedItemResult) -> String {
        if let base = item.baseType, !base.isEmpty {
            return localizedName(base, namespace: "ITEM")
        }
        return localizedName(item.infoName, namespace: item.infoNamespace == "GEM" ? "GEM" : "ITEM")
    }

    static func displayedStat(_ stat: ParsedStatLine, clipboardLanguage: String? = nil) -> String {
        var localized = stat
        localized.matcher = displayedMatcher(stat, clipboardLanguage: clipboardLanguage)
        return ItemCheckStyle.statText(localized)
    }

    static func displayedUnknown(_ text: String) -> String {
        let mod = TradeListingMod(text: text, hash: nil, tradeId: nil)
        let translated = modifierText(mod)
        return translated.isEmpty ? text : translated
    }

    private static func displayedMatcher(_ stat: ParsedStatLine, clipboardLanguage: String?) -> String {
        let current = DisplayLanguage.current.parserLanguage
        guard let currentData = try? ParserDataStore.shared.languageData(current) else { return stat.matcher }
        let currentStat = localizedStat(ref: stat.ref, tradeIds: stat.tradeIds, in: currentData)
        guard let currentStat else { return stat.matcher }
        if currentStat.matchers.contains(where: { $0.string == stat.matcher }) {
            return stat.matcher
        }
        if let source = sourceMatcher(stat, clipboardLanguage: clipboardLanguage),
           let aligned = alignedMatcher(source, in: currentStat, roll: stat.roll?.value) {
            return aligned.string
        }
        if let option = stat.roll?.option,
           let aligned = currentStat.matchers.first(where: { sameOption($0.value, option) && !$0.negate })
            ?? currentStat.matchers.first(where: { sameOption($0.value, option) }) {
            return aligned.string
        }
        return stat.matcher
    }

    static func translatedItemName(_ name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard let data = try? ParserDataStore.shared.languageData(DisplayLanguage.current.parserLanguage) else { return nil }
        if let found = data.items(namespace: "ITEM", name: trimmed, translated: false)?.first {
            return found.name
        }
        if let found = data.items(namespace: "UNIQUE", name: trimmed, translated: false)?.first {
            return found.name
        }
        if DisplayLanguage.current == .english {
            return trimmed
        }
        if let english = try? ParserDataStore.shared.languageData("en"),
           english.items(namespace: "ITEM", name: trimmed, translated: true) != nil {
            return nil
        }
        return nil
    }

    static func listingTitle(name: String, baseType: String?) -> String {
        let translatedBase = baseType.flatMap(translatedItemName) ?? baseType
        let translatedName = translatedItemName(name)
        if let translatedName, let translatedBase, translatedName != translatedBase {
            return "\(translatedName) \(translatedBase)"
        }
        if let translatedName {
            return translatedName
        }
        if let translatedBase, !name.isEmpty, name != baseType, name != translatedBase {
            return "\(name) \(translatedBase)"
        }
        if let translatedBase {
            return translatedBase
        }
        return name.isEmpty ? UIStrings.text(.unnamedListing) : name
    }

    static func propertyLabel(_ label: String) -> String {
        let cleaned = label.trimmingCharacters(in: CharacterSet(charactersIn: ":： ")).trimmingCharacters(in: .whitespaces)
        guard let identity = PropertyIdentity.id(for: cleaned) else { return cleaned }
        return PropertyIdentity.label(identity)
    }

    static func requirementLabel(_ label: String) -> String {
        switch label.trimmingCharacters(in: .whitespaces).lowercased() {
        case "level", "等級", "需求等級":
            return UIStrings.text(.level)
        case "str", "strength", "力量":
            return UIStrings.text(.strength)
        case "dex", "dexterity", "敏捷":
            return UIStrings.text(.dexterity)
        case "int", "intelligence", "智慧":
            return UIStrings.text(.intelligence)
        default:
            return propertyLabel(label)
        }
    }

    static func modifierText(_ mod: TradeListingMod) -> String {
        guard let resolved = resolve(mod) else { return mod.text }
        let numbers = numberTokens(in: mod.text)
        guard let matcher = preferredMatcher(for: resolved, line: mod.text) else { return mod.text }
        return fill(matcher, numbers: numbers)
    }

    static func resolve(_ mod: TradeListingMod) -> StatRecord? {
        if let tradeId = mod.tradeId, let stat = stat(tradeId: tradeId) {
            return stat
        }
        return identify(line: mod.text)
    }

    static func stat(tradeId: String) -> StatRecord? {
        let language = DisplayLanguage.current.parserLanguage
        if let data = try? ParserDataStore.shared.languageData(language), let stat = data.stat(tradeId: tradeId) {
            return stat
        }
        if let english = try? ParserDataStore.shared.languageData("en"), let englishStat = english.stat(tradeId: tradeId) {
            if let data = try? ParserDataStore.shared.languageData(language), let localized = data.stat(ref: englishStat.ref), localized.tradeIds.values.flatMap({ $0 }).contains(tradeId) {
                return localized
            }
            return englishStat
        }
        return nil
    }

    static func identify(line: String) -> StatRecord? {
        let cleaned = TradeListingParser.plain(line)
        var best: (stat: StatRecord, length: Int)?
        let languages = [DisplayLanguage.current.parserLanguage, "en"]
        for language in languages {
            guard let data = try? ParserDataStore.shared.languageData(language) else { continue }
            for stat in data.allStats {
                for matcher in stat.matchers where ListingMatch.matcherMatches(matcher.string, line: cleaned) {
                    if best == nil || matcher.string.count > best!.length {
                        best = (stat, matcher.string.count)
                    }
                }
            }
        }
        guard let best else { return nil }
        if DisplayLanguage.current != .english,
           let localized = try? ParserDataStore.shared.languageData(DisplayLanguage.current.parserLanguage),
           let match = localized.allStats.first(where: { candidate in
               candidate.ref == best.stat.ref && sharesTradeId(candidate, best.stat)
           }) {
            return match
        }
        return best.stat
    }

    static func matchingStats(line: String) -> [StatRecord] {
        let cleaned = TradeListingParser.plain(line)
        var found: [StatRecord] = []
        var seen = Set<String>()
        var uniqueLanguages: [String] = []
        for language in [DisplayLanguage.current.parserLanguage, "en", "cmn-Hant"] where !uniqueLanguages.contains(language) {
            uniqueLanguages.append(language)
        }
        for language in uniqueLanguages {
            guard let data = try? ParserDataStore.shared.languageData(language) else { continue }
            for stat in data.allStats {
                guard stat.matchers.contains(where: { ListingMatch.matcherMatches($0.string, line: cleaned) }) else { continue }
                let key = language + ":" + (stat.id.isEmpty ? stat.ref : stat.id)
                if seen.insert(key).inserted {
                    found.append(stat)
                }
            }
        }
        return found
    }

    static func better(for ref: String) -> Int {
        (try? ParserDataStore.shared.languageData("en"))?.stat(ref: ref)?.better ?? 1
    }

    private static func preferredMatcher(for stat: StatRecord, line: String) -> String? {
        let cleaned = TradeListingParser.plain(line)
        if let matched = stat.matchers.first(where: { ListingMatch.matcherMatches($0.string, line: cleaned) }) {
            return matched.string
        }
        for language in ["en", "cmn-Hant"] {
            guard let data = try? ParserDataStore.shared.languageData(language),
                  let sourceStat = localizedStat(ref: stat.ref, tradeIds: stat.tradeIds, in: data),
                  let source = sourceStat.matchers.first(where: { ListingMatch.matcherMatches($0.string, line: cleaned) }) else { continue }
            if let aligned = alignedMatcher(source, in: stat) {
                return aligned.string
            }
        }
        if stat.matchers.count == 1 {
            return stat.matchers[0].string
        }
        return nil
    }

    private static func localizedStat(ref: String, tradeIds: [String: [String]], in data: ParserLanguageData) -> StatRecord? {
        if let stat = data.stat(ref: ref), sharesTradeId(stat, tradeIds) || stat.tradeIds.isEmpty || tradeIds.isEmpty {
            return stat
        }
        let ids = tradeIds.values.flatMap { $0 }
        for id in ids {
            if let stat = data.stat(tradeId: id), stat.ref == ref || sharesTradeId(stat, tradeIds) {
                return stat
            }
        }
        return data.stat(ref: ref) ?? ids.compactMap { data.stat(tradeId: $0) }.first
    }

    private static func sharesTradeId(_ stat: StatRecord, _ tradeIds: [String: [String]]) -> Bool {
        let left = Set(stat.tradeIds.values.flatMap { $0 })
        let right = Set(tradeIds.values.flatMap { $0 })
        if left.isEmpty || right.isEmpty { return true }
        return !left.isDisjoint(with: right)
    }

    private static func sourceMatcher(_ stat: ParsedStatLine, clipboardLanguage: String?) -> StatMatcherRecord? {
        var languages: [String] = []
        if let clipboardLanguage, !clipboardLanguage.isEmpty { languages.append(clipboardLanguage) }
        for language in ["cmn-Hant", "en"] where !languages.contains(language) {
            languages.append(language)
        }
        for language in languages {
            guard let data = try? ParserDataStore.shared.languageData(language),
                  let source = localizedStat(ref: stat.ref, tradeIds: stat.tradeIds, in: data),
                  let matcher = source.matchers.first(where: { $0.string == stat.matcher }) else { continue }
            return matcher
        }
        if let option = stat.roll?.option {
            for language in languages {
                guard let data = try? ParserDataStore.shared.languageData(language),
                      let source = localizedStat(ref: stat.ref, tradeIds: stat.tradeIds, in: data),
                      let matcher = source.matchers.first(where: { sameOption($0.value, option) }) else { continue }
                return matcher
            }
        }
        return nil
    }

    private static func alignedMatcher(_ source: StatMatcherRecord, in target: StatRecord, roll: Double? = nil) -> StatMatcherRecord? {
        var candidates = target.matchers
        if let value = source.value {
            let valued = candidates.filter { sameOption($0.value, value) }
            guard !valued.isEmpty else { return nil }
            candidates = valued
        }
        let polarized = candidates.filter { $0.negate == source.negate }
        if !polarized.isEmpty {
            candidates = polarized
        } else if source.negate || candidates.contains(where: \.negate) {
            return nil
        }
        if candidates.count == 1 { return candidates[0] }
        if source.value != nil {
            return candidates.first { sameOption($0.value, source.value) && $0.negate == source.negate }
        }
        if let roll, candidates.count > 1 {
            let singular = abs(roll) == 1
            if let picked = candidates.first(where: { matcher in
                let text = matcher.string
                let isPlural = text.contains("Modifiers") || text.contains("條")
                return singular ? !text.contains("Modifiers") : isPlural || text.contains("Modifiers")
            }) {
                return picked
            }
        }
        return nil
    }

    private static func sameOption(_ left: Double?, _ right: Double?) -> Bool {
        guard let left, let right else { return false }
        return abs(left - right) < 0.000_1
    }

    private static func sameOption(_ left: Double?, _ right: Double) -> Bool {
        guard let left else { return false }
        return abs(left - right) < 0.000_1
    }

    private static func sharesTradeId(_ left: StatRecord, _ right: StatRecord) -> Bool {
        let leftIds = Set(left.tradeIds.values.flatMap { $0 })
        let rightIds = Set(right.tradeIds.values.flatMap { $0 })
        if leftIds.isEmpty || rightIds.isEmpty { return left.ref == right.ref }
        return !leftIds.isDisjoint(with: rightIds)
    }

    private static func fill(_ matcher: String, numbers: [String]) -> String {
        var text = matcher
        for number in numbers {
            guard let range = text.range(of: "#") else { break }
            text.replaceSubrange(range, with: number)
        }
        return text
    }

    static func numberTokens(in line: String) -> [String] {
        let cleaned = TradeListingParser.plain(line)
        guard let regex = try? NSRegularExpression(pattern: #"[+-]?\d+(?:\.\d+)?"#) else { return [] }
        let range = NSRange(cleaned.startIndex..<cleaned.endIndex, in: cleaned)
        return regex.matches(in: cleaned, range: range).compactMap { match in
            guard let swiftRange = Range(match.range, in: cleaned) else { return nil }
            var token = String(cleaned[swiftRange])
            if token.hasPrefix("+") { token.removeFirst() }
            return token
        }
    }
}

enum PropertyIdentity {
    private static let pairs: [(id: String, labels: [String])] = [
        ("physical", ["Physical Damage", "物理傷害"]),
        ("fire", ["Fire Damage", "火焰傷害"]),
        ("cold", ["Cold Damage", "冰冷傷害"]),
        ("lightning", ["Lightning Damage", "閃電傷害"]),
        ("chaos", ["Chaos Damage", "混沌傷害"]),
        ("elemental", ["Elemental Damage", "元素傷害"]),
        ("crit", ["Critical Hit Chance", "Critical Strike Chance", "暴擊率"]),
        ("aps", ["Attacks per Second", "每秒攻擊次數"]),
        ("armour", ["Armour", "護甲", "護甲值"]),
        ("evasion", ["Evasion Rating", "Evasion", "閃避值", "閃避"]),
        ("energyShield", ["Energy Shield", "能量護盾"]),
        ("ward", ["Runic Ward", "保護"]),
        ("quality", ["Quality", "品質"]),
        ("itemLevel", ["Item Level", "物品等級"]),
        ("dps", ["Damage per Second", "每秒造成傷害"]),
        ("block", ["Chance to Block", "Block chance", "格擋率", "格擋機率"]),
        ("reload", ["Reload Time", "裝填時間"]),
        ("spirit", ["Spirit", "精魂"]),
        ("sockets", ["Sockets", "插槽"]),
        ("stack", ["Stack Size", "堆疊數量"]),
        ("gemLevel", ["Gem Level"]),
        ("mapTier", ["Map Tier", "地圖 階級", "Waystone Tier", "換界石階級"]),
        ("monsterLevel", ["Monster Level", "怪物等級"]),
        ("revives", ["Revives Available", "可用的復活數"]),
        ("packSize", ["Pack Size", "怪群大小"]),
        ("itemRarity", ["Item Rarity", "物品稀有度"]),
        ("monsterRarity", ["Monster Rarity", "怪物稀有度"]),
        ("effectiveness", ["Monster Effectiveness", "怪物效能"]),
        ("magicMonsters", ["Magic Monsters", "魔法怪物"]),
        ("rareMonsters", ["Rare Monsters", "稀有怪物"]),
        ("dropChance", ["Waystone Drop Chance", "換界石掉落機率"]),
        ("areaLevel", ["Area Level", "區域等級"]),
        ("corpseLevel", ["Corpse Level", "體 等級"]),
        ("talismanTier", ["Talisman Tier", "魔符階級"]),
        ("sentinelCharge", ["Charge", "充能"]),
        ("charmSlots", ["Charm Slots", "護符欄位"]),
        ("radius", ["Radius", "範圍"]),
        ("trialCount", ["Number of Trials", "試煉數量"]),
        ("wingsRevealed", ["Wings Revealed", "已揭露側廂"]),
        ("heistTarget", ["Heist Target", "劫盜目標"]),
        ("openRooms", ["Open Rooms", "開啟房間"]),
        ("obstructedRooms", ["Obstructed Rooms", "受阻的房間"]),
        ("req.level", ["Level", "等級", "需求等級"]),
        ("req.str", ["Str", "Strength", "力量"]),
        ("req.dex", ["Dex", "Dexterity", "敏捷"]),
        ("req.int", ["Int", "Intelligence", "智慧"]),
    ]

    static func id(for label: String) -> String? {
        let cleaned = label.trimmingCharacters(in: CharacterSet(charactersIn: ":： ")).trimmingCharacters(in: .whitespaces)
        return pairs.first { pair in
            pair.labels.contains { $0.caseInsensitiveCompare(cleaned) == .orderedSame }
        }?.id
    }

    static func label(_ identity: String) -> String {
        switch identity {
        case "rarity": return UIStrings.text(.rarity)
        case "itemLevel": return UIStrings.text(.itemLevel)
        case "quality": return UIStrings.text(.quality)
        case "dps": return UIStrings.text(.damagePerSecond)
        case "reload": return UIStrings.text(.reloadTime)
        case "gemLevel": return DisplayLanguage.current == .english ? "Gem Level" : "寶石等級"
        case "req.level": return UIStrings.text(.requiredLevel)
        case "req.str": return UIStrings.text(.strength)
        case "req.dex": return UIStrings.text(.dexterity)
        case "req.int": return UIStrings.text(.intelligence)
        default:
            break
        }
        guard let pair = pairs.first(where: { $0.id == identity }) else { return identity }
        switch DisplayLanguage.current {
        case .zhHant:
            return pair.labels.first { label in label.unicodeScalars.contains { $0.value > 127 } } ?? pair.labels[0]
        case .english:
            return pair.labels[0]
        }
    }

    static func higherIsBetter(_ identity: String) -> Bool? {
        switch identity {
        case "req.level", "req.str", "req.dex", "req.int":
            return false
        case "physical", "fire", "cold", "lightning", "chaos", "elemental", "crit", "aps", "armour", "evasion", "energyShield", "ward", "quality", "itemLevel", "block", "dps", "spirit", "sockets", "gemLevel", "mapTier", "monsterLevel", "revives", "packSize", "itemRarity", "monsterRarity", "effectiveness", "magicMonsters", "rareMonsters", "dropChance", "areaLevel", "corpseLevel", "talismanTier", "sentinelCharge", "charmSlots", "radius", "trialCount", "wingsRevealed", "openRooms":
            return true
        case "reload":
            return false
        default:
            return nil
        }
    }
}
