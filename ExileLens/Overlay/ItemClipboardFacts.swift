import Foundation

enum ItemClipboardFacts {
    private static let aliases: [String] = [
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
        "Level", "等級",
        "Sockets", "插槽",
        "Stack Size", "堆疊數量",
    ]

    private static let propertyKeys = [
        "MAP_TIER", "ITEM_LEVEL", "CORPSE_LEVEL", "TALISMAN_TIER", "GEM_LEVEL",
        "STACK_SIZE", "SOCKETS", "QUALITY", "PHYSICAL_DAMAGE", "ELEMENTAL_DAMAGE",
        "LIGHTNING_DAMAGE", "COLD_DAMAGE", "FIRE_DAMAGE", "CRIT_CHANCE", "ATTACK_SPEED",
        "ARMOUR", "EVASION", "ENERGY_SHIELD", "RUNIC_WARD", "BLOCK_CHANCE", "AREA_LEVEL",
        "SENTINEL_CHARGE", "CHARM_SLOTS", "BASE_SPIRIT", "WAYSTONE_TIER", "TIMELESS_RADIUS",
        "RELOAD_SPEED", "WAYSTONE_MONSTER_LEVEL", "WAYSTONE_REVIVES", "WAYSTONE_PACK_SIZE",
        "WAYSTONE_MAGIC_MONSTERS", "WAYSTONE_RARE_MONSTERS", "WAYSTONE_DROP_CHANCE",
        "WAYSTONE_RARITY", "WAYSTONE_MONSTER_RARITY", "WAYSTONE_EFFECTIVENESS", "TRIAL_COUNT",
        "HEIST_WINGS_REVEALED", "HEIST_TARGET", "INCURSION_OPEN", "INCURSION_OBSTRUCTED",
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
        let labels = knownLabels()
        var rows: [(label: String, value: String)] = []
        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard let colon = trimmed.firstIndex(of: ":") ?? trimmed.firstIndex(of: "：") else { continue }
            let label = String(trimmed[..<colon]).trimmingCharacters(in: .whitespaces)
            guard accepts(label, labels: labels) else { continue }
            var value = String(trimmed[trimmed.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            value = value.replacingOccurrences(of: #"\s*\([^)]*\)"#, with: "", options: .regularExpression)
            value = value.replacingOccurrences(of: #"\s*（[^）]*）"#, with: "", options: .regularExpression)
            guard !value.isEmpty else { continue }
            rows.append((label, value))
        }
        return rows
    }

    static func accepts(_ label: String, labels: Set<String>? = nil) -> Bool {
        let known = labels ?? knownLabels()
        if known.contains(label) { return true }
        if label.hasPrefix("Quality (") || label.hasPrefix("品質 (") || label.hasPrefix("品質(") { return true }
        return false
    }

    private static func knownLabels() -> Set<String> {
        var labels = Set(aliases)
        for language in ["en", "cmn-Hant"] {
            guard let data = try? ParserDataStore.shared.languageData(language) else { continue }
            for key in propertyKeys {
                let prefix = data.strings.string(key)
                let label = prefix.trimmingCharacters(in: CharacterSet(charactersIn: ":： ")).trimmingCharacters(in: .whitespaces)
                if !label.isEmpty { labels.insert(label) }
            }
        }
        return labels
    }
}
