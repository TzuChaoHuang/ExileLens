import Foundation

enum TradeStatSupplement {
    static func missingStats(language: String) -> [(StatLookup, [String], String?)] {
        let grants: [(ref: String, zh: String, en: String, tradeId: String)] = [
            (
                "Grants Skill: Level # Kinetic Overload",
                "賦予技能: 等級 # 動能過載",
                "Grants Skill: Level # Kinetic Overload",
                "skill.kinetic_overload"
            ),
            (
                "Grants Skill: Level # Stormhunt",
                "賦予技能: 等級 # 風暴狩獵",
                "Grants Skill: Level # Stormhunt",
                "skill.stormhunt"
            ),
        ]
        return grants.map { grant in
            let matcher = language == "en" ? grant.en : grant.zh
            let stat = StatRecord(
                ref: grant.ref,
                dp: false,
                better: 1,
                matchers: [StatMatcherRecord(string: matcher, advanced: nil, negate: false, value: nil)],
                tradeIds: ["skill": [grant.tradeId]],
                id: grant.tradeId
            )
            return (.stat(stat), [matcher], grant.ref)
        }
    }

    static func corrected(_ stat: StatRecord) -> StatRecord {
        guard stat.ref == "#% increased chance to Avoid Resolve Loss from Enemy Projectile Hits" else { return stat }
        var matchers = stat.matchers
        for index in matchers.indices {
            let text = matchers[index].string
            if text.contains("減少") {
                matchers[index].negate = true
            } else if text.contains("增加") {
                matchers[index].negate = false
            }
        }
        return StatRecord(ref: stat.ref, dp: stat.dp, better: stat.better, matchers: matchers, tradeIds: stat.tradeIds, id: stat.id, tradeOption: stat.tradeOption)
    }
}
