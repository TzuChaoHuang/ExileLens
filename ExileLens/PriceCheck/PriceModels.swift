import Foundation

enum PriceCheckPhase: Equatable {
    case idle
    case loading(String)
    case currency(CurrencyQuote)
    case listings(TradePriceResult)
    case failed(PriceCheckFailure)
}

struct PriceCheckFailure: Equatable {
    var title: String
    var detail: String
    var needsLogin: Bool
}

struct CurrencyQuote: Equatable {
    var league: String
    var apiId: String
    var unitExalted: Double
    var stackCount: Int
    var divineExalted: Double?
    var source: String
    var note: String?
}

struct TradeListingPrice: Equatable {
    var amount: Double
    var currency: String
}

struct TradeListing: Equatable {
    var id: String
    var name: String
    var price: TradeListingPrice?
    var account: String?
    var mods: [String]
}

struct PriceSuggestion: Equatable {
    var amount: Double
    var currency: String
    var basis: String
}

struct TradePriceResult: Equatable {
    var league: String
    var queryId: String
    var total: Int
    var listings: [TradeListing]
    var suggestion: PriceSuggestion?
    var note: String?
    var tradeURL: URL?
}

struct PriceFilterRow: Equatable {
    var id: String
    var title: String
    var searchMin: Double?
    var enabled: Bool
    var detail: String
}

struct PriceHistoryEntry: Codable, Equatable {
    var id: String
    var title: String
    var summary: String
    var clipboard: String
    var savedAt: Date
}

enum PriceJSON {
    static func double(_ value: Any?) -> Double? {
        if let number = value as? Double { return number }
        if let number = value as? Int { return Double(number) }
        if let number = value as? NSNumber { return number.doubleValue }
        if let text = value as? String { return Double(text) }
        return nil
    }

    static func int(_ value: Any?) -> Int? {
        if let number = value as? Int { return number }
        if let number = value as? NSNumber { return number.intValue }
        if let number = value as? Double { return Int(number) }
        return nil
    }

    static func string(_ value: Any?) -> String? {
        value as? String
    }
}

enum PriceFormat {
    static func amount(_ value: Double) -> String {
        if value >= 100 { return String(Int(value.rounded())) }
        if value >= 10 { return String(format: "%.1f", value) }
        if value >= 1 { return String(format: "%.2f", value) }
        if value >= 0.01 { return String(format: "%.3f", value) }
        if value > 0 { return String(format: "%.4f", value) }
        if value.rounded() == value { return String(Int(value)) }
        return String(format: "%.2f", value)
    }

    static func currencyName(_ id: String) -> String {
        switch id {
        case "exalted", "exalted-orb": return "崇高石"
        case "divine", "divine-orb": return "神聖石"
        case "chaos", "chaos-orb": return "混沌石"
        case "regal": return "富豪石"
        case "annul": return "無效石"
        default: return id
        }
    }
}
