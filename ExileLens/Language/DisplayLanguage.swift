import Foundation

enum DisplayLanguage: String {
    case zhHant = "cmn-Hant"
    case english = "en"

    static let current: DisplayLanguage = .zhHant

    var parserLanguage: String { rawValue }
}

enum UIStrings {
    static func text(_ key: Key) -> String {
        switch DisplayLanguage.current {
        case .zhHant:
            return key.zhHant
        case .english:
            return key.english
        }
    }

    enum Key {
        case appName
        case rarity
        case itemLevel
        case requiredLevel
        case strength
        case dexterity
        case intelligence
        case quality
        case stack
        case price
        case level
        case account
        case noModifiers
        case listingMissingModifiers
        case closeListing
        case refresh
        case search
        case staleResult
        case login
        case openTrade
        case stay
        case quickHide
        case enableFilter
        case disableFilter
        case leftBetter
        case rightBetter
        case fixtureNote
        case unnamedListing
        case emptyTitle
        case emptyHint
        case recent
        case parseFailed
        case permissionNote
        case priceIdle
        case priceLoading
        case noListings
        case unpricedListings
        case matchQuick
        case matchExact
        case matchLoose
        case matchQuickTip
        case matchExactTip
        case matchLooseTip
        case tier
        case description
        case value
        case range
        case present
        case rarityNormal
        case rarityMagic
        case rarityRare
        case rarityUnique
        case rarityCurrency
        case rarityCard
        case rarityGem
        case rarityItem
        case kindImplicit
        case kindRune
        case kindCrafted
        case kindFractured
        case kindDesecrated
        case kindEnchant
        case kindPrefix
        case kindSuffix
        case kindModifier
        case markImplicit
        case markRune
        case exalted
        case divine
        case chaos
        case regal
        case annul
        case fixtureMedian
        case suggestedPrice
        case listingCount
        case noListingSummary
        case openHistory
        case invalidNumber
        case invertedRange
        case searchLocked
        case pasteLocked
        case searchNeedSelection
        case searchNeedStat
        case conditionsChanged
        case searching
        case searchFound
        case clearSelection
        case pasteItem
        case addStat
        case removeCondition
        case baseRestriction
        case searchHint
        case searchNoMatch
        case searchChoose
        case itemName
        case category
        case any
        case groupType
        case groupEquipment
        case groupRequirements
        case groupEndgame
        case groupMisc
        case groupTrade
        case groupStats
        case statGroup
        case noListingsShort
        case pastedItem
        case nameColumn
        case kindColumn
        case priceColumn
        case levelColumn
        case statPseudo
        case statExplicit
        case statSanctum
        case statSkill
        case searchWindowTitle
        case goTrade
        case statusFilter
        case calculatedResistance
        case totalResistance
        case statAllAttributes
        case statAttributeTotal
        case statSkillGem
        case statUniqueSkill
        case statLocal
        case statGlobal
        case statChest
        case statEquipment
        case statOtherSource
        case statGroupAnd
        case statGroupNot
        case statGroupCount
        case statGroupWeight
        case addStatGroup
        case groupThreshold
        case statWeight

        var zhHant: String {
            switch self {
            case .appName: return "ExileLens"
            case .rarity: return "稀有度"
            case .itemLevel: return "物品等級"
            case .requiredLevel: return "需求等級"
            case .strength: return "力量"
            case .dexterity: return "敏捷"
            case .intelligence: return "智慧"
            case .quality: return "品質"
            case .stack: return "堆疊"
            case .price: return "價格"
            case .level: return "等級"
            case .account: return "帳戶"
            case .noModifiers: return "沒有詞綴。"
            case .listingMissingModifiers: return "這筆掛單沒有詞綴文字。"
            case .closeListing: return "關閉掛單"
            case .refresh: return "重新搜尋"
            case .search: return "搜尋"
            case .staleResult: return "上次結果"
            case .login: return "登入交易市集"
            case .openTrade: return "開啟交易搜尋"
            case .stay: return "改為停留"
            case .quickHide: return "改為快速隱藏"
            case .enableFilter: return "點一下開啟這條篩選"
            case .disableFilter: return "點一下關閉這條篩選"
            case .leftBetter: return "左側數值較佳"
            case .rightBetter: return "右側數值較佳"
            case .fixtureNote: return "示範資料，不是即時掛單。"
            case .unnamedListing: return "未命名掛單"
            case .emptyTitle: return "尚未複製物品。"
            case .emptyHint: return "把游標移到物品上，再按複製快速鍵。"
            case .recent: return "最近"
            case .parseFailed: return "無法解析這件物品。"
            case .permissionNote: return "模擬複製需要輔助使用權限。可從選單列要求權限。"
            case .priceIdle: return "尚未查價。"
            case .priceLoading: return "正在查價…"
            case .noListings: return "沒有符合的掛單"
            case .unpricedListings: return "找到 %d 筆，沒有標價。"
            case .matchQuick: return "估價"
            case .matchExact: return "完全"
            case .matchLoose: return "寬鬆"
            case .matchQuickTip: return "估價搜尋，範圍放寬 10%"
            case .matchExactTip: return "完全匹配目前數值"
            case .matchLooseTip: return "寬鬆搜尋，範圍放寬 15%"
            case .tier: return "符"
            case .description: return "說明"
            case .value: return "數值"
            case .range: return "範圍"
            case .present: return "有"
            case .rarityNormal: return "普通"
            case .rarityMagic: return "魔法"
            case .rarityRare: return "稀有"
            case .rarityUnique: return "傳奇"
            case .rarityCurrency: return "通貨"
            case .rarityCard: return "命運卡"
            case .rarityGem: return "寶石"
            case .rarityItem: return "物品"
            case .kindImplicit: return "固定"
            case .kindRune: return "符文"
            case .kindCrafted: return "工藝"
            case .kindFractured: return "破裂"
            case .kindDesecrated: return "褻瀆"
            case .kindEnchant: return "附魔"
            case .kindPrefix: return "前綴"
            case .kindSuffix: return "後綴"
            case .kindModifier: return "詞綴"
            case .markImplicit: return "固"
            case .markRune: return "符"
            case .exalted: return "崇高石"
            case .divine: return "神聖石"
            case .chaos: return "混沌石"
            case .regal: return "富豪石"
            case .annul: return "無效石"
            case .fixtureMedian: return "示範資料的中位價，不是即時行情。"
            case .suggestedPrice: return "建議 %@ %@"
            case .listingCount: return "%d 筆掛單"
            case .noListingSummary: return "沒有掛單"
            case .openHistory: return "開啟 %@"
            case .invalidNumber: return "數字無效"
            case .invertedRange: return "最小值大於最大值"
            case .searchLocked: return "已鎖定 %@。要更換請先清除。"
            case .pasteLocked: return "已鎖定。要更換請先清除。"
            case .searchNeedSelection: return "請先選擇物品，或清空名稱後只設條件。"
            case .searchNeedStat: return "請先選擇詞綴。"
            case .conditionsChanged: return "條件已改。按下搜尋後才會重新查詢。"
            case .searching: return "正在搜尋…"
            case .searchFound: return "找到 %d 筆，顯示 %d 筆。"
            case .clearSelection: return "清除已選物品"
            case .pasteItem: return "貼上物品文字"
            case .addStat: return "加入詞綴條件"
            case .removeCondition: return "移除條件"
            case .baseRestriction: return "基底 %@"
            case .searchHint: return "輸入名稱，從建議清單選擇後再搜尋。"
            case .searchNoMatch: return "沒有符合的物品名稱。"
            case .searchChoose: return "從建議清單選擇一件物品。"
            case .itemName: return "物品名稱"
            case .category: return "品類"
            case .any: return "不限"
            case .groupType: return "類型"
            case .groupEquipment: return "裝備"
            case .groupRequirements: return "需求"
            case .groupEndgame: return "終局"
            case .groupMisc: return "其它"
            case .groupTrade: return "交易"
            case .groupStats: return "詞綴"
            case .statGroup: return "詞綴種類"
            case .noListingsShort: return "沒有符合的掛單。"
            case .pastedItem: return "已貼上 %@。"
            case .nameColumn: return "名稱"
            case .kindColumn: return "種類"
            case .priceColumn: return "價格"
            case .levelColumn: return "等級"
            case .statPseudo: return "偽"
            case .statExplicit: return "隨機"
            case .statSanctum: return "聖域"
            case .statSkill: return "技能"
            case .searchWindowTitle: return "搜尋物品"
            case .goTrade: return "前往"
            case .statusFilter: return "狀態"
            case .calculatedResistance: return "計算總抗性"
            case .totalResistance: return "總抗性"
            case .statAllAttributes: return "全部"
            case .statAttributeTotal: return "合計"
            case .statSkillGem: return "技能寶石"
            case .statUniqueSkill: return "傳奇"
            case .statLocal: return "局部"
            case .statGlobal: return "全域"
            case .statChest: return "胸甲"
            case .statEquipment: return "裝備"
            case .statOtherSource: return "其他來源"
            case .statGroupAnd: return "全部符合"
            case .statGroupNot: return "排除"
            case .statGroupCount: return "計數"
            case .statGroupWeight: return "加權"
            case .addStatGroup: return "新增詞綴群組"
            case .groupThreshold: return "門檻"
            case .statWeight: return "權重"
            }
        }

        var english: String {
            switch self {
            case .appName: return "ExileLens"
            case .rarity: return "Rarity"
            case .itemLevel: return "Item Level"
            case .requiredLevel: return "Required Level"
            case .strength: return "Strength"
            case .dexterity: return "Dexterity"
            case .intelligence: return "Intelligence"
            case .quality: return "Quality"
            case .stack: return "Stack"
            case .price: return "Price"
            case .level: return "Level"
            case .account: return "Account"
            case .noModifiers: return "No modifiers."
            case .listingMissingModifiers: return "This listing has no modifier text."
            case .closeListing: return "Close listing"
            case .refresh: return "Search again"
            case .search: return "Search"
            case .staleResult: return "Previous result"
            case .login: return "Log in to trade"
            case .openTrade: return "Open trade search"
            case .stay: return "Keep the panel open"
            case .quickHide: return "Hide when the pointer leaves"
            case .enableFilter: return "Click to include this filter"
            case .disableFilter: return "Click to exclude this filter"
            case .leftBetter: return "Left value is better"
            case .rightBetter: return "Right value is better"
            case .fixtureNote: return "Fixture data, not a live listing."
            case .unnamedListing: return "Unnamed listing"
            case .emptyTitle: return "No item copied yet."
            case .emptyHint: return "Point at an item, then press the copy hotkey."
            case .recent: return "Recent"
            case .parseFailed: return "This item could not be parsed."
            case .permissionNote: return "Simulated copy needs Accessibility permission. Request it from the menu bar."
            case .priceIdle: return "No price check yet."
            case .priceLoading: return "Checking price…"
            case .noListings: return "No matching listings"
            case .unpricedListings: return "Found %d listings with no price."
            case .matchQuick: return "Estimate"
            case .matchExact: return "Exact"
            case .matchLoose: return "Loose"
            case .matchQuickTip: return "Estimate search, range widened by 10%"
            case .matchExactTip: return "Match the current values exactly"
            case .matchLooseTip: return "Loose search, range widened by 15%"
            case .tier: return "Tier"
            case .description: return "Description"
            case .value: return "Value"
            case .range: return "Range"
            case .present: return "Yes"
            case .rarityNormal: return "Normal"
            case .rarityMagic: return "Magic"
            case .rarityRare: return "Rare"
            case .rarityUnique: return "Unique"
            case .rarityCurrency: return "Currency"
            case .rarityCard: return "Divination Card"
            case .rarityGem: return "Gem"
            case .rarityItem: return "Item"
            case .kindImplicit: return "Implicit"
            case .kindRune: return "Rune"
            case .kindCrafted: return "Crafted"
            case .kindFractured: return "Fractured"
            case .kindDesecrated: return "Desecrated"
            case .kindEnchant: return "Enchant"
            case .kindPrefix: return "Prefix"
            case .kindSuffix: return "Suffix"
            case .kindModifier: return "Modifier"
            case .markImplicit: return "I"
            case .markRune: return "R"
            case .exalted: return "Exalted Orb"
            case .divine: return "Divine Orb"
            case .chaos: return "Chaos Orb"
            case .regal: return "Regal Orb"
            case .annul: return "Orb of Annulment"
            case .fixtureMedian: return "Fixture median, not a live price."
            case .suggestedPrice: return "Suggested %@ %@"
            case .listingCount: return "%d listings"
            case .noListingSummary: return "No listings"
            case .openHistory: return "Open %@"
            case .invalidNumber: return "Invalid number"
            case .invertedRange: return "Minimum is greater than maximum"
            case .searchLocked: return "Locked %@. Clear it before changing."
            case .pasteLocked: return "Selection is locked. Clear it before changing."
            case .searchNeedSelection: return "Choose an item, or clear the name and search by conditions."
            case .searchNeedStat: return "Choose a modifier first."
            case .conditionsChanged: return "Conditions changed. Press search to query again."
            case .searching: return "Searching…"
            case .searchFound: return "Found %d, showing %d."
            case .clearSelection: return "Clear selected item"
            case .pasteItem: return "Paste item text"
            case .addStat: return "Add modifier condition"
            case .removeCondition: return "Remove condition"
            case .baseRestriction: return "Base %@"
            case .searchHint: return "Type a name, choose a suggestion, then search."
            case .searchNoMatch: return "No matching item name."
            case .searchChoose: return "Choose an item from the suggestion list."
            case .itemName: return "Item name"
            case .category: return "Category"
            case .any: return "Any"
            case .groupType: return "Type"
            case .groupEquipment: return "Equipment"
            case .groupRequirements: return "Requirements"
            case .groupEndgame: return "Endgame"
            case .groupMisc: return "Misc"
            case .groupTrade: return "Trade"
            case .groupStats: return "Modifiers"
            case .statGroup: return "Modifier group"
            case .noListingsShort: return "No matching listings."
            case .pastedItem: return "Pasted %@."
            case .nameColumn: return "Name"
            case .kindColumn: return "Kind"
            case .priceColumn: return "Price"
            case .levelColumn: return "Level"
            case .statPseudo: return "Pseudo"
            case .statExplicit: return "Explicit"
            case .statSanctum: return "Sanctum"
            case .statSkill: return "Skill"
            case .searchWindowTitle: return "Search Items"
            case .goTrade: return "Open"
            case .statusFilter: return "Status"
            case .calculatedResistance: return "Calculated total resistance"
            case .totalResistance: return "Total resistance"
            case .statAllAttributes: return "All"
            case .statAttributeTotal: return "Total"
            case .statSkillGem: return "Skill gem"
            case .statUniqueSkill: return "Unique"
            case .statLocal: return "Local"
            case .statGlobal: return "Global"
            case .statChest: return "Body armour"
            case .statEquipment: return "Equipment"
            case .statOtherSource: return "Other source"
            case .statGroupAnd: return "And"
            case .statGroupNot: return "Not"
            case .statGroupCount: return "Count"
            case .statGroupWeight: return "Weight"
            case .addStatGroup: return "Add modifier group"
            case .groupThreshold: return "Threshold"
            case .statWeight: return "Weight"
            }
        }
    }

    static func format(_ key: Key, _ arguments: CVarArg...) -> String {
        String(format: text(key), arguments: arguments)
    }
}
