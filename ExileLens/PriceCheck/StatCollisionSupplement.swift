import Foundation

enum StatCollisionSupplement {
    static func distinction(for tradeId: String) -> String? {
        let option = tradeId.contains("|") ? tradeId.split(separator: "|").last.map(String.init) : nil
        let hash = tradeId.split(separator: ".").last.map(String.init) ?? tradeId
        let bareHash = hash.split(separator: "|").first.map(String.init) ?? hash
        guard let pair = (option.flatMap { labels[$0] }) ?? labels[bareHash] ?? labels[tradeId] else { return nil }
        return DisplayLanguage.current == .english ? pair.en : pair.zh
    }

    private static let labels: [String: (zh: String, en: String)] = [
        "1155": ("額外裂縫", "Additional Fissure"),
        "48006": ("攻擊範圍", "Attack Area"),
        "14343": ("傷害型異常狀態", "Damaging Ailments"),
        "9187": ("戰吼", "Warcry"),
        "54911": ("易燃幅度", "Flammability"),
        "12245": ("點燃速度", "Ignite Speed"),
        "64240": ("技能速度", "Skill Speed"),
        "37276": ("最大盛怒", "Maximum Rage"),
        "3188": ("身體護甲荊棘", "Body Armour Thorns"),
        "7395": ("格擋荊棘", "Block Thorns"),
        "17762": ("荊棘偷取生命", "Thorns Leech"),
        "10602": ("單手攻擊速度", "One Handed Attack Speed"),
        "40926": ("碎裂地面", "Jagged Ground"),
        "51394": ("緩速程度", "Slowing Potency"),
        "32543": ("移動技能懲罰", "Moving Skill Penalty"),
        "15606": ("榮耀", "Glory"),
        "14383": ("魔力偷取", "Mana Leech"),
        "45177": ("命中與敏捷", "Accuracy and Dexterity"),
        "19183": ("流血幅度", "Bleeding Magnitude"),
        "160": ("技能寶石", "Skill gem"),
        "161": ("另一技能", "Other skill"),
        "186": ("技能寶石", "Skill gem"),
        "199": ("另一技能", "Other skill"),
        "193": ("技能寶石", "Skill gem"),
        "201": ("另一技能", "Other skill"),
        "stat_239367161": ("增加暈眩累積", "Increased Stun Buildup"),
        "stat_791928121": ("造成暈眩累積", "Causes Stun Buildup"),
        "stat_2174054121": ("造成流血", "Inflict Bleeding"),
        "stat_1519615863": ("擊中時流血", "Bleeding on Hit"),
        "stat_2942704390": ("技能上限", "Skill Limit"),
        "stat_4290456298": ("風暴技能上限", "Storm Skill Limit"),
    ]
}
