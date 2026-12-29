import Foundation

// Parser data and matching rules follow Exiled Exchange 2.
// MIT License, Copyright (c) 2020 Alexander Drozdov.
// The bundled copy of that notice is Resources/UpstreamData/ee2/LICENSE.

struct ClientRegex {
    let pattern: String
    let regex: NSRegularExpression

    func firstMatch(_ text: String) -> NSTextCheckingResult? {
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.firstMatch(in: text, options: [], range: range)
    }

    func matches(_ text: String) -> Bool {
        firstMatch(text) != nil
    }

    func group(_ name: String, in text: String, match: NSTextCheckingResult) -> String? {
        let range = match.range(withName: name)
        guard range.location != NSNotFound, let swiftRange = Range(range, in: text) else { return nil }
        return String(text[swiftRange])
    }

    func capture(_ index: Int, in text: String, match: NSTextCheckingResult) -> String? {
        guard index < match.numberOfRanges else { return nil }
        let range = match.range(at: index)
        guard range.location != NSNotFound, let swiftRange = Range(range, in: text) else { return nil }
        return String(text[swiftRange])
    }
}

final class ClientStrings {
    let language: String
    private let values: [String: Any]
    private var regexCache: [String: ClientRegex] = [:]

    init(language: String, values: [String: Any]) {
        self.language = language
        self.values = values
    }

    func string(_ key: String) -> String {
        values[key] as? String ?? ""
    }

    func regex(_ key: String) -> ClientRegex {
        if let cached = regexCache[key] { return cached }
        guard let object = values[key] as? [String: Any],
              let pattern = object["$regex"] as? String else {
            fatalError("Missing client-string regex \(language).\(key)")
        }
        let flags = object["$flags"] as? String ?? ""
        var options: NSRegularExpression.Options = []
        if flags.contains("i") { options.insert(.caseInsensitive) }
        if flags.contains("m") { options.insert(.anchorsMatchLines) }
        let compiled = try! NSRegularExpression(pattern: pattern, options: options)
        let wrapped = ClientRegex(pattern: pattern, regex: compiled)
        regexCache[key] = wrapped
        return wrapped
    }
}

struct StatMatcherRecord {
    var string: String
    var advanced: String?
    var negate: Bool
    var value: Double?
}

struct StatRecord {
    var ref: String
    var dp: Bool
    var better: Int
    var matchers: [StatMatcherRecord]
    var tradeIds: [String: [String]]
    var id: String = ""
    var tradeOption: Bool = false
}

struct StatGroupRecord {
    var strategy: String
    var test: [Any]
    var stats: [StatRecord]
}

enum StatLookup {
    case stat(StatRecord)
    case group(StatGroupRecord)
}

struct ItemRecord {
    var name: String
    var refName: String
    var namespace: String
    var icon: String
    var tags: [String]
    var category: String?
    var uniqueBase: String?
    var armourAR: (Double, Double)?
    var armourEV: (Double, Double)?
    var armourES: (Double, Double)?
    var mapTier: Int?
    var raw: [String: Any]
}

final class ParserLanguageData {
    let language: String
    let strings: ClientStrings
    let referenceStrings: ClientStrings
    let items: [ItemRecord]
    private let itemsByName: [String: [ItemRecord]]
    private let itemsByRef: [String: [ItemRecord]]
    private let statsByMatch: [String: StatLookup]
    private let statsByRef: [String: StatRecord]
    private let statsByTradeId: [String: StatRecord]
    let allStats: [StatRecord]

    init(language: String, strings: ClientStrings, referenceStrings: ClientStrings, items: [ItemRecord], stats: [(StatLookup, [String], String?)]) {
        self.language = language
        self.strings = strings
        self.referenceStrings = referenceStrings
        self.items = items
        var byName: [String: [ItemRecord]] = [:]
        var byRef: [String: [ItemRecord]] = [:]
        for item in items {
            byName["\(item.namespace)::\(item.name)", default: []].append(item)
            byRef["\(item.namespace)::\(item.refName)", default: []].append(item)
        }
        itemsByName = byName
        itemsByRef = byRef
        var match: [String: StatLookup] = [:]
        var refs: [String: StatRecord] = [:]
        var trade: [String: StatRecord] = [:]
        var collected: [StatRecord] = []
        for (lookup, matchers, _) in stats {
            let records: [StatRecord]
            switch lookup {
            case .stat(let stat):
                records = [stat]
            case .group(let group):
                records = group.stats
            }
            for stat in records {
                collected.append(stat)
                if refs[stat.ref] == nil { refs[stat.ref] = stat }
                for ids in stat.tradeIds.values {
                    for id in ids where trade[id] == nil {
                        trade[id] = stat
                    }
                }
            }
            for matcher in matchers where match[matcher] == nil {
                match[matcher] = lookup
            }
        }
        statsByMatch = match
        statsByRef = refs
        statsByTradeId = trade
        allStats = collected
    }

    func items(namespace: String, name: String, translated: Bool) -> [ItemRecord]? {
        let table = translated ? itemsByName : itemsByRef
        let found = table["\(namespace)::\(name)"]
        return (found?.isEmpty == false) ? found : nil
    }

    func stat(matching text: String) -> StatLookup? {
        statsByMatch[text]
    }

    func stat(ref: String) -> StatRecord? {
        statsByRef[ref]
    }

    func stat(tradeId: String) -> StatRecord? {
        statsByTradeId[tradeId]
    }
}

enum ParserDataError: LocalizedError {
    case missing(String)

    var errorDescription: String? {
        switch self {
        case .missing(let path):
            return UIStrings.format(.parserDataMissing, path)
        }
    }
}

final class ParserDataStore {
    static let shared = ParserDataStore()

    private var cache: [String: ParserLanguageData] = [:]
    private let cacheLock = NSLock()
    private let root: URL

    private init(root: URL = BundledDataStore.shared.root) {
        self.root = root
    }

    func languageData(_ language: String) throws -> ParserLanguageData {
        cacheLock.lock()
        if let cached = cache[language] {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()
        let loaded = try load(language)
        cacheLock.lock()
        if let cached = cache[language] {
            cacheLock.unlock()
            return cached
        }
        cache[language] = loaded
        cacheLock.unlock()
        return loaded
    }

    private func load(_ language: String) throws -> ParserLanguageData {
        let strings = try loadStrings(language)
        let reference = language == "en" ? strings : try loadStrings("en")
        var items = try loadItems(language)
        items.append(contentsOf: TradeItemSupplement.missingRecords(language: language, existing: items))
        items.append(contentsOf: TradeUniqueSupplement.missingRecords(language: language, existing: items))
        var stats = try loadStats(language)
        stats.append(contentsOf: TradeStatSupplement.missingStats(language: language))
        return ParserLanguageData(
            language: language,
            strings: strings,
            referenceStrings: reference,
            items: items,
            stats: stats
        )
    }

    private func loadStrings(_ language: String) throws -> ClientStrings {
        let path = "ee2/\(language)/client_strings.json"
        let url = root.appendingPathComponent(path)
        guard let data = try? Data(contentsOf: url),
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ParserDataError.missing(path)
        }
        return ClientStrings(language: language, values: object)
    }

    private func loadItems(_ language: String) throws -> [ItemRecord] {
        let path = "ee2/\(language)/items.ndjson"
        return try ndjson(path).compactMap(Self.item(from:))
    }

    private func loadStats(_ language: String) throws -> [(StatLookup, [String], String?)] {
        let path = "ee2/\(language)/stats.ndjson"
        return try ndjson(path).map { object in
            if let stats = object["stats"] as? [[String: Any]] {
                let parsed = stats.map { TradeStatSupplement.corrected(Self.stat(from: $0)) }
                let resolve = object["resolve"] as? [String: Any] ?? [:]
                let group = StatGroupRecord(
                    strategy: resolve["strat"] as? String ?? "",
                    test: resolve["test"] as? [Any] ?? [],
                    stats: parsed
                )
                let matchers = parsed.flatMap { stat in
                    stat.matchers.flatMap { matcher -> [String] in
                        var values = [matcher.string]
                        if let advanced = matcher.advanced { values.append(advanced) }
                        return values
                    }
                }
                return (.group(group), matchers, nil)
            }
            let stat = TradeStatSupplement.corrected(Self.stat(from: object))
            let matchers = stat.matchers.flatMap { matcher -> [String] in
                var values = [matcher.string]
                if let advanced = matcher.advanced { values.append(advanced) }
                return values
            }
            return (.stat(stat), matchers, stat.ref)
        }
    }

    private func ndjson(_ relativePath: String) throws -> [[String: Any]] {
        let url = root.appendingPathComponent(relativePath)
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            throw ParserDataError.missing(relativePath)
        }
        let normalized = ItemParser.normalizedClipboard(text)
        var rows: [[String: Any]] = []
        for line in normalized.split(separator: "\n", omittingEmptySubsequences: true) {
            guard let data = line.data(using: .utf8),
                  let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw ParserDataError.missing(relativePath)
            }
            rows.append(object)
        }
        return rows
    }

    private static func item(from object: [String: Any]) -> ItemRecord? {
        guard let name = object["name"] as? String,
              let refName = object["refName"] as? String,
              let namespace = object["namespace"] as? String else { return nil }
        let craftable = object["craftable"] as? [String: Any]
        let unique = object["unique"] as? [String: Any]
        let armour = object["armour"] as? [String: Any]
        let map = object["map"] as? [String: Any]
        return ItemRecord(
            name: name,
            refName: refName,
            namespace: namespace,
            icon: object["icon"] as? String ?? "",
            tags: object["tags"] as? [String] ?? [],
            category: craftable?["category"] as? String,
            uniqueBase: unique?["base"] as? String,
            armourAR: range(armour?["ar"]),
            armourEV: range(armour?["ev"]),
            armourES: range(armour?["es"]),
            mapTier: intValue(map?["tier"]),
            raw: object
        )
    }

    private static func stat(from object: [String: Any]) -> StatRecord {
        let matchers = (object["matchers"] as? [[String: Any]] ?? []).map { matcher in
            StatMatcherRecord(
                string: matcher["string"] as? String ?? "",
                advanced: matcher["advanced"] as? String,
                negate: matcher["negate"] as? Bool ?? false,
                value: doubleValue(matcher["value"])
            )
        }
        let trade = object["trade"] as? [String: Any]
        var ids: [String: [String]] = [:]
        if let rawIds = trade?["ids"] as? [String: Any] {
            for (key, value) in rawIds {
                if let list = value as? [String] {
                    ids[key] = list
                } else if let list = value as? [Any] {
                    ids[key] = list.compactMap { $0 as? String }
                }
            }
        }
        return StatRecord(
            ref: object["ref"] as? String ?? "",
            dp: object["dp"] as? Bool ?? false,
            better: intValue(object["better"]) ?? 0,
            matchers: matchers,
            tradeIds: ids,
            id: object["id"] as? String ?? "",
            tradeOption: trade?["option"] as? Bool ?? false
        )
    }

    private static func range(_ value: Any?) -> (Double, Double)? {
        guard let array = value as? [Any], array.count == 2,
              let min = doubleValue(array[0]), let max = doubleValue(array[1]) else { return nil }
        return (min, max)
    }

    private static func intValue(_ value: Any?) -> Int? {
        if let number = value as? Int { return number }
        if let number = value as? NSNumber { return number.intValue }
        return nil
    }

    private static func doubleValue(_ value: Any?) -> Double? {
        if let number = value as? Double { return number }
        if let number = value as? Int { return Double(number) }
        if let number = value as? NSNumber { return number.doubleValue }
        return nil
    }
}
