import Foundation

struct ItemSuggestion: Equatable {
    enum Kind: String {
        case unique
        case gem
        case base
        case other
    }

    var zhName: String
    var enName: String
    var zhBase: String?
    var enBase: String?
    var namespace: String
    var category: String?
    var uniqueBase: String?
    var kind: Kind
    var legacy: Bool = false

    var usesNameQuery: Bool { namespace == "UNIQUE" }

    var displayName: String {
        switch DisplayLanguage.current {
        case .zhHant:
            if kind == .unique, let zhBase, !zhBase.isEmpty, !zhName.contains(zhBase) { return "\(zhName) \(zhBase)" }
            return zhName
        case .english:
            var name = enName
            if kind == .unique, let enBase, !enBase.isEmpty, !name.contains(enBase) {
                name = "\(name) \(enBase)"
            }
            if legacy {
                let marker = "(\(UIStrings.text(.legacySuffix)))"
                if !name.contains(marker) {
                    name = "\(name) \(marker)"
                }
            }
            return name
        }
    }

    var displayTitle: String { displayName }

    var kindTitle: String {
        switch kind {
        case .unique: return UIStrings.text(.rarityUnique)
        case .gem: return UIStrings.text(.kindGem)
        case .base: return UIStrings.text(.kindBase)
        case .other: return UIStrings.text(.rarityItem)
        }
    }

    var matchNames: [String] {
        var names = [zhName, enName, displayName]
        if let zhBase, !zhBase.isEmpty { names.append(zhBase) }
        if let enBase, !enBase.isEmpty { names.append(enBase) }
        if kind == .unique {
            if let zhBase, !zhBase.isEmpty, !zhName.contains(zhBase) { names.append("\(zhName) \(zhBase)") }
            if let enBase, !enBase.isEmpty, !enName.contains(enBase) { names.append("\(enName) \(enBase)") }
        }
        return names.filter { !$0.isEmpty }
    }

    func matches(_ query: String) -> Bool {
        matchNames.contains { TextMatch.contains(query, in: $0) }
    }

    func equalsAnyName(_ query: String) -> Bool {
        matchNames.contains { TextMatch.equals(query, $0) }
    }

    var exactNames: [String] {
        var names = [zhName, enName, displayName]
        if kind == .unique {
            if let zhBase, !zhBase.isEmpty, !zhName.contains(zhBase) { names.append("\(zhName) \(zhBase)") }
            if let enBase, !enBase.isEmpty, !enName.contains(enBase) { names.append("\(enName) \(enBase)") }
        }
        return names.filter { !$0.isEmpty }
    }

    func equalsExactName(_ query: String) -> Bool {
        exactNames.contains { TextMatch.equals(query, $0) }
    }
}

enum TextMatch {
    static func contains(_ typed: String, in candidate: String) -> Bool {
        let needle = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty, !candidate.isEmpty else { return false }
        return candidate.range(of: needle, options: [.caseInsensitive]) != nil
    }

    static func equals(_ typed: String, _ candidate: String) -> Bool {
        let needle = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return false }
        return candidate.compare(needle, options: [.caseInsensitive]) == .orderedSame
    }
}

final class ItemNameIndex {
    static let shared = ItemNameIndex()

    private var loaded = false
    private var suggestions: [ItemSuggestion] = []

    var officialCount: Int {
        loadIfNeeded()
        return suggestions.count
    }

    func suggest(_ raw: String, limit: Int = 20) -> [ItemSuggestion] {
        loadIfNeeded()
        let query = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        var ranked: [(Int, Int, ItemSuggestion)] = []
        for item in suggestions {
            let display = item.displayName
            guard item.matches(query) else { continue }
            let rank = item.equalsAnyName(query) ? 0 : (item.matchNames.contains { $0.lowercased().hasPrefix(query.lowercased()) } ? 1 : 2)
            ranked.append((rank, display.count, item))
        }
        ranked.sort { left, right in
            if left.0 != right.0 { return left.0 < right.0 }
            if left.1 != right.1 { return left.1 < right.1 }
            return left.2.displayName < right.2.displayName
        }
        var seen = Set<String>()
        var result: [ItemSuggestion] = []
        for entry in ranked {
            let key = "\(entry.2.namespace)::\(entry.2.enName)::\(entry.2.enBase ?? "")::\(entry.2.legacy)::\(entry.2.displayName)"
            if seen.contains(key) { continue }
            seen.insert(key)
            result.append(entry.2)
            if result.count == limit { break }
        }
        return result
    }

    func exactMatch(_ raw: String) -> ItemSuggestion? {
        loadIfNeeded()
        let query = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return nil }
        let matches = suggestions.filter { $0.equalsExactName(query) }
        let uniqueKeys = Set(matches.map { "\($0.namespace)::\($0.enName)::\($0.enBase ?? "")::\($0.legacy)" })
        guard uniqueKeys.count == 1 else { return nil }
        return matches.first
    }

    func resolvedSelection(text: String, selected: ItemSuggestion?) -> ItemSuggestion? {
        if let selected { return selected }
        return exactMatch(text)
    }

    func suggestion(displayName: String) -> ItemSuggestion? {
        loadIfNeeded()
        return suggestions.first { $0.displayName == displayName } ?? suggestions.first { $0.equalsExactName(displayName) }
    }

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        let official = officialSuggestions()
        suggestions = official.isEmpty ? bundledSuggestions() : official
    }

    private func officialSuggestions() -> [ItemSuggestion] {
        guard let chinese = try? ParserDataStore.shared.languageData("cmn-Hant"),
              let english = try? ParserDataStore.shared.languageData("en") else { return [] }
        let zhGroups = OfficialTradeData.items(language: .zhHant)
        let enGroups = OfficialTradeData.items(language: .english)
        guard !zhGroups.isEmpty else { return [] }

        var baseByChinese: [String: ItemRecord] = [:]
        for item in chinese.items where item.namespace == "ITEM" || item.namespace == "GEM" {
            baseByChinese[item.name] = item
        }
        var englishByRef: [String: ItemRecord] = [:]
        for item in english.items where item.namespace == "ITEM" || item.namespace == "GEM" {
            if englishByRef[item.refName] == nil { englishByRef[item.refName] = item }
        }
        var uniqueByNameBase: [String: ItemRecord] = [:]
        var uniqueNamesByChinese: [String: Set<String>] = [:]
        for item in chinese.items where item.namespace == "UNIQUE" {
            uniqueByNameBase["\(item.name)::\(item.uniqueBase ?? "")"] = item
            uniqueNamesByChinese[item.name, default: []].insert(item.refName)
        }

        var resolvedBase: [String: String] = [:]
        for (name, record) in baseByChinese {
            resolvedBase[name] = record.refName
        }
        resolveOfficialBases(zhGroups: zhGroups, enGroups: enGroups, resolved: &resolvedBase)

        var built: [ItemSuggestion] = []
        for group in zhGroups {
            let groupId = group["id"] as? String ?? ""
            let zhEntries = group["entries"] as? [[String: Any]] ?? []
            let enEntries = enGroups.first(where: { ($0["id"] as? String) == groupId })?["entries"] as? [[String: Any]] ?? []
            let uniqueEnglish = resolveUniqueNames(
                zhEntries: zhEntries,
                enEntries: enEntries,
                resolvedBase: resolvedBase,
                uniqueByNameBase: uniqueByNameBase,
                uniqueNamesByChinese: uniqueNamesByChinese
            )
            var uniqueIndex = 0
            for entry in zhEntries {
                let zhType = entry["type"] as? String ?? ""
                let zhName = entry["name"] as? String
                let unique = ((entry["flags"] as? [String: Any])?["unique"] as? Bool) == true
                let legacy = (entry["disc"] as? String) == "legacy"
                if unique, let zhName {
                    let englishName = uniqueEnglish[uniqueIndex]
                    uniqueIndex += 1
                    guard let englishName, !englishName.isEmpty else { continue }
                    let englishBase = resolvedBase[zhType] ?? ""
                    let label = (entry["text"] as? String) ?? "\(zhName) \(zhType)"
                    let category = baseByChinese[zhType]?.category
                        ?? englishByRef[englishBase]?.category
                        ?? uniqueByNameBase["\(zhName)::\(englishBase)"]?.category
                    built.append(ItemSuggestion(
                        zhName: label,
                        enName: englishName,
                        zhBase: zhType,
                        enBase: englishBase.isEmpty ? nil : englishBase,
                        namespace: "UNIQUE",
                        category: category,
                        uniqueBase: englishBase.isEmpty ? nil : englishBase,
                        kind: .unique,
                        legacy: legacy
                    ))
                } else if !zhType.isEmpty, let englishName = resolvedBase[zhType] {
                    let record = baseByChinese[zhType] ?? englishByRef[englishName]
                    built.append(ItemSuggestion(
                        zhName: zhType,
                        enName: englishName,
                        zhBase: nil,
                        enBase: nil,
                        namespace: record?.namespace ?? "ITEM",
                        category: record?.category ?? englishByRef[englishName]?.category,
                        uniqueBase: nil,
                        kind: (record?.namespace ?? englishByRef[englishName]?.namespace) == "GEM" ? .gem : .base,
                        legacy: legacy
                    ))
                }
            }
        }
        return built
    }

    private func resolveOfficialBases(zhGroups: [[String: Any]], enGroups: [[String: Any]], resolved: inout [String: String]) {
        var allTypes = Set<String>()
        for group in zhGroups {
            for entry in group["entries"] as? [[String: Any]] ?? [] {
                if let type = entry["type"] as? String, !type.isEmpty { allTypes.insert(type) }
            }
        }
        var changed = true
        while changed {
            changed = false
            for name in allTypes where resolved[name] == nil {
                if name.hasPrefix("符鍛"), let rest = resolved[String(name.dropFirst(2))] {
                    resolved[name] = "Runeforged \(rest)"
                    changed = true
                } else if name.hasPrefix("符煉"), let rest = resolved[String(name.dropFirst(2))] {
                    resolved[name] = "Runemastered \(rest)"
                    changed = true
                }
            }
        }
        for group in zhGroups {
            let groupId = group["id"] as? String ?? ""
            let zhTypes = (group["entries"] as? [[String: Any]] ?? []).compactMap { entry -> String? in
                guard ((entry["flags"] as? [String: Any])?["unique"] as? Bool) != true else { return nil }
                return entry["type"] as? String
            }
            let enTypes = (enGroups.first(where: { ($0["id"] as? String) == groupId })?["entries"] as? [[String: Any]] ?? []).compactMap { entry -> String? in
                guard ((entry["flags"] as? [String: Any])?["unique"] as? Bool) != true else { return nil }
                return entry["type"] as? String
            }
            fillLocalGaps(zhTypes: zhTypes, enTypes: enTypes, resolved: &resolved)
        }
        let aliases = [
            "腐蝕": "Corrosion",
            "短引線 I": "Short Fuse I",
            "短引線 II": "Short Fuse II",
        ]
        for (name, english) in aliases where resolved[name] == nil {
            resolved[name] = english
        }
    }

    private func fillLocalGaps(zhTypes: [String], enTypes: [String], resolved: inout [String: String]) {
        for index in zhTypes.indices where resolved[zhTypes[index]] == nil {
            var previous: String?
            var next: String?
            if index > 0 {
                for cursor in stride(from: index - 1, through: 0, by: -1) where resolved[zhTypes[cursor]] != nil {
                    previous = resolved[zhTypes[cursor]]
                    break
                }
            }
            if index + 1 < zhTypes.count {
                for cursor in (index + 1)..<zhTypes.count where resolved[zhTypes[cursor]] != nil {
                    next = resolved[zhTypes[cursor]]
                    break
                }
            }
            guard let previous, let next,
                  let previousIndex = enTypes.firstIndex(of: previous),
                  let nextIndex = enTypes[(previousIndex + 1)...].firstIndex(of: next) else { continue }
            let zhGap = zhTypes[(index)...].prefix { resolved[$0] == nil && $0 != zhTypes[nextZhIndex(zhTypes, after: index, resolved: resolved)] }
            let start = zhTypes[..<index].lastIndex(where: { resolved[$0] != nil }).map { $0 + 1 } ?? 0
            let end = nextZhIndex(zhTypes, after: index, resolved: resolved)
            let missing = zhTypes[start..<end].filter { resolved[$0] == nil }
            let englishGap = Array(enTypes[(previousIndex + 1)..<nextIndex])
            let used = Set(zhTypes[start..<end].compactMap { resolved[$0] })
            let unused = englishGap.filter { !used.contains($0) }
            if missing.count == unused.count, missing.count == zhGap.count || missing == Array(zhTypes[start..<end]) {
                for (zhName, enName) in zip(missing, unused) {
                    resolved[zhName] = enName
                }
            }
        }
    }

    private func nextZhIndex(_ zhTypes: [String], after index: Int, resolved: [String: String]) -> Int {
        if index + 1 < zhTypes.count {
            for cursor in (index + 1)..<zhTypes.count where resolved[zhTypes[cursor]] != nil {
                return cursor
            }
        }
        return zhTypes.count
    }

    private func resolveUniqueNames(
        zhEntries: [[String: Any]],
        enEntries: [[String: Any]],
        resolvedBase: [String: String],
        uniqueByNameBase: [String: ItemRecord],
        uniqueNamesByChinese: [String: Set<String>]
    ) -> [String?] {
        let zhUniques = zhEntries.filter { (($0["flags"] as? [String: Any])?["unique"] as? Bool) == true }
        let enUniques = enEntries.filter { (($0["flags"] as? [String: Any])?["unique"] as? Bool) == true }
        var names = Array<String?>(repeating: nil, count: zhUniques.count)
        for (index, entry) in zhUniques.enumerated() {
            let zhName = entry["name"] as? String ?? ""
            let englishBase = resolvedBase[entry["type"] as? String ?? ""] ?? ""
            if let record = uniqueByNameBase["\(zhName)::\(englishBase)"] {
                names[index] = record.refName
            } else if uniqueNamesByChinese[zhName]?.count == 1 {
                names[index] = uniqueNamesByChinese[zhName]?.first
            }
        }
        let bases = Set(zhUniques.compactMap { resolvedBase[$0["type"] as? String ?? ""] })
        for base in bases {
            let zhCurrent = zhUniques.indices.filter {
                resolvedBase[zhUniques[$0]["type"] as? String ?? ""] == base && (zhUniques[$0]["disc"] as? String) != "legacy"
            }
            let enCurrent = enUniques.filter {
                ($0["type"] as? String) == base && ($0["disc"] as? String) != "legacy"
            }
            guard zhCurrent.count == enCurrent.count, !zhCurrent.isEmpty else { continue }
            for (offset, zhIndex) in zhCurrent.enumerated() where names[zhIndex] == nil {
                names[zhIndex] = enCurrent[offset]["name"] as? String
            }
        }
        for (index, entry) in zhUniques.enumerated() where names[index] == nil {
            let zhName = entry["name"] as? String
            let zhType = entry["type"] as? String
            if let match = zhUniques.indices.first(where: {
                names[$0] != nil && zhUniques[$0]["name"] as? String == zhName && zhUniques[$0]["type"] as? String == zhType
            }) {
                names[index] = names[match]
            }
        }
        return names
    }

    private func bundledSuggestions() -> [ItemSuggestion] {
        guard let chinese = try? ParserDataStore.shared.languageData("cmn-Hant"),
              let english = try? ParserDataStore.shared.languageData("en") else { return [] }
        var englishByKey: [String: ItemRecord] = [:]
        for item in english.items {
            englishByKey["\(item.namespace)::\(item.refName)"] = item
        }
        var chineseBase: [String: String] = [:]
        for item in chinese.items where item.namespace == "ITEM" {
            chineseBase[item.refName] = item.name
        }
        var built: [ItemSuggestion] = []
        for item in chinese.items {
            let englishItem = englishByKey["\(item.namespace)::\(item.refName)"]
            let enName = englishItem?.refName ?? item.refName
            guard !enName.isEmpty else { continue }
            let enBase = item.uniqueBase ?? englishItem?.uniqueBase
            built.append(ItemSuggestion(
                zhName: item.name,
                enName: enName,
                zhBase: enBase.flatMap { chineseBase[$0] },
                enBase: enBase,
                namespace: item.namespace,
                category: item.category ?? englishItem?.category,
                uniqueBase: enBase,
                kind: item.namespace == "UNIQUE" ? .unique : (item.namespace == "GEM" ? .gem : .base)
            ))
        }
        return built
    }
}
