import Foundation

enum PriceFixture {
    static func maceListings() -> TradePriceResult {
        let listings = TradeListingParser.parse(fetchPayload())
        return TradePriceResult(
            league: "Conquerors of Wraeclast",
            queryId: "fixture",
            total: listings.count,
            listings: listings,
            suggestion: suggestion(listings),
            note: "示範資料，不是即時掛單。",
            tradeURL: nil
        )
    }

    static func fetchPayload() -> [String: Any] {
        [
            "result": [
                objectListing(),
                stringListing(),
            ],
        ]
    }

    static func objectOnlyPayload() -> [String: Any] {
        ["result": [objectListing()]]
    }

    static func stringOnlyPayload() -> [String: Any] {
        ["result": [stringListing()]]
    }

    private static func objectListing() -> [String: Any] {
        [
            "id": "fixture-object",
            "item": [
                "name": "Amber Strike",
                "typeLine": "Strife Pick",
                "baseType": "Strife Pick",
                "rarity": "Rare",
                "ilvl": 81,
                "properties": [
                    ["name": "Physical Damage", "values": [["132-168", 1]]],
                    ["name": "Cold Damage", "values": [["48-60", 4]]],
                    ["name": "Critical Hit Chance", "values": [["7.00%", 0]]],
                    ["name": "Attacks per Second", "values": [["1.40", 0]]],
                ],
                "requirements": [
                    ["name": "Level", "values": [["78", 0]]],
                    ["name": "Str", "values": [["163", 0]]],
                ],
                "runeMods": [
                    ["description": "Gain 5% of Damage as Extra Damage of all Elements", "hash": "stat.rune.stat_731403740"],
                ],
                "implicitMods": [
                    ["description": "+8% to Critical Damage Bonus", "hash": "stat.implicit.stat_2694482655"],
                ],
                "explicitMods": [
                    ["description": "Adds 16 to 34 Physical Damage", "hash": "stat.explicit.stat_1940865751"],
                    ["description": "Adds 48 to 60 Cold Damage", "hash": "stat.explicit.stat_1037193709"],
                    ["description": "Gain 14% of Damage as Extra Physical Damage", "hash": "stat.crafted.stat_4019237939"],
                    ["description": "+3 to Level of all Melee Skills", "hash": "stat.explicit.stat_melee"],
                    ["description": "25% reduced Attribute Requirements", "hash": "stat.explicit.stat_3639275092"],
                    ["description": "Skills which create Fissures have a 20% chance to create an additional Fissure", "hash": "stat.desecrated.stat_2544540062"],
                ],
            ],
            "listing": [
                "indexed": "2026-12-22T10:00:00Z",
                "price": ["amount": 7, "currency": "exalted"],
                "account": ["name": "fixture-one"],
            ],
        ]
    }

    private static func stringListing() -> [String: Any] {
        [
            "id": "fixture-string",
            "item": [
                "name": "Gale Brand",
                "typeLine": "Strife Pick",
                "baseType": "Strife Pick",
                "rarity": "Rare",
                "ilvl": 82,
                "explicitMods": [
                    "Adds 20 to 40 Physical Damage",
                    "Adds 50 to 66 Cold Damage",
                    "+4 to Level of all Melee Skills",
                    "30% reduced Attribute Requirements",
                ],
            ],
            "listing": [
                "price": ["amount": 12, "currency": "exalted"],
                "account": ["name": "fixture-two"],
            ],
        ]
    }

    private static func suggestion(_ listings: [TradeListing]) -> PriceSuggestion? {
        let amounts = listings.compactMap(\.price?.amount).sorted()
        guard !amounts.isEmpty else { return nil }
        return PriceSuggestion(
            amount: amounts[amounts.count / 2],
            currency: "exalted",
            basis: "示範資料的中位價，不是即時行情。"
        )
    }
}
