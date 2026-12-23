import Foundation

enum ListingMatch {
    struct Hit: Equatable {
        var lineIndex: Int
        var line: String
        var value: Double?
    }

    static func hits(for item: ParsedItemResult, listing: TradeListing) -> [String: Hit] {
        var used = Set<Int>()
        var found: [String: Hit] = [:]
        for (modifierIndex, modifier) in item.modifiers.enumerated() {
            for (statIndex, stat) in modifier.stats.enumerated() {
                let key = "\(modifierIndex).\(statIndex)"
                guard let index = listing.mods.indices.first(where: { !used.contains($0) && matches(stat: stat, line: listing.mods[$0]) }) else {
                    continue
                }
                used.insert(index)
                let line = listing.mods[index]
                found[key] = Hit(lineIndex: index, line: line, value: comparableValue(in: line))
            }
        }
        return found
    }

    static func matches(stat: ParsedStatLine, line: String) -> Bool {
        let cleaned = TradeListingParser.plain(line)
        for matcher in matchers(for: stat) {
            if matches(matcher: matcher, line: cleaned) { return true }
        }
        return false
    }

    static func comparableValue(in line: String) -> Double? {
        let cleaned = TradeListingParser.plain(line)
        let withoutRanges = cleaned.replacingOccurrences(of: #"\([^)]*\)"#, with: "", options: .regularExpression)
        let numbers = numbers(in: withoutRanges)
        guard !numbers.isEmpty else { return nil }
        let ranged = withoutRanges.range(of: #"\d(?:\.\d+)?\s*(?:to|至|到)\s*[+-]?\d"#, options: .regularExpression) != nil
        if ranged, numbers.count >= 2 {
            return (numbers[0] + numbers[1]) / 2
        }
        return numbers[0]
    }

    static func checkedValue(_ stat: ParsedStatLine) -> Double? {
        guard let roll = stat.roll else { return nil }
        if roll.value < 0, isReducedForm(stat.matcher) {
            return abs(roll.value)
        }
        return roll.value
    }

    private static func matchers(for stat: ParsedStatLine) -> [String] {
        var result = [stat.matcher]
        if let data = try? ParserDataStore.shared.languageData("en"),
           let record = data.stat(ref: stat.ref) {
            for matcher in record.matchers where !result.contains(matcher.string) {
                result.append(matcher.string)
            }
        }
        if let data = try? ParserDataStore.shared.languageData("cmn-Hant"),
           let record = data.stat(ref: stat.ref) {
            for matcher in record.matchers where !result.contains(matcher.string) {
                result.append(matcher.string)
            }
        }
        return result
    }

    private static func matches(matcher: String, line: String) -> Bool {
        let pattern = NSRegularExpression.escapedPattern(for: matcher)
            .replacingOccurrences(of: "#", with: #"[+-]?\d+(?:\.\d+)?"#)
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return false }
        let range = NSRange(line.startIndex..<line.endIndex, in: line)
        return regex.firstMatch(in: line, range: range) != nil
    }

    private static func numbers(in text: String) -> [Double] {
        guard let regex = try? NSRegularExpression(pattern: #"[+-]?\d+(?:\.\d+)?"#) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            guard let swiftRange = Range(match.range, in: text) else { return nil }
            return Double(text[swiftRange])
        }
    }

    private static func isReducedForm(_ matcher: String) -> Bool {
        matcher.contains("減少") || matcher.localizedCaseInsensitiveContains("reduced")
    }
}
