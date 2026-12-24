import Foundation

enum ItemClipboardFacts {
    private static let labels: Set<String> = [
        "物理傷害", "Physical Damage",
        "火焰傷害", "Fire Damage",
        "冰冷傷害", "Cold Damage",
        "閃電傷害", "Lightning Damage",
        "混沌傷害", "Chaos Damage",
        "元素傷害", "Elemental Damage",
        "暴擊率", "Critical Hit Chance", "Critical Strike Chance",
        "每秒攻擊次數", "Attacks per Second",
        "護甲", "護甲值", "Armour",
        "閃避", "閃避值", "Evasion Rating", "Evasion",
        "能量護盾", "Energy Shield",
        "保護", "Runic Ward",
        "品質", "Quality",
        "物品等級", "Item Level",
        "格擋率", "格擋機率", "Chance to Block", "Block chance",
        "每秒造成傷害", "Damage per Second",
        "裝填時間", "Reload Time",
    ]

    static func displayedValue(_ value: String) -> String {
        switch DisplayLanguage.current {
        case .english:
            return replaceRangeWords(value, words: ["到", "至"], replacement: "to")
        case .zhHant:
            return replaceEnglishRange(value)
        }
    }

    private static func replaceRangeWords(_ value: String, words: [String], replacement: String) -> String {
        var text = value
        for word in words {
            let pattern = #"(\d(?:\.\d+)?)\s*"# + NSRegularExpression.escapedPattern(for: word) + #"\s*(\d(?:\.\d+)?)"#
            text = text.replacingOccurrences(of: pattern, with: "$1 \(replacement) $2", options: .regularExpression)
        }
        return text
    }

    private static func replaceEnglishRange(_ value: String) -> String {
        value.replacingOccurrences(
            of: #"(\d(?:\.\d+)?)\s+to\s+(\d(?:\.\d+)?)"#,
            with: "$1 到 $2",
            options: [.regularExpression, .caseInsensitive]
        )
    }

    static func rows(from raw: String) -> [(label: String, value: String)] {
        let text = ItemParser.normalizedClipboard(raw)
        var rows: [(label: String, value: String)] = []
        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard let colon = trimmed.firstIndex(of: ":") ?? trimmed.firstIndex(of: "：") else { continue }
            let label = String(trimmed[..<colon]).trimmingCharacters(in: .whitespaces)
            guard labels.contains(label) else { continue }
            var value = String(trimmed[trimmed.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            if let marker = value.range(of: " (") {
                value = String(value[..<marker.lowerBound])
            }
            guard !value.isEmpty else { continue }
            rows.append((label, value))
        }
        return rows
    }
}
