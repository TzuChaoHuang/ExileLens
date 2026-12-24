import Foundation

enum OfficialTradeData {
    static func json(named name: String) -> Any? {
        let bundle = Bundle.main
        let url = bundle.url(forResource: name, withExtension: "json", subdirectory: "TradeData")
            ?? bundle.resourceURL?.appendingPathComponent("TradeData/\(name).json")
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }

    static func filters(language: DisplayLanguage) -> [[String: Any]] {
        let file = language == .zhHant ? "filters-zh-TW" : "filters-en"
        let object = json(named: file) as? [String: Any]
        return object?["result"] as? [[String: Any]] ?? []
    }

    static func items(language: DisplayLanguage) -> [[String: Any]] {
        let file = language == .zhHant ? "items-zh-TW" : "items-en"
        let object = json(named: file) as? [String: Any]
        return object?["result"] as? [[String: Any]] ?? []
    }

    static func statsZH() -> [[String: Any]] {
        let object = json(named: "stats-zh-TW") as? [String: Any]
        return object?["result"] as? [[String: Any]] ?? []
    }

    static func filterText(group: String, id: String) -> String? {
        for entry in filters(language: DisplayLanguage.current) where (entry["id"] as? String) == group {
            for filter in entry["filters"] as? [[String: Any]] ?? [] where (filter["id"] as? String) == id {
                return filter["text"] as? String
            }
        }
        return nil
    }

    static func options(group: String, id: String) -> [(String, String)] {
        for entry in filters(language: DisplayLanguage.current) where (entry["id"] as? String) == group {
            for filter in entry["filters"] as? [[String: Any]] ?? [] where (filter["id"] as? String) == id {
                let options = (filter["option"] as? [String: Any])?["options"] as? [[String: Any]] ?? []
                return options.map { option in
                    let value = option["id"] as? String ?? ""
                    let text = option["text"] as? String ?? value
                    return (value, text)
                }
            }
        }
        return []
    }
}
