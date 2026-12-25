import Foundation

enum PriceFixture {
    static func waystoneListings() -> TradePriceResult {
        let listings = TradeListingParser.parse(waystonePayload())
        return TradePriceResult(
            league: "Fixture",
            queryId: "fixture-waystone",
            total: listings.count,
            listings: listings,
            suggestion: suggestion(listings),
            note: UIStrings.text(.fixtureNote),
            tradeURL: nil
        )
    }

    static func waystonePayload() -> [String: Any] {
        [
            "result": [[
                "id": "fixture-waystone",
                "listing": [
                    "price": ["amount": 2, "currency": "divine"],
                    "account": ["name": "fixture"],
                ],
                "item": [
                    "name": "Haunted Determination",
                    "typeLine": "Waystone (Tier 15)",
                    "baseType": "Waystone (Tier 15)",
                    "rarity": "Rare",
                    "ilvl": 81,
                    "properties": [
                        ["name": "Monster Level", "values": [["79", 0]]],
                        ["name": "Revives Available", "values": [["0", 0]]],
                        ["name": "Pack Size", "values": [["+17%", 0]]],
                        ["name": "Monster Rarity", "values": [["+18%", 0]]],
                        ["name": "Monster Effectiveness", "values": [["+41%", 0]]],
                        ["name": "Waystone Drop Chance", "values": [["+85%", 0]]],
                    ],
                    "explicitMods": [
                        "Monsters have 18% chance to inflict Bleeding on Hit",
                    ],
                ],
            ]],
        ]
    }

    static func maceListings() -> TradePriceResult {
        let listings = TradeListingParser.parse(fetchPayload())
        return TradePriceResult(
            league: "Conquerors of Wraeclast",
            queryId: "fixture",
            total: listings.count,
            listings: listings,
            suggestion: suggestion(listings),
            note: UIStrings.text(.fixtureNote),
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

    static func extendedTierPayload() -> [String: Any] {
        ["result": [extendedTierListing()]]
    }

    static func uniqueTierPayload() -> [String: Any] {
        ["result": [uniqueTierListing()]]
    }

    static func untieredRollPayload() -> [String: Any] {
        ["result": [untieredRollListing()]]
    }

    static func reorderedHashPayload() -> [String: Any] {
        ["result": [reorderedHashListing()]]
    }

    static func unresolvedStringPayload() -> [String: Any] {
        ["result": [unresolvedStringListing()]]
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
                    ["name": "Critical Hit Chance", "values": [["7.00%", 0]]],
                    ["name": "Attacks per Second", "values": [["1.40", 0]]],
                    ["name": "Fire Damage", "values": [["10-20", 4]]],
                ],
                "requirements": [
                    ["name": "Level", "values": [["78", 0]]],
                    ["name": "Str", "values": [["163", 0]]],
                ],
                "runeMods": [
                    [
                        "description": "Gain 5% of Damage as Extra Damage of all Elements",
                        "hash": "stat.rune.stat_731403740",
                        "mods": [["name": "", "tier": ""]],
                    ],
                ],
                "implicitMods": [
                    [
                        "description": "+8% to Critical Damage Bonus",
                        "hash": "stat.implicit.stat_2694482655",
                        "mods": [["name": "", "tier": ""]],
                    ],
                ],
                "explicitMods": [
                    [
                        "description": "Adds 16 to 34 Physical Damage",
                        "hash": "stat.explicit.stat_1940865751",
                        "mods": [["name": "Heavy", "tier": "P3"]],
                    ],
                    [
                        "description": "Gain 14% of Damage as Extra Physical Damage",
                        "hash": "stat.crafted.stat_4019237939",
                        "mods": [["name": "Essences", "tier": "P1"]],
                    ],
                    [
                        "description": "+3 to Level of all Melee Skills",
                        "hash": "stat.explicit.stat_9187492",
                        "mods": [["name": "of the Duelist", "tier": "S1"]],
                    ],
                    [
                        "description": "25% reduced Attribute Requirements",
                        "hash": "stat.explicit.stat_3639275092",
                        "mods": [["name": "of the Worthy", "tier": "S2"]],
                    ],
                    [
                        "description": "+112 to Accuracy Rating",
                        "hash": "stat.explicit.stat_803737631",
                        "mods": [["name": "Focused", "tier": "P2"]],
                    ],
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

    private static func extendedTierListing() -> [String: Any] {
        [
            "id": "fixture-extended",
            "item": [
                "name": "Amber Strike",
                "typeLine": "Strife Pick",
                "baseType": "Strife Pick",
                "rarity": "Rare",
                "ilvl": 81,
                "runeMods": [
                    "Gain 5% of Damage as Extra Damage of all Elements",
                ],
                "implicitMods": [
                    "+8% to Critical Damage Bonus",
                ],
                "explicitMods": [
                    "Adds 16 to 34 Physical Damage",
                    "+3 to Level of all Melee Skills",
                    "+112 to Accuracy Rating",
                ],
                "extended": [
                    "mods": [
                        "explicit": [
                            ["name": "of the Duelist", "tier": "S1", "magnitudes": [["hash": "explicit.stat_9187492", "min": "3", "max": "3"]]],
                            ["name": "Heavy", "tier": "P3", "magnitudes": [["hash": "explicit.stat_1940865751", "min": "16", "max": "34"]]],
                            ["name": "Focused", "tier": "P2", "magnitudes": [["hash": "explicit.stat_803737631", "min": "112", "max": "112"]]],
                        ],
                        "implicit": [
                            ["name": "", "tier": "", "magnitudes": [["hash": "implicit.stat_2694482655", "min": "8", "max": "8"]]],
                        ],
                    ],
                    "hashes": [
                        "explicit": [
                            ["explicit.stat_1940865751", [1]],
                            ["explicit.stat_9187492", [0]],
                            ["explicit.stat_803737631", [2]],
                        ],
                        "implicit": [
                            ["implicit.stat_2694482655", [0]],
                        ],
                        "rune": [
                            ["rune.stat_731403740", NSNull()],
                        ],
                    ],
                ],
            ],
            "listing": [
                "price": ["amount": 7, "currency": "exalted"],
                "account": ["name": "fixture-extended"],
            ],
        ]
    }

    private static func reorderedHashListing() -> [String: Any] {
        var listing = extendedTierListing()
        var item = listing["item"] as? [String: Any] ?? [:]
        var extended = item["extended"] as? [String: Any] ?? [:]
        var hashes = extended["hashes"] as? [String: Any] ?? [:]
        hashes["explicit"] = [
            ["explicit.stat_9187492", [0]],
            ["explicit.stat_1940865751", [1]],
            ["explicit.stat_803737631", [2]],
        ]
        extended["hashes"] = hashes
        item["extended"] = extended
        listing["item"] = item
        listing["id"] = "fixture-reordered-hashes"
        return listing
    }

    private static func unresolvedStringListing() -> [String: Any] {
        [
            "id": "fixture-unresolved-string",
            "item": [
                "name": "Unknown Line",
                "typeLine": "Strife Pick",
                "baseType": "Strife Pick",
                "rarity": "Rare",
                "explicitMods": [
                    "Totally unknown listing line",
                ],
                "extended": [
                    "mods": [
                        "explicit": [
                            ["name": "Heavy", "tier": "P3", "magnitudes": [["hash": "explicit.stat_1940865751", "min": "16", "max": "34"]]],
                        ],
                    ],
                    "hashes": [
                        "explicit": [
                            ["explicit.stat_1940865751", [0]],
                        ],
                    ],
                ],
            ],
            "listing": [
                "price": ["amount": 1, "currency": "exalted"],
            ],
        ]
    }

    private static func uniqueTierListing() -> [String: Any] {
        [
            "id": "fixture-unique",
            "item": [
                "name": "Gatecrasher",
                "typeLine": "Sturdy Crossbow",
                "baseType": "Sturdy Crossbow",
                "rarity": "Unique",
                "explicitMods": [
                    [
                        "description": "Adds 1 to 49 Physical Damage",
                        "hash": "stat.explicit.stat_1940865751",
                        "mods": [["name": "", "tier": "P1"]],
                    ],
                    [
                        "description": "25% to Block chance",
                        "mods": [["name": "", "tier": ""]],
                    ],
                ],
            ],
            "listing": [
                "price": ["amount": 3, "currency": "exalted"],
            ],
        ]
    }

    private static func untieredRollListing() -> [String: Any] {
        [
            "id": "fixture-untiered",
            "item": [
                "name": "High Roll",
                "typeLine": "Strife Pick",
                "baseType": "Strife Pick",
                "rarity": "Rare",
                "explicitMods": [
                    "Adds 40 to 80 Physical Damage",
                    [
                        "description": "+200 to Accuracy Rating",
                        "hash": "stat.explicit.stat_803737631",
                    ],
                ],
            ],
            "listing": [
                "price": ["amount": 1, "currency": "exalted"],
            ],
        ]
    }

    private static func suggestion(_ listings: [TradeListing]) -> PriceSuggestion? {
        let amounts = listings.compactMap(\.price?.amount).sorted()
        guard !amounts.isEmpty else { return nil }
        return PriceSuggestion(
            amount: amounts[amounts.count / 2],
            currency: "exalted",
            sampleCount: amounts.count,
            fixture: true
        )
    }
}
