import Foundation

enum ListingMatch {
    struct Hit: Equatable {
        var lineIndex: Int
        var line: String
        var value: Double?
        var ref: String?
    }

    static func hits(for item: ParsedItemResult, listing: TradeListing) -> [String: Hit] {
        var used = Set<Int>()
        var found: [String: Hit] = [:]
        let resolved = listing.modLines.map { mod -> (mod: TradeListingMod, ref: String?) in
            (mod, ItemTranslator.resolve(mod)?.ref)
        }
        for (modifierIndex, modifier) in item.modifiers.enumerated() {
            for (statIndex, stat) in modifier.stats.enumerated() {
                let key = "\(modifierIndex).\(statIndex)"
                guard let index = resolved.indices.first(where: { index in
                    guard !used.contains(index) else { return false }
                    if let ref = resolved[index].ref {
                        return ref == stat.ref && tradeCompatible(stat: stat, mod: resolved[index].mod) && matcherOptionCompatible(stat: stat, line: resolved[index].mod.text)
                    }
                    return matcherMatches(stat: stat, line: resolved[index].mod.text)
                }) else { continue }
                used.insert(index)
                let line = resolved[index].mod.text
                found[key] = Hit(
                    lineIndex: index,
                    line: line,
                    value: canonicalValue(in: line, ref: stat.ref),
                    ref: stat.ref
                )
            }
        }
        return found
    }

    static func matcherMatches(_ matcher: String, line: String) -> Bool {
        let pattern = #"^\+?"# + NSRegularExpression.escapedPattern(for: matcher)
            .replacingOccurrences(of: "#", with: #"[+-]?\d+(?:\.\d+)?"#) + "$"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return false }
        let range = NSRange(line.startIndex..<line.endIndex, in: line)
        return regex.firstMatch(in: line, range: range) != nil
    }

    static func matcherMatches(stat: ParsedStatLine, line: String) -> Bool {
        let cleaned = TradeListingParser.plain(line)
        if matcherMatches(stat.matcher, line: cleaned), optionMatches(stat: stat, line: cleaned) { return true }
        for language in ["en", "cmn-Hant"] {
            guard let data = try? ParserDataStore.shared.languageData(language) else { continue }
            let records = data.allStats.filter { $0.ref == stat.ref }
            for record in records {
                if record.matchers.contains(where: { matcher in
                    matcherMatches(matcher.string, line: cleaned) && sameOption(stat.roll?.option, matcher.value)
                }) {
                    return true
                }
            }
        }
        return false
    }

    private static func optionMatches(stat: ParsedStatLine, line: String) -> Bool {
        guard let option = stat.roll?.option else { return true }
        for language in ["en", "cmn-Hant"] {
            guard let data = try? ParserDataStore.shared.languageData(language) else { continue }
            let records = data.allStats.filter { $0.ref == stat.ref }
            for record in records {
                if let matcher = record.matchers.first(where: { matcherMatches($0.string, line: line) }) {
                    return sameOption(option, matcher.value)
                }
            }
        }
        return true
    }

    private static func sameOption(_ left: Double?, _ right: Double?) -> Bool {
        guard let left else { return true }
        guard let right else { return false }
        return abs(left - right) < 0.000_1
    }

    static func comparableValue(in line: String) -> Double? {
        let cleaned = TradeListingParser.plain(line)
        let withoutRanges = cleaned.replacingOccurrences(of: #"\([^)]*\)"#, with: "", options: .regularExpression)
        let numbers = numbers(in: withoutRanges)
        guard !numbers.isEmpty else { return nil }
        let ranged = withoutRanges.range(of: #"\d(?:\.\d+)?\s*(?:to|至|到|-)\s*[+-]?\d"#, options: .regularExpression) != nil
        if ranged, numbers.count >= 2 {
            return (numbers[0] + numbers[1]) / 2
        }
        return numbers[0]
    }

    static func canonicalValue(in line: String, ref: String) -> Double? {
        guard let value = comparableValue(in: line) else { return nil }
        guard let english = try? ParserDataStore.shared.languageData("en"),
              let record = english.stat(ref: ref) else { return value }
        let cleaned = TradeListingParser.plain(line)
        if record.matchers.contains(where: { $0.negate && matcherMatches($0.string, line: cleaned) }) {
            return -abs(value)
        }
        if let localized = try? ParserDataStore.shared.languageData("cmn-Hant") {
            let localizedRecords = localized.allStats.filter { $0.ref == ref }
            if localizedRecords.contains(where: { record in
                record.matchers.contains(where: { $0.negate && matcherMatches($0.string, line: cleaned) })
            }) {
                return -abs(value)
            }
        }
        return value
    }

    static func checkedValue(_ stat: ParsedStatLine) -> Double? {
        stat.roll?.value
    }

    static func numbers(in text: String) -> [Double] {
        // A hyphen between digits is a range separator, as in 132-168, not a minus sign.
        guard let regex = try? NSRegularExpression(pattern: #"(?<![\d.])[+-]?\d+(?:\.\d+)?"#) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            guard let swiftRange = Range(match.range, in: text) else { return nil }
            return Double(text[swiftRange])
        }
    }

    private static func tradeCompatible(stat: ParsedStatLine, mod: TradeListingMod) -> Bool {
        guard let tradeId = mod.tradeId else { return true }
        let ids = stat.tradeIds.values.flatMap { $0 }
        if ids.isEmpty { return true }
        let qualified = ids.map { TradeQueryBuilder.qualifiedTradeId($0, option: stat.roll?.option) }
        if qualified.contains(tradeId) {
            return true
        }
        if ids.contains(tradeId) {
            return stat.roll?.option == nil || !OfficialTradeData.hasStat(TradeQueryBuilder.qualifiedTradeId(tradeId, option: stat.roll?.option))
        }
        let hash = tradeId.split(separator: "|").first.map(String.init) ?? tradeId
        guard ids.contains(hash) else { return false }
        if let option = stat.roll?.option {
            return tradeId == TradeQueryBuilder.qualifiedTradeId(hash, option: option)
        }
        return true
    }

    private static func matcherOptionCompatible(stat: ParsedStatLine, line: String) -> Bool {
        guard stat.roll?.option != nil else { return true }
        return matcherMatches(stat: stat, line: line)
    }
}
