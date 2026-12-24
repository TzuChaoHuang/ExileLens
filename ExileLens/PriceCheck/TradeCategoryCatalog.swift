import Foundation

enum TradeCategoryCatalog {
    static let options: [(id: String, zh: String, en: String)] = [
        ("weapon", "武器", "Any Weapon"),
        ("weapon.onemelee", "任何單手近戰武器", "Any One-Handed Melee Weapon"),
        ("weapon.unarmed", "空手", "Unarmed"),
        ("weapon.claw", "爪", "Claw"),
        ("weapon.dagger", "匕首", "Dagger"),
        ("weapon.onesword", "單手劍", "One-Handed Sword"),
        ("weapon.oneaxe", "單手斧", "One-Handed Axe"),
        ("weapon.onemace", "單手錘", "One-Handed Mace"),
        ("weapon.spear", "長矛", "Spear"),
        ("weapon.flail", "鏈錘", "Flail"),
        ("weapon.twomelee", "任何雙手近戰武器", "Any Two-Handed Melee Weapon"),
        ("weapon.twosword", "雙手劍", "Two-Handed Sword"),
        ("weapon.twoaxe", "雙手斧", "Two-Handed Axe"),
        ("weapon.twomace", "雙手錘", "Two-Handed Mace"),
        ("weapon.warstaff", "細杖", "Quarterstaff"),
        ("weapon.talisman", "魔符", "Talisman"),
        ("weapon.ranged", "任何遠程武器", "Any Ranged Weapon"),
        ("weapon.bow", "弓", "Bow"),
        ("weapon.crossbow", "十字弓", "Crossbow"),
        ("weapon.caster", "任何施法武器", "Any Caster Weapon"),
        ("weapon.wand", "法杖", "Wand"),
        ("weapon.sceptre", "權杖", "Sceptre"),
        ("weapon.staff", "長杖", "Staff"),
        ("weapon.rod", "魚竿", "Fishing Rod"),
        ("weapon.trap", "陷阱", "Trap"),
        ("armour", "任意護甲", "Any Armour"),
        ("armour.helmet", "頭盔", "Helmet"),
        ("armour.chest", "胸甲", "Body Armour"),
        ("armour.gloves", "手套", "Gloves"),
        ("armour.boots", "鞋子", "Boots"),
        ("armour.quiver", "箭袋", "Quiver"),
        ("armour.shield", "任何盾牌", "Any Shield"),
        ("armour.towershield", "塔盾", "Tower Shield"),
        ("armour.targe", "圓盾", "Targe"),
        ("armour.crestshield", "紋章盾", "Crest Shield"),
        ("armour.focus", "法器", "Focus"),
        ("armour.buckler", "輕盾", "Buckler"),
        ("accessory", "配件", "Any Accessory"),
        ("accessory.amulet", "項鍊", "Amulet"),
        ("accessory.belt", "腰帶", "Belt"),
        ("accessory.ring", "戒指", "Ring"),
        ("gem", "任何寶石", "Any Gem"),
        ("gem.activegem", "技能寶石", "Skill Gem"),
        ("gem.supportgem", "輔助寶石", "Support Gem"),
        ("gem.metagem", "精髓寶石", "Meta Gem"),
        ("jewel", "任何珠寶", "Any Jewel"),
        ("flask", "任何藥劑", "Any Flask"),
        ("flask.life", "生命藥劑", "Life Flask"),
        ("flask.mana", "魔力藥劑", "Mana Flask"),
        ("flask.charm", "護符", "Charm"),
        ("map", "任何終局物品", "Any Endgame Item"),
        ("map.waystone", "換界石", "Waystone"),
        ("map.fragment", "地圖碎片", "Map Fragment"),
        ("map.logbook", "探險日誌", "Logbook"),
        ("map.breachstone", "裂痕石", "Breachstone"),
        ("map.barya", "巴雅", "Barya"),
        ("map.bosskey", "巔峰鑰匙", "Pinnacle Key"),
        ("map.ultimatum", "最後通牒鑰匙", "Ultimatum Key"),
        ("map.tablet", "碑牌", "Tablet"),
        ("card", "命運卡", "Divination Card"),
        ("sanctum.relic", "聖物", "Relic"),
        ("currency", "任何通貨", "Any Currency"),
        ("currency.omen", "預兆", "Omen"),
        ("currency.socketable", "任何鑲嵌物", "Any Augment"),
        ("currency.rune", "符文", "Rune"),
        ("currency.soulcore", "靈魂核心", "Soul Core"),
        ("currency.idol", "神像", "Idol"),
    ]

    private static var labelCache: [String: String] = [:]
    private static var cachedLanguage: String?

    static func label(_ id: String) -> String {
        precomputeLabels()
        if let cached = labelCache[id] { return cached }
        guard let option = options.first(where: { $0.id == id }) else { return id }
        return DisplayLanguage.current == .zhHant ? option.zh.trimmingCharacters(in: .whitespaces) : option.en
    }

    private static func precomputeLabels() {
        let language = DisplayLanguage.current.rawValue
        if cachedLanguage == language, !labelCache.isEmpty { return }
        cachedLanguage = language
        labelCache.removeAll()
        for option in options {
            labelCache[option.id] = DisplayLanguage.current == .zhHant ? option.zh.trimmingCharacters(in: .whitespaces) : option.en
        }
        for group in OfficialTradeData.filters(language: DisplayLanguage.current) where (group["id"] as? String) == "type_filters" {
            for filter in group["filters"] as? [[String: Any]] ?? [] where (filter["id"] as? String) == "category" {
                let official = (filter["option"] as? [String: Any])?["options"] as? [[String: Any]] ?? []
                for match in official {
                    guard let id = match["id"] as? String, let text = match["text"] as? String, !id.isEmpty else { continue }
                    labelCache[id] = text
                }
            }
        }
    }

    static func label(forItemCategory category: String?) -> String {
        guard let category else { return "" }
        let mapped: [String: String] = [
            "Amulet": "accessory.amulet",
            "Belt": "accessory.belt",
            "Ring": "accessory.ring",
            "Body Armour": "armour.chest",
            "Boots": "armour.boots",
            "Gloves": "armour.gloves",
            "Helmet": "armour.helmet",
            "Quiver": "armour.quiver",
            "Shield": "armour.shield",
            "Targe": "armour.targe",
            "CrestShield": "armour.crestshield",
            "Focus": "armour.focus",
            "Buckler": "armour.buckler",
            "Bow": "weapon.bow",
            "Claw": "weapon.claw",
            "Dagger": "weapon.dagger",
            "One Hand Axe": "weapon.oneaxe",
            "One Hand Mace": "weapon.onemace",
            "One Hand Sword": "weapon.onesword",
            "Sceptre": "weapon.sceptre",
            "Staff": "weapon.staff",
            "Two Hand Axe": "weapon.twoaxe",
            "Two Hand Mace": "weapon.twomace",
            "Two Hand Sword": "weapon.twosword",
            "Wand": "weapon.wand",
            "Warstaff": "weapon.warstaff",
            "Crossbow": "weapon.crossbow",
            "Spear": "weapon.spear",
            "Flail": "weapon.flail",
            "Talisman": "weapon.talisman",
            "TrapTool": "weapon.trap",
            "Jewel": "jewel",
            "Flask": "flask",
            "Charm": "flask.charm",
            "Currency": "currency",
            "Waystone": "map.waystone",
            "Map": "map",
            "Divination Card": "card",
        ]
        if let id = mapped[category] { return label(id) }
        return category
    }

    static func tradeId(forItemCategory category: String?) -> String? {
        guard let category else { return nil }
        let mapped: [String: String] = [
            "Amulet": "accessory.amulet",
            "Ring": "accessory.ring",
            "Belt": "accessory.belt",
            "Shield": "armour.shield",
            "Body Armour": "armour.chest",
            "One Hand Mace": "weapon.onemace",
        ]
        return mapped[category]
    }
}
