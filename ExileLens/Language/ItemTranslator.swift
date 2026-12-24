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
        let currentStat = currentData.stat(ref: stat.ref)
            ?? stat.tradeIds.values.flatMap({ $0 }).compactMap { currentData.stat(tradeId: $0) }.first
        guard let currentStat else { return stat.matcher }
        if currentStat.matchers.contains(where: { $0.string == stat.matcher }) {
            return stat.matcher
        }
        let languages = [clipboardLanguage, "cmn-Hant", "en"].compactMap { $0 }
        for language in languages {
            guard let data = try? ParserDataStore.shared.languageData(language),
                  let source = data.stat(ref: stat.ref) ?? stat.tradeIds.values.flatMap({ $0 }).compactMap({ data.stat(tradeId: $0) }).first,
                  let index = source.matchers.firstIndex(where: { $0.string == stat.matcher }),
                  currentStat.matchers.indices.contains(index) else { continue }
            return currentStat.matchers[index].string
        }
        return currentStat.matchers.first?.string ?? stat.matcher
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

    static func better(for ref: String) -> Int {
        (try? ParserDataStore.shared.languageData("en"))?.stat(ref: ref)?.better ?? 1
    }

    private static func preferredMatcher(for stat: StatRecord, line: String) -> String? {
        let cleaned = TradeListingParser.plain(line)
        if let matched = stat.matchers.first(where: { ListingMatch.matcherMatches($0.string, line: cleaned) }) {
            return matched.string
        }
        if let english = try? ParserDataStore.shared.languageData("en") {
            let englishStat = english.stat(tradeId: stat.tradeIds.values.flatMap { $0 }.first ?? "") ?? english.stat(ref: stat.ref)
            if let englishMatcher = englishStat?.matchers.first(where: { ListingMatch.matcherMatches($0.string, line: cleaned) }),
               let index = englishStat?.matchers.firstIndex(where: { $0.string == englishMatcher.string }),
               stat.matchers.indices.contains(index) {
                return stat.matchers[index].string
            }
            if englishStat?.matchers.contains(where: { $0.negate && ListingMatch.matcherMatches($0.string, line: cleaned) }) == true,
               let negated = stat.matchers.first(where: \.negate) {
                return negated.string
            }
        }
        return stat.matchers.first?.string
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
        case "physical", "fire", "cold", "lightning", "chaos", "elemental", "crit", "aps", "armour", "evasion", "energyShield", "quality", "itemLevel", "block":
            return true
        default:
            return nil
        }
    }
}
