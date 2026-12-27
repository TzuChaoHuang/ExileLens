import Foundation

// Swift rewrite of the Exiled Exchange 2 item parser.
// MIT License, Copyright (c) 2020 Alexander Drozdov.
// Plain Ctrl+C copies without advanced {mod} headers use the same per-line
// fallback that overlay 3.0.7 added, and only when at least one stat matches.

enum ItemParserError: Error {
    case message(String)
}

struct ParsedRollPart: Equatable {
    var value: Double
    var min: Double?
    var max: Double?
}

struct ParsedRoll: Equatable {
    var unscalable: Bool
    var legacy: Bool
    var dp: Bool
    var value: Double
    var min: Double
    var max: Double
    var option: Double?
    var hasRange: Bool
    var parts: [ParsedRollPart]
}

struct ParsedStatLine {
    var ref: String
    var matcher: String
    var roll: ParsedRoll?
    var tradeIds: [String: [String]]
}

struct ParsedModifierLine {
    var type: String
    var generation: String?
    var name: String?
    var tier: Int?
    var rank: Int?
    var tags: [String]
    var rollIncr: Double?
    var stats: [ParsedStatLine]
}

struct ParsedItemResult {
    var language: String
    var name: String
    var baseType: String?
    var itemClass: String?
    var rarity: String?
    var category: String?
    var itemLevel: Int?
    var quality: Int?
    var armourAR: Int?
    var armourEV: Int?
    var armourES: Int?
    var armourRW: Int? = nil
    var armourBLOCK: Int? = nil
    var basePercentile: Int?
    var stackSize: (value: Int, max: Int)?
    var requires: (level: Int, str: Int, dex: Int, int: Int)?
    var infoName: String
    var infoRef: String
    var infoNamespace: String
    var modifiers: [ParsedModifierLine]
    var unknownModifiers: [(text: String, type: String)]
    var rawText: String
    var isUnidentified: Bool = false
    var unidentifiedTier: Int? = nil
    var isCorrupted: Bool = false
    var isTwiceCorrupted: Bool = false
    var isUnmodifiable: Bool = false
    var isMirrored: Bool = false
    var isSanctified: Bool = false
    var isFractured: Bool = false
    var isDesecrated: Bool = false
    var isFoil: Bool = false
    var isExceptional: Bool = false

    var statusFlags: [String] {
        var flags: [String] = []
        if isTwiceCorrupted {
            flags.append("twice-corrupted")
        } else if isCorrupted {
            flags.append("corrupted")
        }
        if isUnmodifiable { flags.append("unmodifiable") }
        if isMirrored { flags.append("mirrored") }
        if isSanctified { flags.append("sanctified") }
        if isFractured { flags.append("fractured") }
        if isDesecrated { flags.append("desecrated") }
        if isFoil { flags.append("foil") }
        if isUnidentified { flags.append("unidentified") }
        return flags
    }
    var gemLevel: Int? = nil
    var socketCount: Int? = nil
    var mapTier: Int? = nil
    var mapMonsterLevel: Int? = nil
    var mapRevives: Int? = nil
    var mapPackSize: Int? = nil
    var mapItemRarity: Int? = nil
    var mapMonsterRarity: Int? = nil
    var mapEffectiveness: Int? = nil
    var mapDropChance: Int? = nil

    func summary() -> [String: Any] {
        var object: [String: Any] = [
            "language": language,
            "name": name,
            "infoName": infoName,
            "infoRef": infoRef,
            "infoNamespace": infoNamespace,
            "modifiers": modifiers.map { mod -> [String: Any] in
                var row: [String: Any] = [
                    "type": mod.type,
                    "tags": mod.tags,
                    "stats": mod.stats.map { stat -> [String: Any] in
                        var statRow: [String: Any] = [
                            "ref": stat.ref,
                            "matcher": stat.matcher,
                        ]
                        if let roll = stat.roll {
                            statRow["roll"] = [
                                "value": roll.value,
                                "min": roll.min,
                                "max": roll.max,
                                "dp": roll.dp,
                                "unscalable": roll.unscalable,
                                "hasRange": roll.hasRange,
                            ]
                        }
                        return statRow
                    },
                ]
                if let generation = mod.generation { row["generation"] = generation }
                if let name = mod.name { row["name"] = name }
                if let tier = mod.tier { row["tier"] = tier }
                if let rank = mod.rank { row["rank"] = rank }
                return row
            },
            "unknownModifiers": unknownModifiers.map { ["text": $0.text, "type": $0.type] },
        ]
        if let baseType { object["baseType"] = baseType }
        if let itemClass { object["itemClass"] = itemClass }
        if let rarity { object["rarity"] = rarity }
        if let category { object["category"] = category }
        if let itemLevel { object["itemLevel"] = itemLevel }
        if let quality { object["quality"] = quality }
        if let armourAR { object["armourAR"] = armourAR }
        if let armourEV { object["armourEV"] = armourEV }
        if let armourES { object["armourES"] = armourES }
        if let basePercentile { object["basePercentile"] = basePercentile }
        if let stackSize { object["stackSize"] = ["value": stackSize.value, "max": stackSize.max] }
        if let requires {
            object["requires"] = [
                "level": requires.level,
                "str": requires.str,
                "dex": requires.dex,
                "int": requires.int,
            ]
        }
        if !statusFlags.isEmpty { object["statusFlags"] = statusFlags }
        return object
    }

    func displayText() -> String {
        var lines = [
            "語言：\(language)",
            "名稱：\(name)",
            "基底：\(baseType ?? infoName)",
            "英文基底：\(infoRef)",
            "種類：\(itemClass ?? "—")",
            "稀有度：\(rarity ?? "—")",
            "分類：\(category ?? "—")",
        ]
        if let itemLevel { lines.append("物品等級：\(itemLevel)") }
        if let quality { lines.append("品質：\(quality)") }
        if let armourAR { lines.append("護甲：\(armourAR)") }
        if let armourEV { lines.append("閃避：\(armourEV)") }
        if let armourES { lines.append("能量護盾：\(armourES)") }
        if let basePercentile { lines.append("基底百分位：\(basePercentile)") }
        if let stackSize { lines.append("堆疊：\(stackSize.value)/\(stackSize.max)") }
        if let requires {
            lines.append("需求：等級 \(requires.level)　力量 \(requires.str)　敏捷 \(requires.dex)　智慧 \(requires.int)")
        }
        if !statusFlags.isEmpty {
            lines.append("狀態：\(statusFlags.joined(separator: "、"))")
        }
        if modifiers.isEmpty {
            lines.append("詞綴：無")
        } else {
            lines.append("詞綴：")
            for mod in modifiers {
                let title = [mod.type, mod.name, mod.tier.map { "T\($0)" }].compactMap { $0 }.joined(separator: " ")
                lines.append("  \(title)")
                for stat in mod.stats {
                    if let roll = stat.roll {
                        if roll.hasRange {
                            lines.append("    \(stat.ref)  \(format(roll.value))（\(format(roll.min))-\(format(roll.max))）")
                        } else {
                            lines.append("    \(stat.ref)  \(format(roll.value))")
                        }
                    } else {
                        lines.append("    \(stat.ref)")
                    }
                }
            }
        }
        if !unknownModifiers.isEmpty {
            lines.append("未辨識：")
            for unknown in unknownModifiers {
                lines.append("  \(unknown.text)")
            }
        }
        return lines.joined(separator: "\n")
    }

    private func format(_ value: Double) -> String {
        SafeNumber.display(value)
    }
}

enum ItemParser {
    static func normalizedClipboard(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{200b}", with: "")
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{2028}", with: "\n")
            .replacingOccurrences(of: "\u{2029}", with: "\n")
    }

    static func parseClipboard(_ clipboard: String) -> Result<ParsedItemResult, ItemParserError> {
        do {
            return .success(try ParserSession(clipboard: clipboard).parse())
        } catch let error as ItemParserError {
            return .failure(error)
        } catch {
            return .failure(.message("item.parse_error"))
        }
    }
}

private enum SectionResult {
    case parsed
    case skipped
    case parserSkipped
}

private final class ParserSession {
    let rawText: String
    var language = "en"
    var data: ParserLanguageData
    var sections: [[String]]
    var name = ""
    var baseType: String?
    var itemClass: String?
    var rarity: String?
    var category: String?
    var itemLevel: Int?
    var quality: Int?
    var armourAR: Int?
    var armourEV: Int?
    var armourES: Int?
    var armourRW: Int?
    var armourBLOCK: Int?
    var basePercentile: Int?
    var stackSize: (value: Int, max: Int)?
    var requires: (level: Int, str: Int, dex: Int, int: Int)?
    var isUnidentified = false
    var unidentifiedTier: Int?
    var isCorrupted = false
    var isTwiceCorrupted = false
    var isUnmodifiable = false
    var isMirrored = false
    var isSanctified = false
    var isFractured = false
    var isDesecrated = false
    var isFoil = false
    var isExceptional = false
    var gemLevel: Int?
    var socketCount: Int?
    var mapTier: Int?
    var mapMonsterLevel: Int?
    var mapRevives: Int?
    var mapPackSize: Int?
    var mapItemRarity: Int?
    var mapMonsterRarity: Int?
    var mapEffectiveness: Int?
    var mapDropChance: Int?
    var info: ItemRecord?
    var infoVariants: [ItemRecord] = []
    var modifiers: [ParsedModifierLine] = []
    var unknownModifiers: [(text: String, type: String)] = []
    var statsByType: [(type: String, ref: String, rolls: [ParsedRoll])] = []

    init(clipboard: String) throws {
        rawText = clipboard
        let detected = Self.detectLanguage(clipboard) ?? "en"
        language = detected
        data = try ParserDataStore.shared.languageData(detected)
        sections = Self.splitSections(clipboard)
    }

    func parse() throws -> ParsedItemResult {
        if sections.isEmpty { throw ItemParserError.message("item.parse_error") }
        if sections[0].count > 2, sections[0][2] == data.strings.string("CANNOT_USE_ITEM"), sections.count > 1 {
            sections[0].removeLast()
            sections[1].insert(contentsOf: sections[0], at: 0)
            sections.removeFirst()
        }
        try parseNamePlate()
        sections.removeFirst()

        let parsers: [(ParserSession) -> Void] = []
        _ = parsers
        try runSection(parseUnidentified)
        parseSuperior()
        parseExceptional()
        try runSection(parseSynthesised)
        try runSection(parseCategoryByHelpText)
        normalizeName()
        try findInDatabase()
        try runSection(parseItemLevel)
        try runSection(parseRequirements)
        try runSection(parseGem)
        try runSection(parseArmour)
        try runSection(parseWeapon)
        try runSection(parseCaster)
        try runSection(parseFlask)
        try runSection(parseJewelery)
        try runSection(parseStackSize)
        try runSection(parseCorrupted)
        try runSection(parseFoil)
        try runSection(parseMap)
        try runSection(parseWaystone)
        try runSection(parseSockets)
        try runSection(parseAugmentSockets)
        try runSection(parseMirrored)
        try runSection(parseSanctified)
        try runSection(parseFracturedItem)
        for _ in 0..<5 {
            try runSection(parseModifiers)
        }
        if modifiers.contains(where: { $0.type == "fractured" }) {
            isFractured = true
        }
        if modifiers.contains(where: { $0.type == "desecrated" }) {
            isDesecrated = true
        }
        sumStats()
        calcBasePercentile()

        guard let info else { throw ItemParserError.message("item.unknown") }
        return ParsedItemResult(
            language: language,
            name: name,
            baseType: baseType,
            itemClass: itemClass,
            rarity: rarity,
            category: category,
            itemLevel: itemLevel,
            quality: quality,
            armourAR: armourAR,
            armourEV: armourEV,
            armourES: armourES,
            armourRW: armourRW,
            armourBLOCK: armourBLOCK,
            basePercentile: basePercentile,
            stackSize: stackSize,
            requires: requires,
            infoName: info.name,
            infoRef: info.refName,
            infoNamespace: info.namespace,
            modifiers: modifiers,
            unknownModifiers: unknownModifiers,
            rawText: rawText,
            isUnidentified: isUnidentified,
            unidentifiedTier: unidentifiedTier,
            isCorrupted: isCorrupted,
            isTwiceCorrupted: isTwiceCorrupted,
            isUnmodifiable: isUnmodifiable,
            isMirrored: isMirrored,
            isSanctified: isSanctified,
            isFractured: isFractured,
            isDesecrated: isDesecrated,
            isFoil: isFoil,
            isExceptional: isExceptional,
            gemLevel: gemLevel,
            socketCount: socketCount,
            mapTier: mapTier,
            mapMonsterLevel: mapMonsterLevel,
            mapRevives: mapRevives,
            mapPackSize: mapPackSize,
            mapItemRarity: mapItemRarity,
            mapMonsterRarity: mapMonsterRarity,
            mapEffectiveness: mapEffectiveness,
            mapDropChance: mapDropChance
        )
    }

    private func runSection(_ parser: ([String]) throws -> SectionResult) throws {
        for section in sections {
            let result = try parser(section)
            if result == .parsed {
                sections.removeAll { $0 == section }
                break
            } else if result == .parserSkipped {
                break
            }
        }
    }

    private static func splitSections(_ text: String) -> [[String]] {
        let cleaned = ItemParser.normalizedClipboard(text)
        var lines = cleaned.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        if lines.last == "" { lines.removeLast() }
        var sections: [[String]] = [[]]
        for line in lines {
            if line == "--------" {
                sections.append([])
            } else {
                sections[sections.count - 1].append(line)
            }
        }
        return sections.filter { !$0.isEmpty }
    }

    private static func detectLanguage(_ text: String) -> String? {
        let cleaned = ItemParser.normalizedClipboard(text)
        for line in cleaned.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
            if line.hasPrefix("物品種類: ") || line.hasPrefix("稀有度: ") { return "cmn-Hant" }
            if line.hasPrefix("Item Class: ") || line.hasPrefix("Rarity: ") { return "en" }
        }
        return nil
    }

    private var strings: ClientStrings { data.strings }
    private var reference: ClientStrings { data.referenceStrings }

    private func parseNamePlate() throws {
        var lines = sections[0]
        guard let first = lines.first else { throw ItemParserError.message("item.parse_error") }
        var missingItemClass = false
        if !first.hasPrefix(strings.string("ITEM_CLASS")) {
            if lines.count >= 2, lines.count <= 3, lines[0].hasPrefix(strings.string("RARITY")) {
                missingItemClass = true
            } else {
                throw ItemParserError.message("item.parse_error")
            }
        } else {
            itemClass = String(lines[0].dropFirst(strings.string("ITEM_CLASS").count))
            lines.removeFirst()
        }
        var rarityText: String?
        if let line = lines.first, line.hasPrefix(strings.string("RARITY")) {
            rarityText = String(line.dropFirst(strings.string("RARITY").count))
            lines.removeFirst()
        }
        guard let nameLine = lines.first else { throw ItemParserError.message("item.parse_error") }
        name = markup(nameLine)
        lines.removeFirst()
        if let baseLine = lines.first {
            baseType = markup(baseLine)
        }
        switch rarityText {
        case strings.string("RARITY_CURRENCY"):
            rarity = "Currency"
            category = "Currency"
        case strings.string("RARITY_DIVCARD"):
            rarity = "Divination Card"
            category = "Divination Card"
        case strings.string("RARITY_GEM"):
            rarity = "Gem"
            category = "Gem"
        case strings.string("RARITY_NORMAL"), strings.string("RARITY_QUEST"):
            rarity = "Normal"
        case strings.string("RARITY_MAGIC"):
            rarity = "Magic"
        case strings.string("RARITY_RARE"):
            rarity = "Rare"
        case strings.string("RARITY_UNIQUE"):
            rarity = "Unique"
        default:
            break
        }
        if missingItemClass { category = "Gem" }
    }

    private func markup(_ text: String) -> String {
        var value = text.replacingOccurrences(of: #"<<set:.+?>>"#, with: "", options: .regularExpression)
        let regex = try! NSRegularExpression(pattern: #"<(if:.+?|elif:.+?|else)>\{(.+?)\}"#)
        let range = NSRange(value.startIndex..<value.endIndex, in: value)
        let matches = regex.matches(in: value, range: range).reversed()
        for match in matches {
            guard let full = Range(match.range, in: value),
                  let typeRange = Range(match.range(at: 1), in: value),
                  let bodyRange = Range(match.range(at: 2), in: value) else { continue }
            let type = String(value[typeRange])
            let body = String(value[bodyRange])
            value.replaceSubrange(full, with: type.hasPrefix("if:") ? body : "")
        }
        return value
    }

    private func parseUnidentified(_ section: [String]) throws -> SectionResult {
        let regex = strings.regex("UNIDENTIFIED")
        guard let match = regex.firstMatch(section[0]) else { return .skipped }
        isUnidentified = true
        if let raw = regex.group("tier", in: section[0], match: match) {
            unidentifiedTier = Int(raw)
        }
        return .parsed
    }

    private func parseSuperior() {
        guard rarity == "Normal" || ((rarity == "Magic" || rarity == "Rare" || rarity == "Unique") && isUnidentified) else { return }
        name = stripRegex(name, reference.regex("ITEM_SUPERIOR")) ?? stripRegex(name, strings.regex("ITEM_SUPERIOR")) ?? name
    }

    private func parseExceptional() {
        guard rarity == "Normal" || ((rarity == "Magic" || rarity == "Rare" || rarity == "Unique") && isUnidentified) else { return }
        if stripRegex(name, reference.regex("ITEM_EXCEPTIONAL")) != nil || stripRegex(name, strings.regex("ITEM_EXCEPTIONAL")) != nil {
            isExceptional = true
        }
        name = stripRegex(name, reference.regex("ITEM_EXCEPTIONAL")) ?? stripRegex(name, strings.regex("ITEM_EXCEPTIONAL")) ?? name
    }

    private func stripRegex(_ text: String, _ regex: ClientRegex) -> String? {
        guard let match = regex.firstMatch(text) else { return nil }
        return regex.capture(1, in: text, match: match)
    }

    private func parseSynthesised(_ section: [String]) throws -> SectionResult {
        guard section.count == 1, section[0] == strings.string("SECTION_SYNTHESISED") else { return .skipped }
        if let baseType {
            self.baseType = stripRegex(baseType, reference.regex("ITEM_SYNTHESISED"))
                ?? stripRegex(baseType, strings.regex("ITEM_SYNTHESISED"))
                ?? baseType
        } else {
            name = stripRegex(name, reference.regex("ITEM_SYNTHESISED"))
                ?? stripRegex(name, strings.regex("ITEM_SYNTHESISED"))
                ?? name
        }
        return .parsed
    }

    private func parseCategoryByHelpText(_ section: [String]) throws -> SectionResult {
        if section[0] == strings.string("BEAST_HELP") {
            category = "Captured Beast"
            return .parsed
        }
        if section[0] == strings.string("METAMORPH_HELP") {
            category = "Metamorph Sample"
            return .parsed
        }
        if section[0] == strings.string("VOIDSTONE_HELP") {
            category = "Voidstone"
            return .parsed
        }
        return .skipped
    }

    private func normalizeName() {
        if rarity == "Magic", let base = magicBasetype(name) {
            name = base
        }
        if rarity == "Normal" || rarity == "Rare" {
            if let baseType {
                self.baseType = stripMapPrefix(baseType)
            } else {
                name = stripMapPrefix(name)
            }
        }
    }

    private func stripMapPrefix(_ text: String) -> String {
        stripRegex(text, reference.regex("MAP_BLIGHTED"))
            ?? stripRegex(text, reference.regex("MAP_BLIGHT_RAVAGED"))
            ?? stripRegex(text, strings.regex("MAP_BLIGHTED"))
            ?? stripRegex(text, strings.regex("MAP_BLIGHT_RAVAGED"))
            ?? text
    }

    private func magicBasetype(_ fullName: String) -> String? {
        let separator: String
        if language == "cmn-Hant" {
            separator = fullName.range(of: #"[\u4e00-\u9fa5]"#, options: .regularExpression) == nil ? " " : ""
        } else {
            separator = " "
        }
        let words = separator.isEmpty ? fullName.map(String.init) : fullName.split(separator: " ").map(String.init)
        var candidates: [String] = []
        for start in 0..<words.count {
            for end in start..<words.count {
                candidates.append(words[start...end].joined(separator: separator))
            }
        }
        let found = candidates.compactMap { candidate -> String? in
            let records = data.items(namespace: "ITEM", name: candidate, translated: false)
                ?? data.items(namespace: "ITEM", name: candidate, translated: true)
            guard let records, records.contains(where: { $0.category != nil }) else { return nil }
            return candidate
        }
        if let base = found.max(by: { $0.count < $1.count }) {
            return base
        }
        // Mixed clipboard: Traditional Chinese labels with an English magic name
        // that the client concatenated without spaces, e.g. Collector'sOverseer Tablet.
        return concatenatedMagicBasetype(fullName)
    }

    private func concatenatedMagicBasetype(_ fullName: String) -> String? {
        var found: [String] = []
        var seen = Set<String>()
        for item in data.items where item.namespace == "ITEM" && item.category != nil {
            for candidate in [item.name, item.refName] where !candidate.isEmpty {
                if seen.insert(candidate).inserted, fullName.contains(candidate) {
                    found.append(candidate)
                }
            }
        }
        return found.max { $0.count < $1.count }
    }

    private func findInDatabase() throws {
        var info = lookupPrimary()
        if info == nil {
            info = lookupTranslated()
        }
        guard var variants = info, !variants.isEmpty else {
            throw ItemParserError.message("item.unknown")
        }
        if variants[0].uniqueBase != nil {
            let matched = variants.filter { $0.uniqueBase == baseType }
            if !matched.isEmpty {
                variants = matched
            } else if let baseType,
                      let baseInfo = data.items(namespace: "ITEM", name: baseType, translated: true)
                        ?? data.items(namespace: "ITEM", name: baseType, translated: false),
                      let ref = baseInfo.first?.refName {
                variants = variants.filter { $0.uniqueBase == ref }
            } else if baseType != nil {
                throw ItemParserError.message("item.unknown")
            }
            if variants.isEmpty {
                throw ItemParserError.message("item.unknown")
            }
        }
        guard let chosen = variants.first else { throw ItemParserError.message("item.unknown") }
        infoVariants = variants
        self.info = chosen
        if category == nil || chosen.category == "BrequelFruit" {
            if let itemCategory = chosen.category {
                category = itemCategory
            } else if let base = chosen.uniqueBase,
                      let baseItem = data.items(namespace: "ITEM", name: base, translated: false)?.first {
                category = baseItem.category
            }
        }
    }

    private func lookupPrimary() -> [ItemRecord]? {
        lookup(translated: false)
    }

    private func lookupTranslated() -> [ItemRecord]? {
        lookup(translated: true)
    }

    private func lookup(translated: Bool) -> [ItemRecord]? {
        if category == "Divination Card" {
            return data.items(namespace: "DIVINATION_CARD", name: name, translated: translated)
        }
        if category == "Captured Beast" {
            return data.items(namespace: "CAPTURED_BEAST", name: baseType ?? name, translated: translated)
        }
        if category == "Gem" || category == "Meta Gem" || category == "Support Gem" {
            return data.items(namespace: "GEM", name: name, translated: translated)
        }
        if category == "Metamorph Sample" {
            return data.items(namespace: "ITEM", name: name, translated: translated)
        }
        if category == "Voidstone" {
            return data.items(namespace: "ITEM", name: "Charged Compass", translated: translated)
        }
        if rarity == "Unique" && !isUnidentified {
            return data.items(namespace: "UNIQUE", name: name, translated: translated)
        }
        return data.items(namespace: "ITEM", name: baseType ?? name, translated: translated)
    }

    private func parseItemLevel(_ section: [String]) throws -> SectionResult {
        let prefix = info?.refName == "Filled Coffin" ? strings.string("CORPSE_LEVEL") : strings.string("ITEM_LEVEL")
        for line in section where line.hasPrefix(prefix) {
            itemLevel = SafeNumber.exactInt(line.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces))
            return .parsed
        }
        return .skipped
    }

    private func parseRequirements(_ section: [String]) throws -> SectionResult {
        guard section[0].hasPrefix(strings.string("REQUIRES")) else { return .skipped }
        if category == "Gem" || category == "Meta Gem" || category == "Support Gem" { return .skipped }
        let regex = strings.regex("REQUIRES_LINE")
        guard let match = regex.firstMatch(section[0]) else {
            throw ItemParserError.message("item.parse_error")
        }
        requires = (
            level: Int(regex.group("level", in: section[0], match: match) ?? "0") ?? 0,
            str: Int(regex.group("str", in: section[0], match: match) ?? "0") ?? 0,
            dex: Int(regex.group("dex", in: section[0], match: match) ?? "0") ?? 0,
            int: Int(regex.group("int", in: section[0], match: match) ?? "0") ?? 0
        )
        return .parsed
    }

    private func parseGem(_ section: [String]) throws -> SectionResult {
        guard category == "Gem" || category == "Meta Gem" || category == "UncutSkillGem" else { return .parserSkipped }
        let index = (category == "Gem" || category == "Meta Gem") ? 1 : 0
        guard section.indices.contains(index), section[index].hasPrefix(strings.string("GEM_LEVEL")) else { return .skipped }
        gemLevel = parseIntPrefix(section[index], strings.string("GEM_LEVEL"))
        if let own = rawText.split(whereSeparator: \.isNewline).compactMap({ line -> Int? in
            let text = String(line)
            guard text.range(of: #"^\d+ Levels? from Gem"#, options: .regularExpression) != nil else { return nil }
            return Int(text.prefix { $0.isNumber })
        }).first {
            gemLevel = own
        } else if let level = gemLevel, level > 20 {
            gemLevel = 20
        }
        parseQuality(section)
        return .parsed
    }

    private func parseArmour(_ section: [String]) throws -> SectionResult {
        var parsed = false
        for line in section {
            if line.hasPrefix(strings.string("ARMOUR")) {
                armourAR = parseIntPrefix(line, strings.string("ARMOUR"))
                parsed = true
            } else if line.hasPrefix(strings.string("EVASION")) {
                armourEV = parseIntPrefix(line, strings.string("EVASION"))
                parsed = true
            } else if line.hasPrefix(strings.string("ENERGY_SHIELD")) {
                armourES = parseIntPrefix(line, strings.string("ENERGY_SHIELD"))
                parsed = true
            } else if line.hasPrefix(strings.string("BLOCK_CHANCE")) {
                armourBLOCK = parseIntPrefix(line, strings.string("BLOCK_CHANCE"))
                parsed = true
            } else if line.hasPrefix(strings.string("RUNIC_WARD")) {
                armourRW = parseIntPrefix(line, strings.string("RUNIC_WARD"))
                parsed = true
            }
        }
        if parsed { parseQuality(section) }
        if rarity == "Unique" {
            armourAR = nil
            armourEV = nil
            armourES = nil
            armourRW = nil
            armourBLOCK = nil
        }
        return parsed ? .parsed : .skipped
    }

    private func parseWeapon(_ section: [String]) throws -> SectionResult {
        let prefixes = [
            "CRIT_CHANCE", "ATTACK_SPEED", "PHYSICAL_DAMAGE", "ELEMENTAL_DAMAGE",
            "FIRE_DAMAGE", "COLD_DAMAGE", "LIGHTNING_DAMAGE", "RELOAD_SPEED", "BASE_SPIRIT",
        ]
        let parsed = section.contains { line in prefixes.contains { line.hasPrefix(strings.string($0)) } }
        if parsed { parseQuality(section) }
        return parsed ? .parsed : .skipped
    }

    private func parseCaster(_ section: [String]) throws -> SectionResult {
        guard category == "Wand" || category == "Sceptre" || category == "Staff" else { return .parserSkipped }
        if section.count == 1, section[0].hasPrefix(strings.string("QUALITY")) {
            parseQuality(section)
            return .parsed
        }
        return .skipped
    }

    private func parseFlask(_ section: [String]) throws -> SectionResult {
        // EE2 calls parseQualityNested whenever this parser runs, including skipped
        // sections, because "SECTION_SKIPPED" is a non-empty string. That is how a
        // standalone Quality line on armour is recorded.
        let parsed = section.contains { strings.regex("FLASK_CHARGES").matches($0) }
        parseQuality(section)
        return parsed ? .parsed : .skipped
    }

    private func parseJewelery(_ section: [String]) throws -> SectionResult {
        guard category == "Amulet" || category == "Ring" || category == "Belt" else { return .parserSkipped }
        let prefix = String(strings.string("QUALITY").prefix { $0 != ":" })
        if section.contains(where: { $0.hasPrefix(prefix) }) { return .parsed }
        return .skipped
    }

    private func parseQuality(_ section: [String]) {
        for line in section where line.hasPrefix(strings.string("QUALITY")) {
            quality = parseIntPrefix(line, strings.string("QUALITY"))
            return
        }
    }

    private func parseStackSize(_ section: [String]) throws -> SectionResult {
        guard rarity == "Normal" || category == "Currency" || category == "Divination Card" || category == "MapFragment" else {
            return .parserSkipped
        }
        guard section[0].hasPrefix(strings.string("STACK_SIZE")) else { return .skipped }
        let cleaned = section[0].dropFirst(strings.string("STACK_SIZE").count).filter { $0.isNumber || $0 == "/" }
        let parts = cleaned.split(separator: "/").compactMap { Int($0) }
        if info?.refName != "Idol of Estazunti", parts.count == 2 {
            stackSize = (parts[0], parts[1])
        }
        return .parsed
    }

    private func parseCorrupted(_ section: [String]) throws -> SectionResult {
        let line = section[0].trimmingCharacters(in: .whitespaces)
        if line == strings.string("CORRUPTED") || line == "已污染" {
            isCorrupted = true
            return .parsed
        }
        if line == strings.string("DOUBLE_CORRUPTED") || line == "雙重汙染" || line == "雙重污染" {
            isCorrupted = true
            isTwiceCorrupted = true
            return .parsed
        }
        if line == strings.string("UNMODIFIABLE") {
            isCorrupted = true
            isUnmodifiable = true
            return .parsed
        }
        return .skipped
    }

    private func parseFoil(_ section: [String]) throws -> SectionResult {
        guard rarity == "Unique" else { return .parserSkipped }
        if section[0].trimmingCharacters(in: .whitespaces) == strings.string("FOIL_UNIQUE") {
            isFoil = true
            return .parsed
        }
        return .skipped
    }

    private func parseMirrored(_ section: [String]) throws -> SectionResult {
        guard section.count == 1 else { return .skipped }
        if section[0].trimmingCharacters(in: .whitespaces) == strings.string("MIRRORED") {
            isMirrored = true
            return .parsed
        }
        return .skipped
    }

    private func parseSanctified(_ section: [String]) throws -> SectionResult {
        guard section.count == 1 else { return .skipped }
        if section[0].trimmingCharacters(in: .whitespaces) == strings.string("SANCTIFIED") {
            isSanctified = true
            return .parsed
        }
        return .skipped
    }

    private func parseFracturedItem(_ section: [String]) throws -> SectionResult {
        guard section.count == 1 else { return .skipped }
        if section[0].trimmingCharacters(in: .whitespaces) == strings.string("FRACTURED_ITEM") {
            isFractured = true
            return .parsed
        }
        return .skipped
    }

    private func parseMap(_ section: [String]) throws -> SectionResult {
        guard section[0].hasPrefix(strings.string("MAP_TIER")) else { return .skipped }
        mapTier = parseIntPrefix(section[0], strings.string("MAP_TIER"))
        return .parsed
    }

    private func parseWaystone(_ section: [String]) throws -> SectionResult {
        let monsterLevel = strings.string("WAYSTONE_MONSTER_LEVEL")
        let revives = strings.string("WAYSTONE_REVIVES")
        guard info?.mapTier != nil, section[0].hasPrefix(monsterLevel) || section[0].hasPrefix(revives) else { return .skipped }
        mapTier = info?.mapTier
        for line in section {
            if line.hasPrefix(monsterLevel) {
                mapMonsterLevel = parseIntPrefix(line, monsterLevel)
            } else if line.hasPrefix(revives) {
                mapRevives = parseIntPrefix(line, revives)
            } else if line.hasPrefix(strings.string("WAYSTONE_PACK_SIZE")) {
                mapPackSize = parseIntPrefix(line, strings.string("WAYSTONE_PACK_SIZE"))
            } else if line.hasPrefix(strings.string("WAYSTONE_RARITY")) {
                mapItemRarity = parseIntPrefix(line, strings.string("WAYSTONE_RARITY"))
            } else if line.hasPrefix(strings.string("WAYSTONE_MONSTER_RARITY")) {
                mapMonsterRarity = parseIntPrefix(line, strings.string("WAYSTONE_MONSTER_RARITY"))
            } else if line.hasPrefix(strings.string("WAYSTONE_EFFECTIVENESS")) {
                mapEffectiveness = parseIntPrefix(line, strings.string("WAYSTONE_EFFECTIVENESS"))
            } else if line.hasPrefix(strings.string("WAYSTONE_MAGIC_MONSTERS")) {
                if mapEffectiveness == nil {
                    mapEffectiveness = parseIntPrefix(line, strings.string("WAYSTONE_MAGIC_MONSTERS"))
                }
            } else if line.hasPrefix(strings.string("WAYSTONE_RARE_MONSTERS")) {
                if mapMonsterRarity == nil {
                    mapMonsterRarity = parseIntPrefix(line, strings.string("WAYSTONE_RARE_MONSTERS"))
                }
            } else if line.hasPrefix(strings.string("WAYSTONE_DROP_CHANCE")) {
                mapDropChance = parseIntPrefix(line, strings.string("WAYSTONE_DROP_CHANCE"))
            }
        }
        return .parsed
    }

    private func parseSockets(_ section: [String]) throws -> SectionResult {
        guard category == "Gem" || category == "Meta Gem" || category == "Support Gem" else { return .skipped }
        guard section[0].hasPrefix(strings.string("SOCKETS")) else { return .skipped }
        return .parsed
    }

    private func parseAugmentSockets(_ section: [String]) throws -> SectionResult {
        guard section[0].hasPrefix(strings.string("SOCKETS")) else { return .skipped }
        let sockets = String(section[0].dropFirst(strings.string("SOCKETS").count))
        socketCount = sockets.filter { $0 == "S" }.count
        return .parsed
    }

    private func parseModifiers(_ section: [String]) throws -> SectionResult {
        guard rarity == "Normal" || rarity == "Magic" || rarity == "Rare" || rarity == "Unique" else {
            return .parserSkipped
        }
        let recognized = section.first { line in
            line.hasSuffix(" (enchant)") || line.hasSuffix(" (rune)") || line.hasPrefix(strings.string("GRANTS_SKILL")) || isModInfo(line)
        }
        if recognized == nil {
            return parsePlainModifiers(section)
        }
        if let recognized, isModInfo(recognized) {
            for group in groupLines(section) {
                let typed = parseModType(group.stats)
                var info = parseModInfo(group.header, fallback: typed.type)
                if category == "Relic", info.type == "explicit" { info.type = "sanctum" }
                parseStats(typed.lines, modifier: info)
                _ = recognized
            }
        } else if let recognized {
            let typed = parseModType(section)
            let type: String
            if recognized.hasSuffix(" (enchant)") {
                type = "enchant"
            } else if recognized.hasPrefix(strings.string("GRANTS_SKILL")) {
                type = "skill"
            } else {
                type = "rune"
            }
            parseStats(typed.lines, modifier: ParsedModifierLine(type: type, generation: nil, name: nil, tier: nil, rank: nil, tags: [], rollIncr: nil, stats: []))
        }
        return .parsed
    }

    private func parsePlainModifiers(_ section: [String]) -> SectionResult {
        var found = false
        var pending: [ParsedModifierLine] = []
        var pendingUnknown: [(String, String)] = []
        let tagged = section.contains { line in
            line.hasSuffix(" (enchant)") || line.hasSuffix(" (scourge)") || line.hasSuffix(" (rune)")
                || line.hasSuffix(" (added rune)") || line.hasPrefix(strings.string("GRANTS_SKILL"))
        }
        if tagged {
            let typed = parseModType(section)
            var modifier = ParsedModifierLine(type: typed.type, generation: nil, name: nil, tier: nil, rank: nil, tags: [], rollIncr: nil, stats: [])
            let beforeUnknown = unknownModifiers.count
            parseStats(typed.lines, modifier: &modifier)
            pendingUnknown.append(contentsOf: unknownModifiers.suffix(unknownModifiers.count - beforeUnknown).map { ($0.text, $0.type) })
            unknownModifiers.removeLast(unknownModifiers.count - beforeUnknown)
            if !modifier.stats.isEmpty { found = true }
            pending.append(modifier)
        } else {
            for line in section {
                var typed = parseModType([line])
                if typed.type == "explicit", category == "Relic" { typed.type = "sanctum" }
                var modifier = ParsedModifierLine(type: typed.type, generation: nil, name: nil, tier: nil, rank: nil, tags: [], rollIncr: nil, stats: [])
                let beforeUnknown = unknownModifiers.count
                parseStats(typed.lines, modifier: &modifier)
                let newUnknown = unknownModifiers.suffix(unknownModifiers.count - beforeUnknown)
                unknownModifiers.removeLast(unknownModifiers.count - beforeUnknown)
                if !modifier.stats.isEmpty {
                    found = true
                    pending.append(modifier)
                }
                pendingUnknown.append(contentsOf: newUnknown.map { ($0.text, $0.type) })
            }
        }
        guard found else { return .skipped }
        modifiers.append(contentsOf: pending.filter { !$0.stats.isEmpty })
        unknownModifiers.append(contentsOf: pendingUnknown.map { (text: $0.0, type: $0.1) })
        return .parsed
    }

    private func isModInfo(_ line: String) -> Bool {
        line.hasPrefix("{") && line.hasSuffix("}")
    }

    private func groupLines(_ lines: [String]) -> [(header: String, stats: [String])] {
        var groups: [(String, [String])] = []
        var current: (String, [String])?
        for line in lines {
            if isModInfo(line) {
                if let current { groups.append(current) }
                current = (line, [])
            } else {
                current?.1.append(line)
            }
        }
        if let current { groups.append(current) }
        return groups
    }

    private func parseModType(_ lines: [String]) -> (type: String, lines: [String]) {
        if lines.first == strings.string("VEILED_PREFIX") || lines.first == strings.string("VEILED_SUFFIX") {
            return ("veiled", lines)
        }
        let endings: [(String, String)] = [
            (" (scourge)", "scourge"),
            (" (enchant)", "enchant"),
            (" (implicit)", "implicit"),
            (" (fractured)", "fractured"),
            (" (crafted)", "crafted"),
            (" (rune)", "rune"),
            (" (added rune)", "added-rune"),
            (" (desecrated)", "desecrated"),
        ]
        for (ending, type) in endings where lines.contains(where: { $0.hasSuffix(ending) }) {
            return (type, lines.map { $0.hasSuffix(ending) ? String($0.dropLast(ending.count)) : $0 })
        }
        return ("explicit", lines)
    }

    private func parseModInfo(_ line: String, fallback: String) -> ParsedModifierLine {
        let inner = String(line.dropFirst().dropLast())
        let parts = inner.components(separatedBy: "\u{2014}").map { $0.trimmingCharacters(in: .whitespaces) }
        let modText = parts.first ?? ""
        var type = fallback
        var generation: String?
        var name: String?
        var tier: Int?
        var rank: Int?
        if strings.regex("EATER_IMPLICIT").matches(modText) || strings.regex("EXARCH_IMPLICIT").matches(modText) {
            generation = "eldritch"
        } else if let match = strings.regex("MODIFIER_LINE").firstMatch(modText) {
            let regex = strings.regex("MODIFIER_LINE")
            var kind = regex.group("type", in: modText, match: match) ?? ""
            if kind.hasPrefix(strings.string("FRACTURED_MODIFIER")) {
                kind = String(kind.dropFirst(strings.string("FRACTURED_MODIFIER").count)).trimmingCharacters(in: .whitespaces)
                type = "fractured"
            }
            if kind.hasPrefix(strings.string("DESECRATED_MODIFIER")) {
                kind = String(kind.dropFirst(strings.string("DESECRATED_MODIFIER").count)).trimmingCharacters(in: .whitespaces)
                if type != "fractured" { type = "desecrated" }
            } else if kind.hasPrefix(strings.string("CRAFTED_MODIFIER")) {
                kind = String(kind.dropFirst(strings.string("CRAFTED_MODIFIER").count)).trimmingCharacters(in: .whitespaces)
                if type != "fractured" { type = "crafted" }
            }
            switch kind {
            case strings.string("PREFIX_MODIFIER"): generation = "prefix"
            case strings.string("SUFFIX_MODIFIER"): generation = "suffix"
            case strings.string("CORRUPTED_MODIFIER"), strings.string("CORRUPTED_IMPLICIT"):
                generation = "corrupted"
                type = "enchant"
            case strings.string("IMPLICIT_MODIFIER"): type = "implicit"
            case strings.string("ENCHANT_MODIFIER"): type = "enchant"
            case strings.string("VAAL_UNIQUE_MODIFIER"): generation = "mutated"
            default: break
            }
            if let rawName = regex.group("name", in: modText, match: match), !rawName.isEmpty { name = rawName }
            if let rawTier = regex.group("tier", in: modText, match: match) { tier = Int(rawTier) }
            if let rawRank = regex.group("rank", in: modText, match: match) { rank = Int(rawRank) }
        }
        let second = parts.count > 1 ? parts[1] : nil
        let third = parts.count > 2 ? parts[2] : nil
        let increased = strings.regex("MODIFIER_INCREASED")
        let incrText: String?
        if let third {
            incrText = third
        } else if let second, increased.matches(second) {
            incrText = second
        } else {
            incrText = nil
        }
        let tagsText = (second != nil && incrText != second) ? second : nil
        let tags = tagsText?.components(separatedBy: ", ") ?? []
        var rollIncr: Double?
        if let incrText, let match = increased.firstMatch(incrText), let raw = increased.capture(1, in: incrText, match: match) {
            rollIncr = Double(raw)
        }
        return ParsedModifierLine(type: type, generation: generation, name: name, tier: tier, rank: rank, tags: tags, rollIncr: rollIncr, stats: [])
    }

    private func parseStats(_ lines: [String], modifier: ParsedModifierLine) {
        var mutable = modifier
        parseStats(lines, modifier: &mutable)
        modifiers.append(mutable)
    }

    private func parseStats(_ lines: [String], modifier: inout ParsedModifierLine) {
        if modifier.type == "veiled" { return }
        var index = 0
        var reminder = false
        let left = try! NSRegularExpression(pattern: #"^\s*(?:\(|（)"#)
        let right = try! NSRegularExpression(pattern: #"(?:\)|）)\s*$"#)
        while index < lines.count {
            if matches(left, lines[index]) { reminder = true }
            if reminder && matches(right, lines[index]) {
                reminder = false
                index += 1
                continue
            }
            if reminder {
                index += 1
                continue
            }
            var parsed = false
            for end in index..<lines.count {
                var text = lines[index...end].joined(separator: "\n")
                let unscalableSuffix = strings.string("UNSCALABLE_VALUE")
                let unscalable = !unscalableSuffix.isEmpty && text.hasSuffix(unscalableSuffix)
                if unscalable { text = String(text.dropLast(unscalableSuffix.count)) }
                if let stat = tryParseTranslation(text, modType: modifier.type, unscalable: unscalable) {
                    if stat.ref == "Grants Skill: Parry" || stat.ref == "Grants Skill: Raise Shield" || stat.ref == "Grants Skill: Spear Throw" {
                        parsed = true
                        index = end
                        break
                    }
                    modifier.stats.append(stat)
                    parsed = true
                    index = end
                    break
                }
            }
            if !parsed {
                unknownModifiers.append((lines[index], modifier.type))
            }
            index += 1
        }
    }

    private func matches(_ regex: NSRegularExpression, _ text: String) -> Bool {
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.firstMatch(in: text, range: range) != nil
    }

    private func tryParseTranslation(_ text: String, modType: String, unscalable: Bool) -> ParsedStatLine? {
        for combination in placeholderCombinations(text) {
            guard let found = findAndResolve(combination.stat, modType: modType, roll: combination.values.count == 1 ? combination.values[0].roll : nil) else {
                continue
            }
            let realType = modType == "added-rune" ? "rune" : modType
            let hasTrade = found.stat.tradeIds[realType] != nil
            let grants = found.stat.ref.hasPrefix(reference.string("GRANTS_SKILL"))
            if !hasTrade && !grants { continue }
            let roll = parseRoll(found: found, values: combination.values, unscalable: unscalable)
            return ParsedStatLine(ref: found.stat.ref, matcher: found.matcher.string, roll: roll, tradeIds: found.stat.tradeIds)
        }
        return nil
    }

    private struct PlaceholderValue {
        var roll: Double
        var rollText: String
        var decimal: Bool
        var bounds: (min: Double, max: Double)?
    }

    private func placeholderCombinations(_ stat: String) -> [(stat: String, values: [PlaceholderValue])] {
        var working = stat.replacingOccurrences(of: "()", with: "").replacingOccurrences(of: "(...)", with: "")
        let regex = try! NSRegularExpression(
            pattern: #"(?<value>(?<!\d|\))[+-]?\d+(?:\.\d+)?)(?:\((?<min>.[^)-]*)(?:-(?<max>[^)]+))?\))?"#
        )
        let ns = working as NSString
        let matches = regex.matches(in: working, range: NSRange(location: 0, length: ns.length))
        var values: [PlaceholderValue] = []
        var rebuilt = ""
        var cursor = 0
        for match in matches {
            rebuilt += ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            let rollText = ns.substring(with: match.range(withName: "value"))
            let minRange = match.range(withName: "min")
            let maxRange = match.range(withName: "max")
            var minText = minRange.location == NSNotFound ? nil : ns.substring(with: minRange)
            var maxText = maxRange.location == NSNotFound ? nil : ns.substring(with: maxRange)
            if minText != nil && maxText == nil { maxText = minText }
            let minNumber = minText.flatMap(Double.init)
            let maxNumber = maxText.flatMap(Double.init)
            var bounds: (Double, Double)?
            if let minNumber, let maxNumber {
                bounds = (minNumber, maxNumber)
                rebuilt += "#"
            } else if minText != nil {
                rebuilt += "#(\(minText ?? "")-\(maxText ?? ""))"
            } else {
                rebuilt += "#"
            }
            values.append(
                PlaceholderValue(
                    roll: Double(rollText) ?? 0,
                    rollText: rollText,
                    decimal: rollText.contains(".") || (minText?.contains(".") ?? false) || (maxText?.contains(".") ?? false),
                    bounds: bounds
                )
            )
            cursor = match.range.location + match.range.length
        }
        rebuilt += ns.substring(from: cursor)
        working = rebuilt

        let maps: [[[Int]]] = [
            [[]],
            [[0], []],
            [[0, 1], [0], [1], []],
            [[0, 1, 2], [1, 2], [0, 2], [0, 1], [2], [1], [0], []],
            [[0, 1, 2, 3], [1, 2, 3], [0, 2, 3], [0, 1, 3], [0, 1, 2], [2, 3], [1, 3], [1, 2], [0, 3], [0, 2], [0, 1], [3], [2], [1], [0], []],
        ]
        var combinations: [(String, [PlaceholderValue])] = []
        if values.count < maps.count {
            for replacement in maps[values.count] {
                var idx = -1
                let replaced = working.replacingOccurrences(of: "#", with: "\u{0}")
                var output = ""
                for char in replaced {
                    if char == "\u{0}" {
                        idx += 1
                        output += replacement.contains(idx) ? values[idx].rollText : "#"
                    } else {
                        output.append(char)
                    }
                }
                let kept = values.enumerated().compactMap { replacement.contains($0.offset) ? nil : $0.element }
                combinations.append((output, kept))
            }
        }
        combinations.append((stat, []))
        return combinations
    }

    private func findAndResolve(_ matchStr: String, modType: String, roll: Double?) -> (stat: StatRecord, matcher: StatMatcherRecord)? {
        guard let lookup = data.stat(matching: matchStr) else { return nil }
        let stat: StatRecord?
        switch lookup {
        case .stat(let record):
            stat = record
        case .group(let group):
            stat = resolve(group, matchStr: matchStr, modType: modType)
        }
        guard let stat else { return nil }
        guard let matcher = stat.matchers.first(where: { $0.string == matchStr || $0.advanced == matchStr }) else { return nil }
        return (stat, matcher)
    }

    private func resolve(_ group: StatGroupRecord, matchStr: String, modType: String) -> StatRecord? {
        let mapping = group.stats.map { $0.tradeIds[modType] != nil }
        let onTrade = zip(group.stats, mapping).compactMap { $0.1 ? $0.0 : nil }
        if onTrade.count == 1 { return onTrade[0] }
        let filteredTest = zip(group.test, mapping).compactMap { $0.1 ? $0.0 : nil }

        switch group.strategy {
        case "select":
            var idx = filteredTest.firstIndex { expected in
                guard let expected = expected as? String else { return false }
                return categoryMatches(expected)
            }
            if idx == nil {
                idx = filteredTest.firstIndex { ($0 as? String) == rarity }
            }
            if idx == nil { idx = filteredTest.firstIndex { $0 is NSNull } }
            if let idx, onTrade.indices.contains(idx) { return onTrade[idx] }
        case "filter":
            var flags = filteredTest.map { expected -> Bool in
                guard let expected = expected as? String else { return false }
                return categoryMatches(expected)
            }
            if !flags.contains(true) {
                flags = filteredTest.map { $0 is NSNull }
            }
            for (index, flag) in flags.enumerated() where flag && onTrade.indices.contains(index) {
                if onTrade[index].matchers.contains(where: { $0.string == matchStr || $0.advanced == matchStr }) {
                    return onTrade[index]
                }
            }
        case "only-type":
            var idx = filteredTest.firstIndex { expected in
                guard let expected = expected as? [String: String], let categoryName = expected[modType] else { return false }
                return categoryMatches(categoryName)
            }
            if idx == nil { idx = filteredTest.firstIndex { $0 is NSNull } }
            if let idx, onTrade.indices.contains(idx) { return onTrade[idx] }
        case "with-ref":
            var idx = filteredTest.firstIndex { ($0 as? String) == info?.refName }
            if idx == nil { idx = filteredTest.firstIndex { $0 is NSNull } }
            if let idx, onTrade.indices.contains(idx) { return onTrade[idx] }
        case "trivial-merge":
            let matched = matchStr.isEmpty ? onTrade : onTrade.filter { stat in
                stat.matchers.contains { $0.string == matchStr || $0.advanced == matchStr }
            }
            guard var merged = matched.first else { return nil }
            for stat in matched.dropFirst() {
                for (type, ids) in stat.tradeIds {
                    var current = merged.tradeIds[type] ?? []
                    for id in ids where !current.contains(id) { current.append(id) }
                    merged.tradeIds[type] = current
                }
            }
            return merged
        default:
            break
        }
        return nil
    }

    private func categoryMatches(_ expected: String) -> Bool {
        guard let category else { return false }
        switch expected {
        case "WEAPON":
            return Self.weapons.contains(category)
        case "ARMOUR":
            return Self.armours.contains(category)
        default:
            return expected == category
        }
    }

    private func parseRoll(found: (stat: StatRecord, matcher: StatMatcherRecord), values: [PlaceholderValue], unscalable: Bool) -> ParsedRoll? {
        var values = values
        if found.matcher.negate {
            for index in values.indices {
                values[index].roll *= -1
                if let bounds = values[index].bounds {
                    values[index].bounds = (-bounds.min, -bounds.max)
                }
            }
        }
        if found.stat.ref == "# uses remaining", !values.isEmpty {
            values[0].bounds = (1, values[0].bounds?.max ?? values[0].roll)
        }
        var legacy = false
        for index in values.indices {
            guard var bounds = values[index].bounds else { continue }
            if bounds.min > bounds.max { bounds = (bounds.max, bounds.min) }
            if values[index].roll > bounds.max {
                bounds.max = values[index].roll
                legacy = true
            }
            if values[index].roll < bounds.min {
                bounds.min = values[index].roll
                legacy = true
            }
            values[index].bounds = bounds
        }
        let clipboardHadRange = values.contains { $0.bounds != nil }
        if values.isEmpty, let fixed = found.matcher.value {
            values = [PlaceholderValue(roll: fixed, rollText: String(fixed), decimal: false, bounds: (fixed, fixed))]
        }
        guard !values.isEmpty else { return nil }
        let parts = values.map { value in
            ParsedRollPart(
                value: value.roll,
                min: clipboardHadRange ? value.bounds?.min : nil,
                max: clipboardHadRange ? value.bounds?.max : nil
            )
        }
        return ParsedRoll(
            unscalable: unscalable,
            legacy: legacy,
            dp: found.stat.dp || values.contains { $0.decimal },
            value: average(values.map(\.roll)),
            min: average(values.map { $0.bounds?.min ?? $0.roll }),
            max: average(values.map { $0.bounds?.max ?? $0.roll }),
            option: found.matcher.value,
            hasRange: clipboardHadRange,
            parts: parts
        )
    }

    private func average(_ values: [Double]) -> Double {
        if values.count == 4 || values.count == 2 {
            return values.reduce(0, +) / Double(values.count)
        }
        return values.first ?? 0
    }

    private func sumStats() {
        var merged: [(type: String, ref: String, rolls: [ParsedRoll])] = []
        for mod in modifiers {
            for stat in mod.stats {
                if merged.contains(where: { $0.ref == stat.ref && canGroup($0.type, mod.type) }) { continue }
                var rolls: [ParsedRoll] = []
                var fractured = false
                for other in modifiers where canGroup(other.type, mod.type) {
                    if let match = other.stats.first(where: { $0.ref == stat.ref }), var roll = match.roll {
                        if let incr = other.rollIncr, !roll.unscalable {
                            roll.value = increased(roll.value, incr, roll.dp)
                            roll.min = increased(roll.min, incr, roll.dp)
                            roll.max = increased(roll.max, incr, roll.dp)
                        }
                        if other.type == "fractured" { fractured = true }
                        rolls.append(roll)
                    }
                }
                merged.append((fractured ? "fractured" : mod.type, stat.ref, rolls))
            }
        }
        statsByType = merged
    }

    private func canGroup(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        let explicit: Set<String> = ["explicit", "fractured", "veiled", "desecrated", "crafted", "sanctum"]
        return explicit.contains(a) && explicit.contains(b)
    }

    private func increased(_ value: Double, _ percent: Double, _ dp: Bool) -> Double {
        let result = value + (value * percent) / 100
        let rounding = pow(10.0, dp ? 2.0 : 0.0)
        let scaled = (result + Double.ulpOfOne) * rounding
        return trunc(scaled) / rounding
    }

    private func calcBasePercentile() {
        let armour: ItemRecord?
        if let base = info?.uniqueBase {
            armour = data.items(namespace: "ITEM", name: base, translated: false)?.first
        } else {
            armour = info
        }
        guard let armour else { return }
        if let total = armourAR, let bounds = armour.armourAR {
            basePercentile = percentile(total: Double(total), bounds: bounds, flat: ["# to Armour"], incr: [
                "#% increased Armour",
                "#% increased Armour and Energy Shield",
                "#% increased Armour and Evasion",
                "#% increased Armour, Evasion and Energy Shield",
            ])
        } else if let total = armourEV, let bounds = armour.armourEV {
            basePercentile = percentile(total: Double(total), bounds: bounds, flat: ["# to Evasion Rating"], incr: [
                "#% increased Evasion Rating",
                "#% increased Armour and Evasion",
                "#% increased Evasion and Energy Shield",
                "#% increased Armour, Evasion and Energy Shield",
            ])
        } else if let total = armourES, let bounds = armour.armourES {
            basePercentile = percentile(total: Double(total), bounds: bounds, flat: ["# to maximum Energy Shield"], incr: [
                "#% increased Energy Shield",
                "#% increased Armour and Energy Shield",
                "#% increased Evasion and Energy Shield",
                "#% increased Armour, Evasion and Energy Shield",
            ])
        }
    }

    private func percentile(total: Double, bounds: (Double, Double), flat: [String], incr: [String]) -> Int {
        var flatTotal = 0.0
        var incrTotal = 0.0
        for calc in statsByType {
            let sum = calc.rolls.reduce(0) { $0 + $1.value }
            if flat.contains(calc.ref) { flatTotal += sum }
            else if incr.contains(calc.ref) { incrTotal += sum }
        }
        let quality = Double(quality ?? 0)
        let roll = total / (1 + quality / 100) / (1 + incrTotal / 100) - flatTotal
        let span = bounds.1 - bounds.0
        let raw = span == 0 ? (roll < bounds.0 ? -Double.infinity : (roll > bounds.0 ? Double.infinity : Double.nan)) : ((roll - bounds.0) / span) * 100
        if raw.isNaN { return 0 }
        if raw.isInfinite { return raw > 0 ? 100 : 0 }
        let rounded = raw.rounded()
        guard rounded.isFinite, let value = SafeNumber.exactInt(rounded) else { return rounded > 0 ? 100 : 0 }
        return min(max(value, 0), 100)
    }

    private func parseIntPrefix(_ line: String, _ prefix: String) -> Int {
        let rest = line.dropFirst(prefix.count)
        var digits = ""
        for char in rest {
            if char == "+" || char == "-" || char.isNumber {
                digits.append(char)
            } else if !digits.isEmpty {
                break
            }
        }
        return Int(digits) ?? 0
    }

    private static let weapons: Set<String> = [
        "Claw", "Dagger", "Rune Dagger", "One Hand Axe", "One Hand Mace", "One Hand Sword",
        "Sceptre", "Wand", "Bow", "Staff", "Warstaff", "Two Hand Axe", "Two Hand Mace",
        "Two Hand Sword", "Fishing Rod", "Crossbow", "Spear", "Flail", "Talisman", "TrapTool",
    ]

    private static let armours: Set<String> = [
        "Body Armour", "Boots", "Gloves", "Helmet", "Focus", "Buckler", "Shield", "Targe", "CrestShield",
    ]
}
