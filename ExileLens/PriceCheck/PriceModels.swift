import Foundation

enum PriceCheckPhase: Equatable {
    case idle
    case loading(String)
    case currency(CurrencyQuote)
    case listings(TradePriceResult)
    case failed(PriceCheckFailure)
}

struct PriceCheckFailure: Equatable {
    enum Kind: Equatable {
        case priceCheckFailed
        case exaltedUnit
        case tradeNoQueryId
        case rateLimited
        case loginRequired(status: Int, message: String)
        case tradeSearchFailed(status: Int, message: String)
        case transport(String)
    }

    var kind: Kind
    var needsLogin: Bool

    var title: String {
        switch kind {
        case .priceCheckFailed, .transport: return UIStrings.text(.priceCheckFailed)
        case .exaltedUnit: return UIStrings.text(.exaltedUnitTitle)
        case .tradeNoQueryId: return UIStrings.text(.tradeNoQueryId)
        case .rateLimited: return UIStrings.text(.rateLimitedTitle)
        case .loginRequired: return UIStrings.text(.tradeLoginRequiredTitle)
        case .tradeSearchFailed: return UIStrings.text(.tradeSearchFailed)
        }
    }

    var detail: String {
        switch kind {
        case .priceCheckFailed: return UIStrings.text(.priceCheckFailed)
        case .exaltedUnit: return UIStrings.text(.exaltedUnitDetail)
        case .tradeNoQueryId: return UIStrings.text(.tradeNoQueryDetail)
        case .rateLimited: return UIStrings.text(.rateLimitedDetail)
        case .loginRequired(let status, let message):
            return UIStrings.format(.tradeLoginRequiredDetail, status, message.isEmpty ? UIStrings.text(.noErrorDetail) : message)
        case .tradeSearchFailed(let status, let message):
            return UIStrings.format(.httpStatusDetail, status, message.isEmpty ? UIStrings.text(.noErrorDetail) : message)
        case .transport(let message):
            return message.isEmpty ? UIStrings.text(.noErrorDetail) : message
        }
    }
}

enum CurrencyQuoteNote: Equatable {
    case scoutFailed
    case scoutMissing
}

struct CurrencyQuote: Equatable {
    var league: String
    var apiId: String
    var unitExalted: Double
    var stackCount: Int
    var divineExalted: Double?
    var source: String
    var noteKind: CurrencyQuoteNote?

    var note: String? {
        switch noteKind {
        case .scoutFailed: return UIStrings.text(.scoutFallbackFailed)
        case .scoutMissing: return UIStrings.text(.scoutFallbackMissing)
        case nil: return nil
        }
    }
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
    var tier: String? = nil
    var kind: String? = nil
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
    var icon: String? = nil
    var whisper: String? = nil
    var flags: [String] = []
    var quality: Int? = nil
    var qualityKind: String? = nil
    var sockets: Int = 0
    var extended: [String: Double] = [:]

    var mods: [String] { modLines.map(\.text) }
}

enum PriceMatchMode: String, Equatable {
    case quick
    case exact
    case loose

    var lowerPercent: Double {
        switch self {
        case .quick: return 15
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
    enum BasisKind: Equatable {
        case median
        case floor
        case fixture
    }

    var amount: Double
    var currency: String
    var sampleCount: Int = 0
    var fixture: Bool = false
    var basisKind: BasisKind = .median

    var basis: String {
        if fixture || basisKind == .fixture { return UIStrings.text(.fixtureMedian) }
        if basisKind == .floor { return UIStrings.text(.floorBasis) }
        return UIStrings.format(.medianBasis, sampleCount, PriceFormat.currencyName(currency))
    }
}

struct TradePriceResult: Equatable {
    var league: String
    var queryId: String
    var total: Int
    var listings: [TradeListing]
    var suggestion: PriceSuggestion?
    var note: String?
    var tradeURL: URL?
    var resultIds: [String] = []
    var loadedCount: Int = 0
    var loadMoreError: String? = nil

    var remainingCount: Int {
        max(0, resultIds.count - loadedCount)
    }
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
    var effectiveValue: Double? = nil

    init(
        id: String,
        rowId: String? = nil,
        title: String,
        searchMin: Double?,
        searchMax: Double?,
        enabled: Bool,
        detail: String,
        modifierIndex: Int?,
        statIndex: Int?,
        effectiveValue: Double? = nil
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
        self.effectiveValue = effectiveValue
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
        if let number = value as? Double { return SafeNumber.exactInt(number) }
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
            if let text = SafeNumber.integerText(value.rounded()) { return text }
            return String(format: "%.0f", value)
        }
        if value >= 10 { return String(format: "%.1f", value) }
        if value >= 1 { return String(format: "%.2f", value) }
        if value >= 0.01 { return String(format: "%.3f", value) }
        if value > 0 { return String(format: "%.4f", value) }
        if let text = SafeNumber.integerText(value) { return text }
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
