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

struct TradeListingFact: Equatable {
    var label: String
    var value: String
}

struct TradeListingMod: Equatable {
    var text: String
    var hash: String?
    var tradeId: String?
}

struct TradeListing: Equatable {
    var id: String
    var name: String
    var itemName: String
    var baseType: String?
    var rarity: String?
    var itemLevel: Int?
    var price: TradeListingPrice?
    var account: String?
    var listed: String?
    var properties: [TradeListingFact]
    var requirements: [TradeListingFact]
    var modLines: [TradeListingMod]

    var mods: [String] { modLines.map(\.text) }
}

enum PriceMatchMode: String, Equatable {
    case quick
    case exact
    case loose

    var lowerPercent: Double {
        switch self {
        case .quick: return 10
        case .exact: return 0
        case .loose: return 15
        }
    }

    var title: String {
        switch self {
        case .quick: return UIStrings.text(.matchQuick)
        case .exact: return UIStrings.text(.matchExact)
        case .loose: return UIStrings.text(.matchLoose)
        }
    }

    var tooltip: String {
        switch self {
        case .quick: return UIStrings.text(.matchQuickTip)
        case .exact: return UIStrings.text(.matchExactTip)
        case .loose: return UIStrings.text(.matchLooseTip)
        }
    }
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
    var rowId: String
    var title: String
    var searchMin: Double?
    var searchMax: Double?
    var enabled: Bool
    var detail: String
    var modifierIndex: Int?
    var statIndex: Int?

    init(
        id: String,
        rowId: String? = nil,
        title: String,
        searchMin: Double?,
        searchMax: Double?,
        enabled: Bool,
        detail: String,
        modifierIndex: Int?,
        statIndex: Int?
    ) {
        self.id = id
        self.rowId = rowId ?? id
        self.title = title
        self.searchMin = searchMin
        self.searchMax = searchMax
        self.enabled = enabled
        self.detail = detail
        self.modifierIndex = modifierIndex
        self.statIndex = statIndex
    }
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
        if !value.isFinite { return "—" }
        if value >= 100 {
            let rounded = value.rounded()
            if rounded >= Double(Int.min) && rounded <= Double(Int.max) {
                return String(Int(rounded))
            }
            return String(format: "%.0f", value)
        }
        if value >= 10 { return String(format: "%.1f", value) }
        if value >= 1 { return String(format: "%.2f", value) }
        if value >= 0.01 { return String(format: "%.3f", value) }
        if value > 0 { return String(format: "%.4f", value) }
        if value.rounded() == value { return String(Int(value)) }
        return String(format: "%.2f", value)
    }

    static func currencyName(_ id: String) -> String {
        switch id {
        case "exalted", "exalted-orb": return UIStrings.text(.exalted)
        case "divine", "divine-orb": return UIStrings.text(.divine)
        case "chaos", "chaos-orb": return UIStrings.text(.chaos)
        case "regal": return UIStrings.text(.regal)
        case "annul": return UIStrings.text(.annul)
        default: return id
        }
    }
}
