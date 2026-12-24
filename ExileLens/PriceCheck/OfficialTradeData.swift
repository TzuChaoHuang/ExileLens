import Foundation

enum OfficialTradeData {
    private static var jsonCache: [String: Any] = [:]
    private static var filterCache: [String: [[String: Any]]] = [:]
    private static var itemCache: [String: [[String: Any]]] = [:]
    private static var statsCache: [[String: Any]]?
    private static var statsENCache: [[String: Any]]?
    private static var statsENTextCache: [String: String]?
    private static var statIdCache: Set<String>?
    private static var filterTextCache: [String: String] = [:]
    private static var optionCache: [String: [(String, String)]] = [:]

    static func json(named name: String) -> Any? {
        if let cached = jsonCache[name] { return cached }
        let bundle = Bundle.main
        let url = bundle.url(forResource: name, withExtension: "json", subdirectory: "TradeData")
            ?? bundle.resourceURL?.appendingPathComponent("TradeData/\(name).json")
        guard let url, let data = try? Data(contentsOf: url), let object = try? JSONSerialization.jsonObject(with: data) else { return nil }
        jsonCache[name] = object
        return object
    }

    static func filters(language: DisplayLanguage) -> [[String: Any]] {
        if let cached = filterCache[language.rawValue] { return cached }
        let file = language == .zhHant ? "filters-zh-TW" : "filters-en"
        let object = json(named: file) as? [String: Any]
        let result = object?["result"] as? [[String: Any]] ?? []
        filterCache[language.rawValue] = result
        return result
    }

    static func items(language: DisplayLanguage) -> [[String: Any]] {
        if let cached = itemCache[language.rawValue] { return cached }
        let file = language == .zhHant ? "items-zh-TW" : "items-en"
        let object = json(named: file) as? [String: Any]
        let result = object?["result"] as? [[String: Any]] ?? []
        itemCache[language.rawValue] = result
        return result
    }

    static func statsZH() -> [[String: Any]] {
        if let statsCache { return statsCache }
        let object = json(named: "stats-zh-TW") as? [String: Any]
        let result = object?["result"] as? [[String: Any]] ?? []
        statsCache = result
        return result
    }

    static func statsEN() -> [[String: Any]] {
        if let statsENCache { return statsENCache }
        let object = json(named: "stats-en") as? [String: Any]
        let result = object?["result"] as? [[String: Any]] ?? []
        statsENCache = result
        return result
    }

    static func englishStatText(group: String, tradeId: String) -> String? {
        if statsENTextCache == nil {
            var map: [String: String] = [:]
            for groupEntry in statsEN() {
                let groupId = groupEntry["id"] as? String ?? ""
                for entry in groupEntry["entries"] as? [[String: Any]] ?? [] {
                    guard let tradeId = entry["id"] as? String, let text = entry["text"] as? String, !text.isEmpty else { continue }
                    map["\(groupId)::\(tradeId)"] = text
                }
            }
            statsENTextCache = map
        }
        return statsENTextCache?["\(group)::\(tradeId)"]
    }

    static func hasStat(_ id: String) -> Bool {
        if let statIdCache { return statIdCache.contains(id) }
        var ids = Set<String>()
        for group in statsZH() {
            for entry in group["entries"] as? [[String: Any]] ?? [] {
                if let tradeId = entry["id"] as? String { ids.insert(tradeId) }
            }
        }
        statIdCache = ids
        return ids.contains(id)
    }

    static func filterText(group: String, id: String) -> String? {
        let key = "\(DisplayLanguage.current.rawValue)::\(group)::\(id)"
        if let cached = filterTextCache[key] { return cached.isEmpty ? nil : cached }
        var found: String?
        for entry in filters(language: DisplayLanguage.current) where (entry["id"] as? String) == group {
            for filter in entry["filters"] as? [[String: Any]] ?? [] where (filter["id"] as? String) == id {
                found = filter["text"] as? String
            }
        }
        filterTextCache[key] = found ?? ""
        return found
    }

    static func options(group: String, id: String) -> [(String, String)] {
        let key = "\(DisplayLanguage.current.rawValue)::\(group)::\(id)"
        if let cached = optionCache[key] { return cached }
        var result: [(String, String)] = []
        for entry in filters(language: DisplayLanguage.current) where (entry["id"] as? String) == group {
            for filter in entry["filters"] as? [[String: Any]] ?? [] where (filter["id"] as? String) == id {
                let options = (filter["option"] as? [String: Any])?["options"] as? [[String: Any]] ?? []
                result = options.map { option in
                    let value = option["id"] as? String ?? ""
                    let text = option["text"] as? String ?? value
                    return (value, text)
                }
            }
        }
        optionCache[key] = result
        return result
    }
}
