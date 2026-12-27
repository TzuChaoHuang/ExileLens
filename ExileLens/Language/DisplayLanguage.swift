import Foundation

enum DisplayLanguage: String, CaseIterable {
    case zhHant = "cmn-Hant"
    case english = "en"

    static let didChangeNotification = Notification.Name("ExileLensDisplayLanguageDidChange")
    static var previewOverride: DisplayLanguage?

    static var current: DisplayLanguage {
        previewOverride ?? AppSettings.shared.interfaceLanguage ?? .zhHant
    }

    static var hasChosenLanguage: Bool {
        AppSettings.shared.interfaceLanguage != nil
    }

    var parserLanguage: String { rawValue }

    var menuTitle: String {
        switch self {
        case .zhHant: return "繁體中文"
        case .english: return "English"
        }
    }

    static func choose(_ language: DisplayLanguage) {
        previewOverride = nil
        AppSettings.shared.interfaceLanguage = language
        NotificationCenter.default.post(name: didChangeNotification, object: language)
    }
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

    static func relocalized(_ text: String) -> String {
        for key in Key.allCases where key.zhHant == text || key.english == text {
            return Self.text(key)
        }
        return text
    }

    enum Key: CaseIterable {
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
        case floorBasis
        case listingCount
        case groupHighlySimilar
        case groupSimilar
        case loadMoreResults
        case whisperListing
        case whisperCopied
        case listedAgeSeconds
        case listedAgeMinutes
        case listedAgeHours
        case listedAgeDays
        case flagCorrupted
        case flagDesecrated
        case flagFractured
        case flagMirrored
        case flagSanctified
        case flagSplit
        case flagUnmodifiable
        case flagUnidentified
        case flagTwiceCorrupted
        case flagFoil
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
        case pseudoTotalResistanceTitle
        case pseudoChaosResistanceTitle
        case foldedResistanceLines
        case foldedResistanceLine
        case foldResistancesShow
        case foldResistancesHide
        case statAllAttributes
        case statAttributeTotal
        case statSkillGem
        case statUniqueSkill
        case statLocal
        case statGlobal
        case statChest
        case statEquipment
        case statOtherSource
        case statMinion
        case statMap
        case statSpell
        case statAttack
        case statStaff
        case statWand
        case statFocus
        case statGloves
        case statFlask
        case statCharm
        case statJewel
        case statGranted
        case statInnate
        case statMilliseconds
        case statSeconds
        case statPowerfulBoss
        case statAdditional
        case statTriggered
        case statReservation
        case statLightning
        case statCold
        case statOtherSkill
        case statGroupAnd
        case statGroupNot
        case statGroupCount
        case statGroupWeight
        case addStatGroup
        case groupThreshold
        case statWeight
        case settingsTitle
        case settingsHeading
        case interfaceLanguage
        case permissionGranted
        case permissionMissing
        case overlayOpacity
        case clickThroughSetting
        case showOverlayOnLaunch
        case gameCopyShortcut
        case requestAccessibility
        case openSystemSettings
        case recheckPermission
        case changeHotkey
        case resetHotkeys
        case settingsHint
        case hotkeyRecording
        case hotkeyNeedModifier
        case hotkeyConflict
        case menuShowOverlay
        case menuHideOverlay
        case menuSearchItems
        case menuSettings
        case menuCopyItem
        case menuNetworkCheck
        case menuParseClipboard
        case menuTradeLogin
        case menuRequestPermission
        case menuOpenAccessibility
        case menuQuit
        case menuAbout
        case menuCheckForUpdates
        case menuQuitApp
        case menuEdit
        case menuCut
        case menuCopy
        case menuPaste
        case menuSelectAll
        case clickThroughOn
        case clickThroughOff
        case clickThroughMenu
        case copySimulating
        case copyNoNewText
        case clipboardNoParse
        case overlayHotkeyHint
        case highTier
        case highTierTip
        case stackApprox
        case divineApprox
        case copyHintDefault
        case hotkeyToggle
        case hotkeyCopy
        case hotkeyHide
        case hotkeyClickThrough
        case hotkeySearch
        case priceCheckFailed
        case exaltedUnitTitle
        case exaltedUnitDetail
        case tradeNoQueryId
        case tradeNoQueryDetail
        case rateLimitedTitle
        case rateLimitedDetail
        case tradeLoginRequiredTitle
        case tradeLoginRequiredDetail
        case tradeSearchFailed
        case noErrorDetail
        case httpStatusDetail
        case reloadTime
        case medianBasis
        case damageSearchNote
        case waystoneSearchNote
        case resistanceDetail
        case excludedHighTier
        case excludedRune
        case excludedSkill
        case searchScope
        case pseudoTotalResistanceDetail
        case chaosResistancePresent
        case pseudoDetail
        case itemLevelExactDetail
        case itemLevelDefaultDetail
        case qualityFloorDetail
        case qualityDefaultDetail
        case armourValue
        case evasionValue
        case energyShieldValue
        case equipmentValueDetail
        case networkWindowTitle
        case networkIdle
        case networkStart
        case networkIntro
        case networkRunning
        case networkRunningDetail
        case networkDone
        case networkSummaryTitle
        case networkLeague
        case loginWindowTitle
        case loginHint
        case loginSync
        case loginNone
        case loginWaiting
        case loginSynced
        case loginPrompt
        case loginCookies
        case tradeConnectionTitle
        case parseError
        case unknownItem
        case kindGem
        case kindBase
        case legacySuffix
        case hotkeyDuplicate
        case hotkeyTaken
        case hotkeyRegisterFailed
        case hotkeyHandlerFailed
        case accessibilityDenied
        case eventCreationFailed
        case copyInProgress
        case copyTimeout
        case leagueReadFailed
        case leagueMissing
        case scoutCatalogFailed
        case scoutPriceFailed
        case scoutNoPrice
        case scoutFallbackFailed
        case scoutFallbackMissing
        case exchangeSummaryFailed
        case webViewNoResponse
        case trade2NoResponse
        case scoutNoResponse
        case exchangeNoResponse
        case exchangeNoSummary
        case invalidURL
        case checkSuccess
        case checkIncomplete
        case checkLog
        case damagePerSecond
        case listSeparator
        case parserDataMissing
        case bundledDataMissingRoot
        case bundledDataMissingFile
        case bundledDataInvalidJSON
        case bundledDataMissingIndex
        case bundledDataMissingRecord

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
            case .matchQuickTip: return "估價搜尋，範圍放寬 15%"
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
            case .floorBasis: return "依可比對掛單估算的底價，不是全市場最低價。"
            case .listingCount: return "%d 筆掛單"
            case .groupHighlySimilar: return "高度相似"
            case .groupSimilar: return "相似"
            case .loadMoreResults: return "載入更多掛單（剩餘 %d）"
            case .whisperListing: return "複製密語"
            case .whisperCopied: return "已複製密語，可貼到遊戲聊天聯絡賣家。"
            case .listedAgeSeconds: return "%d秒前"
            case .listedAgeMinutes: return "%d分前"
            case .listedAgeHours: return "%d小時前"
            case .listedAgeDays: return "%d天前"
            case .flagCorrupted: return "已汙染"
            case .flagDesecrated: return "褻瀆"
            case .flagFractured: return "破裂"
            case .flagMirrored: return "已複製"
            case .flagSanctified: return "已聖化"
            case .flagSplit: return "已分裂"
            case .flagUnmodifiable: return "無法變更"
            case .flagUnidentified: return "未鑑定"
            case .flagTwiceCorrupted: return "雙重汙染"
            case .flagFoil: return "貼模"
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
            case .pseudoTotalResistanceTitle: return "+%@%% 總抗性"
            case .pseudoChaosResistanceTitle: return "+#% 混沌抗性"
            case .foldedResistanceLines: return "· %d 條已摺疊"
            case .foldedResistanceLine: return "· %d 條已摺疊"
            case .foldResistancesShow: return "展開這條合計所取代的抗性詞綴，每一條都可以重新打開"
            case .foldResistancesHide: return "收合這條合計所取代的抗性詞綴"
            case .statAllAttributes: return "全部"
            case .statAttributeTotal: return "合計"
            case .statSkillGem: return "技能寶石"
            case .statUniqueSkill: return "傳奇"
            case .statLocal: return "局部"
            case .statGlobal: return "全域"
            case .statChest: return "胸甲"
            case .statEquipment: return "裝備"
            case .statOtherSource: return "其他來源"
            case .statMinion: return "召喚物"
            case .statMap: return "地圖"
            case .statSpell: return "法術"
            case .statAttack: return "攻擊"
            case .statStaff: return "長杖"
            case .statWand: return "法杖"
            case .statFocus: return "法器"
            case .statGloves: return "手套"
            case .statFlask: return "藥劑"
            case .statCharm: return "護符"
            case .statJewel: return "珠寶"
            case .statGranted: return "賦予"
            case .statInnate: return "固有"
            case .statMilliseconds: return "毫秒"
            case .statSeconds: return "秒"
            case .statPowerfulBoss: return "強力頭目"
            case .statAdditional: return "額外"
            case .statTriggered: return "觸發"
            case .statReservation: return "保留"
            case .statLightning: return "閃電"
            case .statCold: return "冰冷"
            case .statOtherSkill: return "另一技能"
            case .statGroupAnd: return "全部符合"
            case .statGroupNot: return "排除"
            case .statGroupCount: return "計數"
            case .statGroupWeight: return "加權"
            case .addStatGroup: return "新增詞綴群組"
            case .groupThreshold: return "門檻"
            case .statWeight: return "權重"
            case .settingsTitle: return "ExileLens 設定"
            case .settingsHeading: return "設定"
            case .interfaceLanguage: return "介面語言"
            case .permissionGranted: return "輔助使用：已授權"
            case .permissionMissing: return "輔助使用：尚未授權。請按下方按鈕授權，必要時重新開啟 App。"
            case .overlayOpacity: return "覆蓋視窗透明度"
            case .clickThroughSetting: return "滑鼠穿透（開啟後可用快速鍵或選單列關閉）"
            case .showOverlayOnLaunch: return "啟動時顯示覆蓋視窗"
            case .gameCopyShortcut: return "遊戲複製鍵"
            case .requestAccessibility: return "要求輔助使用權限"
            case .openSystemSettings: return "打開系統設定"
            case .recheckPermission: return "重新檢查權限"
            case .changeHotkey: return "更改"
            case .resetHotkeys: return "還原預設快速鍵"
            case .settingsHint: return "按「更改」後再按下新的組合鍵。Esc 取消錄製。若快速鍵被占用或互相重複，這裡會顯示衝突。設定會在結束 App 後保留。"
            case .hotkeyRecording: return "請按下新快速鍵…"
            case .hotkeyNeedModifier: return "請使用修飾鍵組合，或單獨的 F1–F12。"
            case .hotkeyConflict: return "這個快速鍵已用於「%@」。"
            case .menuShowOverlay: return "顯示覆蓋視窗"
            case .menuHideOverlay: return "隱藏覆蓋視窗"
            case .menuSearchItems: return "搜尋物品…"
            case .menuSettings: return "設定…"
            case .menuCopyItem: return "測試複製物品"
            case .menuNetworkCheck: return "資料與網路檢查…"
            case .menuParseClipboard: return "解析剪貼簿物品"
            case .menuTradeLogin: return "登入交易市集…"
            case .menuRequestPermission: return "要求輔助使用權限"
            case .menuOpenAccessibility: return "打開輔助使用設定"
            case .menuQuit: return "結束"
            case .menuAbout: return "關於 ExileLens"
            case .menuCheckForUpdates: return "檢查更新…"
            case .menuQuitApp: return "結束 ExileLens"
            case .menuEdit: return "編輯"
            case .menuCut: return "剪下"
            case .menuCopy: return "拷貝"
            case .menuPaste: return "貼上"
            case .menuSelectAll: return "全選"
            case .clickThroughOn: return "開"
            case .clickThroughOff: return "關"
            case .clickThroughMenu: return "切換滑鼠穿透（目前：%@，%@）"
            case .copySimulating: return "正在模擬 %@…"
            case .copyNoNewText: return "沒有複製到新的物品文字。"
            case .clipboardNoParse: return "剪貼簿沒有可顯示的解析結果。"
            case .overlayHotkeyHint: return "%@ 複製物品。%@ 顯示或隱藏。%@ 切換穿透。Esc 關閉。"
            case .highTier: return "高階"
            case .highTierTip: return "只搜尋階層 1 至 2 的詞綴"
            case .stackApprox: return "%d 個約 %@ %@"
            case .divineApprox: return "約 %@ %@"
            case .copyHintDefault: return "複製快速鍵會送出 Ctrl+C。Esc 關閉。"
            case .hotkeyToggle: return "顯示 / 隱藏覆蓋視窗"
            case .hotkeyCopy: return "模擬複製物品"
            case .hotkeyHide: return "Esc 關閉覆蓋視窗"
            case .hotkeyClickThrough: return "切換滑鼠穿透"
            case .hotkeySearch: return "開啟搜尋物品"
            case .priceCheckFailed: return "查價失敗"
            case .exaltedUnitTitle: return "崇高石是計價單位"
            case .exaltedUnitDetail: return "交易所價格以崇高石計，這件物品不另外報一個兌換價。"
            case .tradeNoQueryId: return "交易搜尋沒有結果編號"
            case .tradeNoQueryDetail: return "伺服器回應無法用來讀取掛單。"
            case .rateLimitedTitle: return "交易市集限制了查詢頻率"
            case .rateLimitedDetail: return "請稍後再查。這次沒有取得價格。"
            case .tradeLoginRequiredTitle: return "交易搜尋需要登入或被拒絕"
            case .tradeLoginRequiredDetail: return "HTTP %d。%@ 可從選單列登入 Path of Exile 後再查。"
            case .tradeSearchFailed: return "交易搜尋失敗"
            case .noErrorDetail: return "沒有錯誤說明。"
            case .httpStatusDetail: return "HTTP %d。%@"
            case .reloadTime: return "裝填時間"
            case .medianBasis: return "已讀取的 %d 筆%@掛單中位數。這不是全市場最低價。"
            case .damageSearchNote: return "附加傷害目前以「至少有一條」搜尋。加權總和需要交易市集登入。"
            case .waystoneSearchNote: return "換界石用品類、階級與換界石屬性搜尋。"
            case .resistanceDetail: return "抗性"
            case .excludedHighTier: return "未納入高階預設"
            case .excludedRune: return "符文預設不搜尋"
            case .excludedSkill: return "技能詞綴預設不搜尋"
            case .searchScope: return "搜尋範圍"
            case .pseudoTotalResistanceDetail: return "偽屬性總抗性"
            case .chaosResistancePresent: return "混沌抗性需存在"
            case .pseudoDetail: return "偽屬性"
            case .itemLevelExactDetail: return "完全匹配物品等級"
            case .itemLevelDefaultDetail: return "預設物品等級下限為這件物品的等級"
            case .qualityFloorDetail: return "品質下限"
            case .qualityDefaultDetail: return "品質大於 0 時，預設以該品質為下限"
            case .armourValue: return "護甲值"
            case .evasionValue: return "閃避值"
            case .energyShieldValue: return "能量護盾"
            case .equipmentValueDetail: return "裝備數值"
            case .networkWindowTitle: return "資料與網路檢查"
            case .networkIdle: return "尚未檢查。"
            case .networkStart: return "開始檢查"
            case .networkIntro: return "會讀取內建資料，並呼叫聯盟、匯率與交易搜尋。未登入時，trade2 目前會回 Forbidden。登入後若仍被網站防護擋住，會改用內建瀏覽器再試一次。"
            case .networkRunning: return "檢查中…"
            case .networkRunningDetail: return "正在讀取資料並呼叫接口…"
            case .networkDone: return "檢查完成"
            case .networkSummaryTitle: return "階段 2 檢查結果"
            case .networkLeague: return "聯盟：%@"
            case .loginWindowTitle: return "登入 Path of Exile"
            case .loginHint: return "請在下方登入 Path of Exile。登入後按「同步登入狀態」。POESESSID 在未登入的登入頁也可能出現。"
            case .loginSync: return "同步登入狀態"
            case .loginNone: return "無"
            case .loginWaiting: return "登入頁已打開，尚未完成登入。POESESSID 在登入前也可能存在。目前 cookie：%@"
            case .loginSynced: return "頁面已離開登入表單，並同步了工作階段 cookie。請再跑一次資料與網路檢查。目前 cookie：%@"
            case .loginPrompt: return "請完成登入後按「同步登入狀態」。目前 cookie：%@"
            case .loginCookies: return "目前 cookie：%@"
            case .tradeConnectionTitle: return "交易市集連線"
            case .parseError: return "無法解析這件物品。"
            case .unknownItem: return "無法辨識這件物品。"
            case .kindGem: return "技能"
            case .kindBase: return "基底"
            case .legacySuffix: return "舊版"
            case .hotkeyDuplicate: return "「%@」和「%@」用了同一個快速鍵 %@。"
            case .hotkeyTaken: return "快速鍵 %@ 已被其他程式占用，無法綁定「%@」。"
            case .hotkeyRegisterFailed: return "無法註冊「%@」的快速鍵 %@（%d）。"
            case .hotkeyHandlerFailed: return "無法安裝全域快速鍵處理常式 (%d)"
            case .accessibilityDenied: return "尚未取得輔助使用權限，無法送出模擬按鍵。"
            case .eventCreationFailed: return "無法建立 CGEvent 鍵盤事件。"
            case .copyInProgress: return "上一次複製還在進行。"
            case .copyTimeout: return "逾時：剪貼簿沒有出現新的複製內容。"
            case .leagueReadFailed: return "讀不到目前聯盟。"
            case .leagueMissing: return "poe2scout 沒有標出目前聯盟。"
            case .scoutCatalogFailed: return "讀不到 poe2scout 通貨分類。"
            case .scoutPriceFailed: return "poe2scout 通貨價格讀取失敗。"
            case .scoutNoPrice: return "poe2scout 沒有通貨價格。"
            case .scoutFallbackFailed: return "poe2scout 讀取失敗，改用通貨交易所最近成交。"
            case .scoutFallbackMissing: return "poe2scout 沒有這項，改用通貨交易所最近成交。"
            case .exchangeSummaryFailed: return "通貨交易所摘要讀取失敗。"
            case .webViewNoResponse: return "WKWebView 沒有回傳可讀的交易回應。"
            case .trade2NoResponse: return "trade2 沒有回傳 HTTP 回應。"
            case .scoutNoResponse: return "poe2scout 沒有回傳 HTTP 回應。"
            case .exchangeNoResponse: return "通貨交易所摘要沒有回傳 HTTP 回應。"
            case .exchangeNoSummary: return "沒有取得通貨交易所摘要。"
            case .invalidURL: return "網址無效：%@"
            case .checkSuccess: return "成功"
            case .checkIncomplete: return "未完成"
            case .checkLog: return "完整紀錄：%@"
            case .damagePerSecond: return "每秒造成傷害"
            case .listSeparator: return "、"
            case .parserDataMissing: return "解析資料缺少 %@。"
            case .bundledDataMissingRoot: return "找不到 App 內的 UpstreamData。"
            case .bundledDataMissingFile: return "缺少資料檔 %@。"
            case .bundledDataInvalidJSON: return "資料檔 %@ 不是有效 JSON。"
            case .bundledDataMissingIndex: return "索引裡沒有 %@。"
            case .bundledDataMissingRecord: return "讀不到資料列：%@。"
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
            case .matchQuickTip: return "Estimate search, range widened by 15%"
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
            case .floorBasis: return "Floor estimated from comparable listings. This is not the lowest market price."
            case .listingCount: return "%d listings"
            case .groupHighlySimilar: return "Highly similar"
            case .groupSimilar: return "Similar"
            case .loadMoreResults: return "Load more results (%d left)"
            case .whisperListing: return "Copy whisper"
            case .whisperCopied: return "Whisper copied. Paste it in game chat to contact the seller."
            case .listedAgeSeconds: return "%ds ago"
            case .listedAgeMinutes: return "%dm ago"
            case .listedAgeHours: return "%dh ago"
            case .listedAgeDays: return "%dd ago"
            case .flagCorrupted: return "Corrupted"
            case .flagDesecrated: return "Desecrated"
            case .flagFractured: return "Fractured"
            case .flagMirrored: return "Mirrored"
            case .flagSanctified: return "Sanctified"
            case .flagSplit: return "Split"
            case .flagUnmodifiable: return "Unmodifiable"
            case .flagUnidentified: return "Unidentified"
            case .flagTwiceCorrupted: return "Twice Corrupted"
            case .flagFoil: return "Foil"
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
            case .pseudoTotalResistanceTitle: return "+%@%% total Resistance"
            case .pseudoChaosResistanceTitle: return "+#% to Chaos Resistance"
            case .foldedResistanceLines: return "· %d folded lines"
            case .foldedResistanceLine: return "· %d folded line"
            case .foldResistancesShow: return "Show the lines this replaces (each can be turned back on)"
            case .foldResistancesHide: return "Hide the lines this replaces"
            case .statAllAttributes: return "All"
            case .statAttributeTotal: return "Total"
            case .statSkillGem: return "Skill gem"
            case .statUniqueSkill: return "Unique"
            case .statLocal: return "Local"
            case .statGlobal: return "Global"
            case .statChest: return "Body armour"
            case .statEquipment: return "Equipment"
            case .statOtherSource: return "Other source"
            case .statMinion: return "Minion"
            case .statMap: return "Map"
            case .statSpell: return "Spell"
            case .statAttack: return "Attack"
            case .statStaff: return "Staff"
            case .statWand: return "Wand"
            case .statFocus: return "Focus"
            case .statGloves: return "Gloves"
            case .statFlask: return "Flask"
            case .statCharm: return "Charm"
            case .statJewel: return "Jewel"
            case .statGranted: return "Granted"
            case .statInnate: return "Innate"
            case .statMilliseconds: return "Milliseconds"
            case .statSeconds: return "Seconds"
            case .statPowerfulBoss: return "Powerful bosses"
            case .statAdditional: return "Additional"
            case .statTriggered: return "Triggered"
            case .statReservation: return "Reservation"
            case .statLightning: return "Lightning"
            case .statCold: return "Cold"
            case .statOtherSkill: return "Other skill"
            case .statGroupAnd: return "And"
            case .statGroupNot: return "Not"
            case .statGroupCount: return "Count"
            case .statGroupWeight: return "Weight"
            case .addStatGroup: return "Add modifier group"
            case .groupThreshold: return "Threshold"
            case .statWeight: return "Weight"
            case .settingsTitle: return "ExileLens Settings"
            case .settingsHeading: return "Settings"
            case .interfaceLanguage: return "Interface language"
            case .permissionGranted: return "Accessibility: allowed"
            case .permissionMissing: return "Accessibility: not allowed. Use the button below, then reopen the app if needed."
            case .overlayOpacity: return "Overlay opacity"
            case .clickThroughSetting: return "Click-through (turn it off with the hotkey or menu bar)"
            case .showOverlayOnLaunch: return "Show the overlay at launch"
            case .gameCopyShortcut: return "Game copy shortcut"
            case .requestAccessibility: return "Request Accessibility"
            case .openSystemSettings: return "Open System Settings"
            case .recheckPermission: return "Check permission again"
            case .changeHotkey: return "Change"
            case .resetHotkeys: return "Restore default hotkeys"
            case .settingsHint: return "Press Change, then press the new shortcut. Esc cancels recording. Conflicts appear here if a shortcut is taken or repeated. Settings are kept after the app quits."
            case .hotkeyRecording: return "Press the new shortcut…"
            case .hotkeyNeedModifier: return "Use a modifier combination, or F1–F12 alone."
            case .hotkeyConflict: return "This shortcut is already used by “%@”."
            case .menuShowOverlay: return "Show overlay"
            case .menuHideOverlay: return "Hide overlay"
            case .menuSearchItems: return "Search items…"
            case .menuSettings: return "Settings…"
            case .menuCopyItem: return "Test item copy"
            case .menuNetworkCheck: return "Data and network check…"
            case .menuParseClipboard: return "Parse clipboard item"
            case .menuTradeLogin: return "Log in to trade…"
            case .menuRequestPermission: return "Request Accessibility"
            case .menuOpenAccessibility: return "Open Accessibility settings"
            case .menuQuit: return "Quit"
            case .menuAbout: return "About ExileLens"
            case .menuCheckForUpdates: return "Check for Updates…"
            case .menuQuitApp: return "Quit ExileLens"
            case .menuEdit: return "Edit"
            case .menuCut: return "Cut"
            case .menuCopy: return "Copy"
            case .menuPaste: return "Paste"
            case .menuSelectAll: return "Select All"
            case .clickThroughOn: return "On"
            case .clickThroughOff: return "Off"
            case .clickThroughMenu: return "Toggle click-through (now: %@, %@)"
            case .copySimulating: return "Simulating %@…"
            case .copyNoNewText: return "No new item text was copied."
            case .clipboardNoParse: return "The clipboard has no parse result to show."
            case .overlayHotkeyHint: return "%@ copies the item. %@ shows or hides the overlay. %@ toggles click-through. Esc closes it."
            case .highTier: return "High tier"
            case .highTierTip: return "Search only tier 1 to 2 modifiers"
            case .stackApprox: return "%d items about %@ %@"
            case .divineApprox: return "About %@ %@"
            case .copyHintDefault: return "The copy hotkey sends Ctrl+C. Esc closes the overlay."
            case .hotkeyToggle: return "Show / hide overlay"
            case .hotkeyCopy: return "Simulate item copy"
            case .hotkeyHide: return "Esc closes the overlay"
            case .hotkeyClickThrough: return "Toggle click-through"
            case .hotkeySearch: return "Open item search"
            case .priceCheckFailed: return "Price check failed"
            case .exaltedUnitTitle: return "Exalted Orb is the price unit"
            case .exaltedUnitDetail: return "Trade prices are counted in Exalted Orbs. This item does not get a separate exchange price."
            case .tradeNoQueryId: return "Trade search returned no result id"
            case .tradeNoQueryDetail: return "The server response could not be used to read listings."
            case .rateLimitedTitle: return "The trade site limited the search rate"
            case .rateLimitedDetail: return "Try again later. No price was read this time."
            case .tradeLoginRequiredTitle: return "Trade search needs login or was refused"
            case .tradeLoginRequiredDetail: return "HTTP %d. %@ Log in to Path of Exile from the menu bar, then search again."
            case .tradeSearchFailed: return "Trade search failed"
            case .noErrorDetail: return "No error detail."
            case .httpStatusDetail: return "HTTP %d. %@"
            case .reloadTime: return "Reload Time"
            case .medianBasis: return "Median of %d loaded %@ listings. This is not the lowest market price."
            case .damageSearchNote: return "Added damage is searched as “at least one line”. A weighted total needs a trade login."
            case .waystoneSearchNote: return "Waystones are searched by category, tier, and waystone properties."
            case .resistanceDetail: return "Resistance"
            case .excludedHighTier: return "Not included in the high-tier default"
            case .excludedRune: return "Runes are not searched by default"
            case .excludedSkill: return "Skill modifiers are not searched by default"
            case .searchScope: return "Search scope"
            case .pseudoTotalResistanceDetail: return "Pseudo total resistance"
            case .chaosResistancePresent: return "Chaos resistance must be present"
            case .pseudoDetail: return "Pseudo"
            case .itemLevelExactDetail: return "Match item level exactly"
            case .itemLevelDefaultDetail: return "The default item-level minimum is this item's level"
            case .qualityFloorDetail: return "Quality minimum"
            case .qualityDefaultDetail: return "Quality above 0 sets a minimum by default"
            case .armourValue: return "Armour"
            case .evasionValue: return "Evasion"
            case .energyShieldValue: return "Energy Shield"
            case .equipmentValueDetail: return "Equipment value"
            case .networkWindowTitle: return "Data and network check"
            case .networkIdle: return "Not checked yet."
            case .networkStart: return "Start check"
            case .networkIntro: return "Reads bundled data and calls league, rate, and trade search. Without login, trade2 currently returns Forbidden. If site protection still blocks a logged-in session, the built-in browser tries again."
            case .networkRunning: return "Checking…"
            case .networkRunningDetail: return "Reading data and calling the services…"
            case .networkDone: return "Check finished"
            case .networkSummaryTitle: return "Phase 2 check result"
            case .networkLeague: return "League: %@"
            case .loginWindowTitle: return "Log in to Path of Exile"
            case .loginHint: return "Log in below, then press Sync login. POESESSID can also appear on the signed-out login page."
            case .loginSync: return "Sync login"
            case .loginNone: return "None"
            case .loginWaiting: return "The login page is open and login is not finished. POESESSID can exist before login. Current cookies: %@"
            case .loginSynced: return "The page left the login form and the session cookies were synced. Run the data and network check again. Current cookies: %@"
            case .loginPrompt: return "Finish login, then press Sync login. Current cookies: %@"
            case .loginCookies: return "Current cookies: %@"
            case .tradeConnectionTitle: return "Trade site connection"
            case .parseError: return "This item could not be parsed."
            case .unknownItem: return "This item could not be identified."
            case .kindGem: return "Gem"
            case .kindBase: return "Base"
            case .legacySuffix: return "Legacy"
            case .hotkeyDuplicate: return "“%@” and “%@” use the same shortcut %@."
            case .hotkeyTaken: return "Shortcut %@ is already used by another app, so “%@” could not be bound."
            case .hotkeyRegisterFailed: return "Could not register the “%@” shortcut %@ (%d)."
            case .hotkeyHandlerFailed: return "Could not install the global hotkey handler (%d)"
            case .accessibilityDenied: return "Accessibility permission is missing, so the copy keystroke cannot be sent."
            case .eventCreationFailed: return "Could not create the CGEvent keyboard event."
            case .copyInProgress: return "The previous copy is still running."
            case .copyTimeout: return "Timed out: the clipboard did not receive new copied text."
            case .leagueReadFailed: return "Could not read the current league."
            case .leagueMissing: return "poe2scout did not mark a current league."
            case .scoutCatalogFailed: return "Could not read poe2scout currency categories."
            case .scoutPriceFailed: return "poe2scout currency prices failed to load."
            case .scoutNoPrice: return "poe2scout has no currency prices."
            case .scoutFallbackFailed: return "poe2scout failed, so the latest currency-exchange trades were used."
            case .scoutFallbackMissing: return "poe2scout has no entry for this item, so the latest currency-exchange trades were used."
            case .exchangeSummaryFailed: return "The currency-exchange summary failed to load."
            case .webViewNoResponse: return "WKWebView did not return a readable trade response."
            case .trade2NoResponse: return "trade2 did not return an HTTP response."
            case .scoutNoResponse: return "poe2scout did not return an HTTP response."
            case .exchangeNoResponse: return "The currency-exchange summary did not return an HTTP response."
            case .exchangeNoSummary: return "No currency-exchange summary was returned."
            case .invalidURL: return "Invalid URL: %@"
            case .checkSuccess: return "OK"
            case .checkIncomplete: return "Incomplete"
            case .checkLog: return "Full log: %@"
            case .damagePerSecond: return "Damage per Second"
            case .listSeparator: return ", "
            case .parserDataMissing: return "Parser data is missing %@."
            case .bundledDataMissingRoot: return "UpstreamData is missing from the app."
            case .bundledDataMissingFile: return "Data file %@ is missing."
            case .bundledDataInvalidJSON: return "Data file %@ is not valid JSON."
            case .bundledDataMissingIndex: return "The index has no %@."
            case .bundledDataMissingRecord: return "Could not read data row: %@."
            }
        }
    }

    static func format(_ key: Key, _ arguments: CVarArg...) -> String {
        String(format: text(key), arguments: arguments)
    }

    static func parseMessage(_ key: String) -> String {
        switch key {
        case "item.parse_error": return text(.parseError)
        case "item.unknown": return text(.unknownItem)
        default: return key
        }
    }

    static func historySummary(_ stored: String) -> String {
        let titles: [Key] = [
            .tradeLoginRequiredTitle, .priceCheckFailed, .rateLimitedTitle, .tradeSearchFailed,
            .noListingSummary, .exaltedUnitTitle, .tradeNoQueryId
        ]
        for key in titles where stored == key.zhHant || stored == key.english {
            return text(key)
        }
        if stored.hasSuffix(" 筆掛單"), let count = Int(stored.dropLast(4)) {
            return format(.listingCount, count)
        }
        if stored.hasSuffix(" listings"), let count = Int(stored.dropLast(9)) {
            return format(.listingCount, count)
        }
        let currencies: [(Key, [String])] = [
            (.exalted, ["崇高石", "Exalted Orb"]),
            (.divine, ["神聖石", "Divine Orb"]),
            (.chaos, ["混沌石", "Chaos Orb"]),
            (.regal, ["富豪石", "Regal Orb"]),
            (.annul, ["無效石", "Orb of Annulment"])
        ]
        for (key, names) in currencies {
            for name in names where stored.hasSuffix(" \(name)") {
                let head = String(stored.dropLast(name.count + 1))
                if head.hasPrefix("建議 ") {
                    return format(.suggestedPrice, String(head.dropFirst(3)), text(key))
                }
                if head.hasPrefix("Suggested ") {
                    return format(.suggestedPrice, String(head.dropFirst(10)), text(key))
                }
                return "\(head) \(text(key))"
            }
        }
        return stored
    }
}
