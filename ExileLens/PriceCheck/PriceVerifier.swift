import Foundation

enum PriceVerifier {
    static var reportURL: URL {
        AppLog.shared.directory.appendingPathComponent("price-check.json")
    }

    @discardableResult
    static func run() -> Bool {
        var checks: [[String: Any]] = []
        var failed = false

        func record(_ name: String, _ ok: Bool, _ detail: String) {
            checks.append(["name": name, "ok": ok, "detail": detail])
            if !ok { failed = true }
            AppLog.shared.write("price verify \(name) \(ok ? "ok" : "FAIL") \(detail)")
        }

        let marketListing = TradeListingParser.parse([
            "result": [[
                "id": "market-row",
                "listing": [
                    "price": ["amount": 3, "currency": "divine"],
                    "account": ["name": "seller"],
                    "indexed": "2026-12-27T10:00:00Z",
                    "whisper": "@seller hi",
                ],
                "item": [
                    "name": "Amber Strike",
                    "typeLine": "Strife Pick",
                    "baseType": "Strife Pick",
                    "rarity": "Rare",
                    "ilvl": 81,
                    "icon": "https://web.poecdn.com/image.png",
                    "corrupted": true,
                    "identified": true,
                    "sockets": [["type": "rune"]],
                    "properties": [["name": "Quality", "values": [["+20%", 1]]]],
                    "extended": ["dps": 180, "hashes": ["fractured": [["stat.fractured.stat_1", [0]]]]],
                    "explicitMods": [
                        ["description": "Adds 16 to 34 Physical Damage", "hash": "stat.explicit.stat_3032590688"],
                    ],
                ],
            ]],
        ]).first
        record(
            "listing-market-fields",
            marketListing?.icon != nil
                && marketListing?.whisper == "@seller hi"
                && marketListing?.quality == 20
                && marketListing?.sockets == 1
                && marketListing?.flags.contains("corrupted") == true
                && marketListing?.flags.contains("fractured") == true
                && marketListing?.extended["dps"] == 180,
            "icon=\(marketListing?.icon ?? "nil") whisper=\(marketListing?.whisper ?? "nil") q=\(marketListing?.quality.map(String.init) ?? "nil") sockets=\(marketListing?.sockets ?? -1) flags=\(marketListing?.flags.joined(separator: ",") ?? "") dps=\(marketListing?.extended["dps"].map { String($0) } ?? "nil")"
        )

        let objectMods = TradeListingParser.parse(PriceFixture.objectOnlyPayload())
        record(
            "object-mods",
            objectMods.first?.mods.contains("Adds 16 to 34 Physical Damage") == true,
            objectMods.first?.mods.joined(separator: " | ") ?? "no listing"
        )

        let stringMods = TradeListingParser.parse(PriceFixture.stringOnlyPayload())
        record(
            "string-mods",
            stringMods.first?.mods.contains("Adds 20 to 40 Physical Damage") == true,
            stringMods.first?.mods.joined(separator: " | ") ?? "no listing"
        )

        let markup = TradeListingParser.modLines([
            ["description": "Adds 2 to 152 [Lightning|Lightning] Damage"],
        ]).map(\.text)
        record("markup", markup == ["Adds 2 to 152 Lightning Damage"], markup.joined(separator: " | "))

        let objectTiers = objectMods.first?.modLines.map { ItemCheckStyle.listingTierLabel($0, rarity: objectMods.first?.rarity) } ?? []
        let expectedObjectTiers = [
            UIStrings.text(.markImplicit),
            UIStrings.text(.markRune),
            "P3",
            "P1",
            "S1",
            "S2",
            "P2",
        ]
        record("listing-object-tiers", objectTiers == expectedObjectTiers, objectTiers.joined(separator: " | "))

        let stringTiers = stringMods.first?.modLines.map { ItemCheckStyle.listingTierLabel($0, rarity: stringMods.first?.rarity) } ?? []
        record("listing-string-tiers-empty", !stringTiers.isEmpty && stringTiers.allSatisfy(\.isEmpty), stringTiers.joined(separator: " | "))

        let extendedListing = TradeListingParser.parse(PriceFixture.extendedTierPayload()).first
        let extendedTiers = extendedListing?.modLines.map { ItemCheckStyle.listingTierLabel($0, rarity: extendedListing?.rarity) } ?? []
        let expectedExtendedTiers = [
            UIStrings.text(.markImplicit),
            UIStrings.text(.markRune),
            "P3",
            "S1",
            "P2",
        ]
        record("listing-extended-tiers", extendedTiers == expectedExtendedTiers, extendedTiers.joined(separator: " | "))
        record(
            "listing-extended-tier-identity",
            tier(for: "Adds 16 to 34 Physical Damage", in: extendedListing) == "P3"
                && tier(for: "+3 to Level of all Melee Skills", in: extendedListing) == "S1"
                && tier(for: "+112 to Accuracy Rating", in: extendedListing) == "P2",
            tierSummary(extendedListing)
        )

        let reorderedListing = TradeListingParser.parse(PriceFixture.reorderedHashPayload()).first
        record(
            "listing-reordered-hash-tiers",
            tier(for: "Adds 16 to 34 Physical Damage", in: reorderedListing) == "P3"
                && tier(for: "+3 to Level of all Melee Skills", in: reorderedListing) == "S1"
                && tier(for: "+112 to Accuracy Rating", in: reorderedListing) == "P2",
            tierSummary(reorderedListing)
        )

        let unresolved = TradeListingParser.parse(PriceFixture.unresolvedStringPayload()).first
        let unresolvedTiers = unresolved?.modLines.map { ItemCheckStyle.listingTierLabel($0, rarity: unresolved?.rarity) } ?? []
        record("listing-unresolved-string-no-tier", unresolvedTiers == [""], unresolvedTiers.joined(separator: " | "))

        let uniqueListing = TradeListingParser.parse(PriceFixture.uniqueTierPayload()).first
        let uniqueTiers = uniqueListing?.modLines.map { ItemCheckStyle.listingTierLabel($0, rarity: uniqueListing?.rarity) } ?? []
        record("listing-unique-no-prefix-suffix", uniqueTiers == ["", ""], uniqueTiers.joined(separator: " | "))

        let untiered = TradeListingParser.parse(PriceFixture.untieredRollPayload()).first
        let untieredTiers = untiered?.modLines.map { ItemCheckStyle.listingTierLabel($0, rarity: untiered?.rarity) } ?? []
        record("listing-no-guessed-tier", !untieredTiers.isEmpty && untieredTiers.allSatisfy(\.isEmpty), untieredTiers.joined(separator: " | "))

        guard let sample = Phase3Verifier.loadSample("zh-real-rare-mace") else {
            record("sample", false, "missing zh-real-rare-mace")
            write(checks, failed: true)
            return false
        }

        switch ItemParser.parseClipboard(sample) {
        case .failure(let error):
            let detail: String
            switch error {
            case .message(let message): detail = message
            }
            record("parse-mace", false, detail)
        case .success(let item):
            record("parse-mace", true, item.name)
            let built = TradeQueryBuilder.build(item: item, overrides: [:], weightedMode: "server", matchMode: .quick)
            let query = built.body["query"] as? [String: Any] ?? [:]
            record("quick-omits-base", query["type"] == nil, "type=\(query["type"] ?? "nil")")
            let looseQuery = (TradeQueryBuilder.build(item: item, overrides: [:], weightedMode: "client", matchMode: .loose).body["query"] as? [String: Any]) ?? [:]
            record("loose-omits-base", looseQuery["type"] == nil, "type=\(looseQuery["type"] ?? "nil")")
            let exactQuery = (TradeQueryBuilder.build(item: item, overrides: [:], weightedMode: "client", matchMode: .exact).body["query"] as? [String: Any]) ?? [:]
            record("exact-keeps-base", exactQuery["type"] as? String == "Strife Pick", "type=\(exactQuery["type"] ?? "nil")")
            let category = (((query["filters"] as? [String: Any])?["type_filters"] as? [String: Any])?["filters"] as? [String: Any])?["category"] as? [String: Any]
            record("category", category?["option"] as? String == "weapon.onemace", "category=\(category?["option"] ?? "nil")")

            var unmapped = item
            unmapped.category = "Rune Dagger Unmapped"
            let unmappedQuery = (TradeQueryBuilder.build(item: unmapped, overrides: [:], weightedMode: "client").body["query"] as? [String: Any]) ?? [:]
            record("unmapped-base", unmappedQuery["type"] as? String == "Strife Pick", "type=\(unmappedQuery["type"] ?? "nil")")

            var unidentified = item
            unidentified.isUnidentified = true
            let unidentifiedQuery = (TradeQueryBuilder.build(item: unidentified, overrides: [:], weightedMode: "client", matchMode: .quick).body["query"] as? [String: Any]) ?? [:]
            record("unidentified-base", unidentifiedQuery["type"] as? String == "Strife Pick", "type=\(unidentifiedQuery["type"] ?? "nil")")
            let unidentifiedSapphire = """
            Item Class: Jewels
            Rarity: Unique
            Sapphire
            --------
            Unidentified
            """
            if case .success(let jewel) = ItemParser.parseClipboard(unidentifiedSapphire) {
                let query = (TradeQueryBuilder.build(item: jewel, overrides: [:], weightedMode: "client", matchMode: .quick).body["query"] as? [String: Any]) ?? [:]
                record("unidentified-sapphire-omits-ambiguous-name", query["name"] == nil && query["type"] as? String == "Sapphire", "name=\(query["name"] ?? "nil") type=\(query["type"] ?? "nil") unidentified=\(jewel.isUnidentified)")
            } else {
                record("unidentified-sapphire-omits-ambiguous-name", false, "sapphire parse failed")
            }
            let unidentifiedCrossbow = """
            Item Class: Crossbows
            Rarity: Unique
            Makeshift Crossbow
            --------
            Unidentified
            """
            if case .success(let crossbow) = ItemParser.parseClipboard(unidentifiedCrossbow) {
                let query = (TradeQueryBuilder.build(item: crossbow, overrides: [:], weightedMode: "client", matchMode: .quick).body["query"] as? [String: Any]) ?? [:]
                record("unidentified-unique-resolves-single-name", query["name"] as? String == "Mist Whisper" && query["type"] as? String == "Makeshift Crossbow", "name=\(query["name"] ?? "nil") type=\(query["type"] ?? "nil")")
            } else {
                record("unidentified-unique-resolves-single-name", false, "crossbow parse failed")
            }

            record("mace-query", true, "filters=\(built.filters.count)")
            let attackItem = ParsedItemResult(
                language: "en",
                name: "Attack Gloves",
                baseType: "Vaal Gloves",
                itemClass: nil,
                rarity: "Rare",
                category: "Gloves",
                itemLevel: 81,
                quality: nil,
                armourAR: nil,
                armourEV: nil,
                armourES: nil,
                basePercentile: nil,
                stackSize: nil,
                requires: nil,
                infoName: "Attack Gloves",
                infoRef: "Vaal Gloves",
                infoNamespace: "ITEM",
                modifiers: [
                    ParsedModifierLine(type: "explicit", generation: "prefix", name: nil, tier: 1, rank: nil, tags: [], rollIncr: nil, stats: [
                        ParsedStatLine(
                            ref: "Adds # to # Fire Damage to Attacks",
                            matcher: "Adds # to # Fire Damage to Attacks",
                            roll: ParsedRoll(unscalable: false, legacy: false, dp: false, value: 20, min: 16, max: 24, option: nil, hasRange: true, parts: [ParsedRollPart(value: 16, min: 16, max: 16), ParsedRollPart(value: 24, min: 24, max: 24)]),
                            tradeIds: ["explicit": ["explicit.stat_1573130764"]]
                        ),
                    ]),
                ],
                unknownModifiers: [],
                rawText: ""
            )
            let attackFilters = TradeQueryBuilder.filterRows(for: attackItem, matchMode: .quick)
            func attackListing(id: String, amount: Double) -> TradeListing {
                TradeListing(
                    id: id,
                    name: "Vaal Gloves",
                    itemName: "",
                    baseType: "Vaal Gloves",
                    rarity: "Rare",
                    itemLevel: 80,
                    price: TradeListingPrice(amount: amount, currency: "divine"),
                    account: nil,
                    listed: nil,
                    properties: [],
                    requirements: [],
                    modLines: [TradeListingMod(text: "Adds 16 to 24 Fire Damage to Attacks", hash: "stat.explicit.stat_1573130764", tradeId: "explicit.stat_1573130764")]
                )
            }
            let attackListings = [attackListing(id: "a", amount: 1), attackListing(id: "b", amount: 5), attackListing(id: "c", amount: 9)]
            let groups = ListingMarket.grouped(item: attackItem, listings: attackListings, filters: attackFilters)
            record("attack-highly-similar-group", groups.highly.count == 3, "highly=\(groups.highly.count) similar=\(groups.similar.count) plain=\(groups.plain.count)")
            let floor = ListingMarket.suggestion(item: attackItem, listings: attackListings, filters: attackFilters)
            record("attack-floor-suggestion", floor?.basisKind == .floor && floor?.amount == 1, "basis=\(String(describing: floor?.basisKind)) amount=\(floor.map { String($0.amount) } ?? "nil")")
            var refreshed = attackListings
            _ = ListingMarket.grouped(item: attackItem, listings: refreshed, filters: attackFilters)
            refreshed[0].price = TradeListingPrice(amount: 4, currency: "divine")
            let refreshedFloor = ListingMarket.suggestion(item: attackItem, listings: refreshed, filters: attackFilters)
            record("listing-refresh-uses-updated-price", refreshedFloor?.amount == 4, "amount=\(refreshedFloor.map { String($0.amount) } ?? "nil")")
            var catalysedAttack = attackItem
            catalysedAttack.modifiers = [
                ParsedModifierLine(type: "explicit", generation: "prefix", name: nil, tier: 1, rank: nil, tags: [], rollIncr: 40, stats: [
                    ParsedStatLine(
                        ref: "Adds # to # Fire Damage to Attacks",
                        matcher: "Adds # to # Fire Damage to Attacks",
                        roll: ParsedRoll(unscalable: false, legacy: false, dp: false, value: 20, min: 16, max: 24, option: nil, hasRange: true, parts: [ParsedRollPart(value: 16, min: 16, max: 16), ParsedRollPart(value: 24, min: 24, max: 24)]),
                        tradeIds: ["explicit": ["explicit.stat_1573130764"]]
                    ),
                ]),
            ]
            let catalysedFilters = TradeQueryBuilder.filterRows(for: catalysedAttack, matchMode: .quick)
            let catalysedFloor = ListingMarket.suggestion(item: catalysedAttack, listings: attackListings, filters: catalysedFilters)
            record("catalyst-attack-damage-uses-effective-roll", catalysedFloor?.basisKind == .floor && catalysedFloor?.amount == 9.9, "basis=\(String(describing: catalysedFloor?.basisKind)) amount=\(catalysedFloor.map { String($0.amount) } ?? "nil")")
            var implicitPhys = attackListing(id: "implicit-phys", amount: 1)
            implicitPhys.modLines.append(TradeListingMod(text: "Adds 5 to 9 Physical Damage to Attacks", hash: "stat.implicit.stat_3032590688", tradeId: "implicit.stat_3032590688", kind: "implicit"))
            let implicitListings = [implicitPhys, attackListing(id: "plain-fire", amount: 5), attackListing(id: "plain-fire-2", amount: 9)]
            let implicitGroups = ListingMarket.grouped(item: attackItem, listings: implicitListings, filters: attackFilters)
            let implicitFloor = ListingMarket.suggestion(item: attackItem, listings: implicitListings, filters: attackFilters)
            record(
                "implicit-attack-damage-keeps-scope",
                implicitGroups.highly.count == 3 && implicitFloor?.amount == 0.9 && ListingMarket.listingProfile(implicitPhys).allSatisfy { $0.element != "phys" },
                "highly=\(implicitGroups.highly.count) similar=\(implicitGroups.similar.count) amount=\(implicitFloor.map { String($0.amount) } ?? "nil") profile=\(ListingMarket.listingProfile(implicitPhys).map { "\($0.form):\($0.element)" }.joined(separator: ","))"
            )
            var hashlessImplicit = attackListing(id: "hashless-implicit", amount: 1)
            hashlessImplicit.modLines.append(TradeListingMod(text: "Adds 5 to 9 Physical Damage to Attacks", hash: nil, tradeId: nil, kind: "implicit"))
            let hashlessListings = [hashlessImplicit, attackListing(id: "hashless-plain", amount: 5), attackListing(id: "hashless-plain-2", amount: 9)]
            let hashlessGroups = ListingMarket.grouped(item: attackItem, listings: hashlessListings, filters: attackFilters)
            let hashlessFloor = ListingMarket.suggestion(item: attackItem, listings: hashlessListings, filters: attackFilters)
            record(
                "hashless-implicit-attack-damage-keeps-scope",
                hashlessGroups.highly.count == 3 && hashlessFloor?.amount == 1 && ListingMarket.listingProfile(hashlessImplicit).allSatisfy { $0.element != "phys" },
                "highly=\(hashlessGroups.highly.count) similar=\(hashlessGroups.similar.count) amount=\(hashlessFloor.map { String($0.amount) } ?? "nil") profile=\(ListingMarket.listingProfile(hashlessImplicit).map { "\($0.form):\($0.element)" }.joined(separator: ","))"
            )
            func scopedPhysListing(id: String, amount: Double, scope: String) -> TradeListing {
                var listing = attackListing(id: id, amount: amount)
                listing.modLines.append(TradeListingMod(text: "Adds 5 to 9 Physical Damage to Attacks", hash: "stat.\(scope).stat_3032590688", tradeId: "\(scope).stat_3032590688", kind: scope))
                return listing
            }
            let fracturedListings = [scopedPhysListing(id: "fractured-phys", amount: 1, scope: "fractured"), attackListing(id: "fractured-plain", amount: 5), attackListing(id: "fractured-plain-2", amount: 9)]
            let fracturedGroups = ListingMarket.grouped(item: attackItem, listings: fracturedListings, filters: attackFilters)
            let fracturedFloor = ListingMarket.suggestion(item: attackItem, listings: fracturedListings, filters: attackFilters)
            record(
                "fractured-physical-keeps-explicit-grouping",
                fracturedGroups.highly.count == 3 && fracturedFloor?.amount == 0.9 && ListingMarket.listingProfile(fracturedListings[0]).allSatisfy { $0.element != "phys" },
                "highly=\(fracturedGroups.highly.count) amount=\(fracturedFloor.map { String($0.amount) } ?? "nil") profile=\(ListingMarket.listingProfile(fracturedListings[0]).map { "\($0.form):\($0.element)" }.joined(separator: ","))"
            )
            let desecratedListings = [scopedPhysListing(id: "desecrated-phys", amount: 1, scope: "desecrated"), attackListing(id: "desecrated-plain", amount: 5), attackListing(id: "desecrated-plain-2", amount: 9)]
            let desecratedGroups = ListingMarket.grouped(item: attackItem, listings: desecratedListings, filters: attackFilters)
            let desecratedFloor = ListingMarket.suggestion(item: attackItem, listings: desecratedListings, filters: attackFilters)
            record(
                "desecrated-physical-keeps-explicit-grouping",
                desecratedGroups.highly.count == 3 && desecratedFloor?.amount == 0.9 && ListingMarket.listingProfile(desecratedListings[0]).allSatisfy { $0.element != "phys" },
                "highly=\(desecratedGroups.highly.count) amount=\(desecratedFloor.map { String($0.amount) } ?? "nil") profile=\(ListingMarket.listingProfile(desecratedListings[0]).map { "\($0.form):\($0.element)" }.joined(separator: ","))"
            )
            func scopedFireItem(scope: String) -> ParsedItemResult {
                var item = attackItem
                item.modifiers = [
                    ParsedModifierLine(type: scope, generation: "prefix", name: nil, tier: 1, rank: nil, tags: [], rollIncr: nil, stats: [
                        ParsedStatLine(
                            ref: "Adds # to # Fire Damage to Attacks",
                            matcher: "Adds # to # Fire Damage to Attacks",
                            roll: ParsedRoll(unscalable: false, legacy: false, dp: false, value: 20, min: 16, max: 24, option: nil, hasRange: true, parts: [ParsedRollPart(value: 16, min: 16, max: 16), ParsedRollPart(value: 24, min: 24, max: 24)]),
                            tradeIds: ["explicit": ["explicit.stat_1573130764"], scope: ["\(scope).stat_1573130764"]]
                        ),
                    ]),
                ]
                return item
            }
            let fracturedItem = scopedFireItem(scope: "fractured")
            let fracturedItemFilters = TradeQueryBuilder.filterRows(for: fracturedItem, matchMode: .quick)
            let fracturedItemGroups = ListingMarket.grouped(item: fracturedItem, listings: attackListings, filters: fracturedItemFilters)
            let fracturedItemFloor = ListingMarket.suggestion(item: fracturedItem, listings: attackListings, filters: fracturedItemFilters)
            record(
                "checked-fractured-fire-keeps-profile",
                ListingMarket.itemProfile(fracturedItem, filters: fracturedItemFilters).contains(where: { $0.form == "flat" && $0.element == "fire" })
                    && fracturedItemGroups.highly.count == 3
                    && fracturedItemFloor?.amount == 1,
                "profile=\(ListingMarket.itemProfile(fracturedItem, filters: fracturedItemFilters).map { "\($0.form):\($0.element)" }.joined(separator: ",")) highly=\(fracturedItemGroups.highly.count) amount=\(fracturedItemFloor.map { String($0.amount) } ?? "nil") ids=\(fracturedItemFilters.map(\.id).joined(separator: ","))"
            )
            let desecratedItem = scopedFireItem(scope: "desecrated")
            let desecratedItemFilters = TradeQueryBuilder.filterRows(for: desecratedItem, matchMode: .quick)
            let desecratedItemGroups = ListingMarket.grouped(item: desecratedItem, listings: attackListings, filters: desecratedItemFilters)
            let desecratedItemFloor = ListingMarket.suggestion(item: desecratedItem, listings: attackListings, filters: desecratedItemFilters)
            record(
                "checked-desecrated-fire-keeps-profile",
                ListingMarket.itemProfile(desecratedItem, filters: desecratedItemFilters).contains(where: { $0.form == "flat" && $0.element == "fire" })
                    && desecratedItemGroups.highly.count == 3
                    && desecratedItemFloor?.amount == 1,
                "profile=\(ListingMarket.itemProfile(desecratedItem, filters: desecratedItemFilters).map { "\($0.form):\($0.element)" }.joined(separator: ",")) highly=\(desecratedItemGroups.highly.count) amount=\(desecratedItemFloor.map { String($0.amount) } ?? "nil") ids=\(desecratedItemFilters.map(\.id).joined(separator: ","))"
            )
            var runePercent = attackListing(id: "rune-percent", amount: 1)
            runePercent.modLines.append(TradeListingMod(text: "40% increased Fire Damage", hash: "stat.rune.stat_3962278098", tradeId: "rune.stat_3962278098", kind: "rune"))
            let runePercentListings = [runePercent, attackListing(id: "rune-plain", amount: 5), attackListing(id: "rune-plain-2", amount: 9)]
            let runePercentGroups = ListingMarket.grouped(item: attackItem, listings: runePercentListings, filters: attackFilters)
            let runePercentFloor = ListingMarket.suggestion(item: attackItem, listings: runePercentListings, filters: attackFilters)
            record(
                "rune-percent-damage-changes-grouping",
                runePercentGroups.highly.count == 2 && runePercentFloor?.amount == 5 && ListingMarket.listingProfile(runePercent).contains(where: { $0.form == "percent" && $0.element == "fire" }),
                "highly=\(runePercentGroups.highly.count) amount=\(runePercentFloor.map { String($0.amount) } ?? "nil") profile=\(ListingMarket.listingProfile(runePercent).map { "\($0.form):\($0.element)" }.joined(separator: ","))"
            )
            var implicitDamageItem = attackItem
            implicitDamageItem.modifiers.append(
                ParsedModifierLine(type: "implicit", generation: nil, name: nil, tier: nil, rank: nil, tags: [], rollIncr: nil, stats: [
                    ParsedStatLine(
                        ref: "Adds # to # Physical Damage to Attacks",
                        matcher: "Adds # to # Physical Damage to Attacks",
                        roll: ParsedRoll(unscalable: false, legacy: false, dp: false, value: 7, min: 5, max: 9, option: nil, hasRange: true, parts: [ParsedRollPart(value: 5, min: 5, max: 5), ParsedRollPart(value: 9, min: 9, max: 9)]),
                        tradeIds: ["implicit": ["implicit.stat_3032590688"], "explicit": ["explicit.stat_3032590688"]]
                    ),
                ])
            )
            var implicitDamageListing = attackListing(id: "implicit-damage", amount: 10)
            implicitDamageListing.modLines.append(TradeListingMod(text: "Adds 5 to 9 Physical Damage to Attacks", hash: "stat.implicit.stat_3032590688", tradeId: "implicit.stat_3032590688", kind: "implicit"))
            let implicitDamageFilters = TradeQueryBuilder.filterRows(for: implicitDamageItem, matchMode: .quick)
            let implicitDamageFloor = ListingMarket.suggestion(item: implicitDamageItem, listings: [implicitDamageListing], filters: implicitDamageFilters)
            let implicitDamageProfile = ListingMarket.itemProfile(implicitDamageItem, filters: implicitDamageFilters)
            record(
                "implicit-damage-total-matches-overlay",
                implicitDamageFloor?.basisKind == .floor
                    && implicitDamageFloor?.amount == 9
                    && implicitDamageProfile.contains(where: { $0.form == "flat" && $0.element == "fire" })
                    && implicitDamageProfile.allSatisfy { $0.element != "phys" },
                "basis=\(String(describing: implicitDamageFloor?.basisKind)) amount=\(implicitDamageFloor.map { String($0.amount) } ?? "nil") profile=\(implicitDamageProfile.map { "\($0.form):\($0.element)" }.joined(separator: ",")) ids=\(implicitDamageFilters.map(\.id).joined(separator: ","))"
            )
            let runeResistanceItem = ParsedItemResult(
                language: "en",
                name: "Rune Resist Ring",
                baseType: "Gold Ring",
                itemClass: nil,
                rarity: "Rare",
                category: "Ring",
                itemLevel: 80,
                quality: nil,
                armourAR: nil,
                armourEV: nil,
                armourES: nil,
                basePercentile: nil,
                stackSize: nil,
                requires: nil,
                infoName: "Rune Resist Ring",
                infoRef: "Gold Ring",
                infoNamespace: "ITEM",
                modifiers: [
                    ParsedModifierLine(type: "explicit", generation: "suffix", name: nil, tier: 1, rank: nil, tags: [], rollIncr: nil, stats: [
                        ParsedStatLine(
                            ref: "#% to Fire Resistance",
                            matcher: "#% to Fire Resistance",
                            roll: ParsedRoll(unscalable: false, legacy: false, dp: false, value: 40, min: 36, max: 40, option: nil, hasRange: true, parts: [ParsedRollPart(value: 40, min: 36, max: 40)]),
                            tradeIds: ["explicit": ["explicit.stat_3372524247"]]
                        ),
                    ]),
                ],
                unknownModifiers: [],
                rawText: ""
            )
            let runeResistanceListing = TradeListing(
                id: "rune-res",
                name: "Gold Ring",
                itemName: "",
                baseType: "Gold Ring",
                rarity: "Rare",
                itemLevel: 80,
                price: TradeListingPrice(amount: 10, currency: "divine"),
                account: nil,
                listed: nil,
                properties: [],
                requirements: [],
                modLines: [
                    TradeListingMod(text: "+40% to Fire Resistance", hash: "stat.explicit.stat_3372524247", tradeId: "explicit.stat_3372524247", kind: "explicit"),
                    TradeListingMod(text: "+12% to Cold Resistance", hash: "stat.rune.stat_4220027924", tradeId: "rune.stat_4220027924", kind: "rune"),
                ]
            )
            let runeResistanceFilters = TradeQueryBuilder.filterRows(for: runeResistanceItem, matchMode: .quick)
            let runeResistanceFloor = ListingMarket.suggestion(item: runeResistanceItem, listings: [runeResistanceListing], filters: runeResistanceFilters)
            record(
                "fetched-rune-resistance-counts-in-listing-total",
                ResistanceMath.itemTotal(runeResistanceItem) == 40
                    && ResistanceMath.listingTotal(runeResistanceListing) == 52
                    && runeResistanceFloor?.basisKind == .floor
                    && runeResistanceFloor?.amount == 9,
                "item=\(ResistanceMath.itemTotal(runeResistanceItem).map { String($0) } ?? "nil") listing=\(ResistanceMath.listingTotal(runeResistanceListing).map { String($0) } ?? "nil") amount=\(runeResistanceFloor.map { String($0.amount) } ?? "nil")"
            )
            let resistanceItem = ParsedItemResult(
                language: "en",
                name: "Resist Amulet",
                baseType: "Gold Amulet",
                itemClass: nil,
                rarity: "Rare",
                category: "Amulet",
                itemLevel: 80,
                quality: nil,
                armourAR: nil,
                armourEV: nil,
                armourES: nil,
                basePercentile: nil,
                stackSize: nil,
                requires: nil,
                infoName: "Resist Amulet",
                infoRef: "Gold Amulet",
                infoNamespace: "ITEM",
                modifiers: [
                    ParsedModifierLine(type: "explicit", generation: "suffix", name: nil, tier: 2, rank: nil, tags: [], rollIncr: nil, stats: [
                        ParsedStatLine(
                            ref: "#% to Fire Resistance",
                            matcher: "#% to Fire Resistance",
                            roll: ParsedRoll(unscalable: false, legacy: false, dp: false, value: 34, min: 31, max: 35, option: nil, hasRange: true, parts: [ParsedRollPart(value: 34, min: 31, max: 35)]),
                            tradeIds: ["explicit": ["explicit.stat_3372524247"]]
                        ),
                    ]),
                    ParsedModifierLine(type: "explicit", generation: "suffix", name: nil, tier: 3, rank: nil, tags: [], rollIncr: nil, stats: [
                        ParsedStatLine(
                            ref: "#% to all Elemental Resistances",
                            matcher: "#% to all Elemental Resistances",
                            roll: ParsedRoll(unscalable: false, legacy: false, dp: false, value: 10, min: 8, max: 10, option: nil, hasRange: true, parts: [ParsedRollPart(value: 10, min: 8, max: 10)]),
                            tradeIds: ["explicit": ["explicit.stat_2901986750"]]
                        ),
                    ]),
                ],
                unknownModifiers: [],
                rawText: ""
            )
            var resistanceFilters = TradeQueryBuilder.filterRows(for: resistanceItem, matchMode: .quick)
            if let index = resistanceFilters.firstIndex(where: { $0.rowId == "pseudo.pseudo_total_resistance" }) {
                resistanceFilters[index].enabled = false
            }
            if let fire = resistanceFilters.first(where: { TradeQueryBuilder.isResistance($0) && $0.id.contains("stat_3372524247") }) {
                if let fireIndex = resistanceFilters.firstIndex(where: { $0.rowId == fire.rowId }) {
                    resistanceFilters[fireIndex].enabled = true
                }
            }
            func resistanceListing(id: String, amount: Double) -> TradeListing {
                TradeListing(
                    id: id,
                    name: "Gold Amulet",
                    itemName: "",
                    baseType: "Gold Amulet",
                    rarity: "Rare",
                    itemLevel: 80,
                    price: TradeListingPrice(amount: amount, currency: "divine"),
                    account: nil,
                    listed: nil,
                    properties: [],
                    requirements: [],
                    modLines: [
                        TradeListingMod(text: "+34% to Fire Resistance", hash: "stat.explicit.stat_3372524247", tradeId: "explicit.stat_3372524247"),
                        TradeListingMod(text: "+10% to all Elemental Resistances", hash: "stat.explicit.stat_2901986750", tradeId: "explicit.stat_2901986750"),
                    ]
                )
            }
            let resistanceListings = [resistanceListing(id: "r1", amount: 1), resistanceListing(id: "r5", amount: 5), resistanceListing(id: "r9", amount: 9)]
            let resistanceFloor = ListingMarket.suggestion(item: resistanceItem, listings: resistanceListings, filters: resistanceFilters)
            record(
                "disabled-total-resistance-still-prices",
                ResistanceMath.itemTotal(resistanceItem) == 64 && resistanceFloor?.basisKind == .floor && resistanceFloor?.amount == 1,
                "total=\(ResistanceMath.itemTotal(resistanceItem).map { String($0) } ?? "nil") basis=\(String(describing: resistanceFloor?.basisKind)) amount=\(resistanceFloor.map { String($0.amount) } ?? "nil")"
            )
            record("mace-local-damage-not-attack-flat", ListingMarket.itemProfile(item, filters: built.filters).isEmpty, ListingMarket.itemProfile(item, filters: built.filters).map { "\($0.form):\($0.element)" }.joined(separator: ","))
            let t3 = built.filters.filter { titleLooksAdded($0.title) && $0.modifierIndex != nil }
            let dps = built.filters.first(where: { $0.rowId == "equipment.dps" || $0.rowId == "equipment.pdps" })
            record("mace-t3-enabled", !t3.isEmpty && t3.allSatisfy { !$0.enabled } && dps?.enabled == true, t3.map { "\($0.title)=\($0.enabled)" }.joined(separator: ",") + " dps=\(dps?.searchMin.map { String($0) } ?? "nil")")
            let highTier = TradeQueryBuilder.build(item: item, overrides: [:], weightedMode: "client", matchMode: .quick, highTierOnly: true)
            let highTierT3 = highTier.filters.filter { $0.detail == UIStrings.text(.excludedHighTier) }
            record("mace-high-tier-preset", !highTierT3.isEmpty && highTierT3.allSatisfy { !$0.enabled }, highTierT3.map(\.title).joined(separator: ","))
            verifyGearQueries(record: record)
            verifyAutocomplete(record: record)
            verifyBilingual(record: record)
            verifyReviewFindings(item: item, record: record)
            verifyDreadfistQuery(record: record)

            if let reduced = item.modifiers.flatMap(\.stats).first(where: { $0.ref == "#% increased Attribute Requirements" }) {
                let text = ItemTranslator.displayedStat(reduced, clipboardLanguage: item.language)
                let reducedOK = DisplayLanguage.current == .english
                    ? text.localizedCaseInsensitiveContains("reduced") && text.contains("30") && !text.contains("減少")
                    : text == "減少30%能力值需求"
                record("reduced-text", reducedOK, text)
                let row = built.filters.first(where: { $0.title == text })
                record(
                    "reduced-search",
                    row?.searchMin != nil && row?.searchMax == nil && (row?.searchMin ?? 0) < 0,
                    "min=\(row?.searchMin.map { String($0) } ?? "nil") max=\(row?.searchMax.map { String($0) } ?? "nil")"
                )
            } else {
                record("reduced-text", false, "stat missing")
            }

            let listing = objectMods.first
            if let listing {
                let hits = ListingMatch.hits(for: item, listing: listing)
                record("match-count", hits.count == 6, "hits=\(hits.count)")
                let title = ItemTranslator.listingTitle(name: listing.itemName, baseType: listing.baseType)
                let expectedTitle = DisplayLanguage.current == .english ? "Amber Strike Strife Pick" : "Amber Strike 鬥爭鎬"
                record("translate-title", title == expectedTitle, title)
                let translated = listing.modLines.map(ItemTranslator.modifierText)
                if DisplayLanguage.current == .english {
                    record("translate-physical", translated.contains(where: { $0.localizedCaseInsensitiveContains("Adds 16 to 34 Physical Damage") }), translated.joined(separator: " | "))
                    record("translate-reduced", translated.contains(where: { $0.localizedCaseInsensitiveContains("reduced") && $0.contains("25") }), translated.joined(separator: " | "))
                    record("translate-grouped", translated.contains(where: { $0.localizedCaseInsensitiveContains("Accuracy") && $0.contains("112") }), translated.joined(separator: " | "))
                } else {
                    record("translate-physical", translated.contains("附加16至34物理傷害"), translated.joined(separator: " | "))
                    record("translate-reduced", translated.contains("減少25%能力值需求"), translated.joined(separator: " | "))
                    record("translate-grouped", translated.contains(where: { $0.contains("命中值") && $0.contains("112") }), translated.joined(separator: " | "))
                }
                let rareTranslation = ItemTranslator.translatedItemName("Amber Strike")
                record("keep-rare-name", listing.name.contains("Amber Strike") && (rareTranslation == nil || rareTranslation == "Amber Strike"), listing.name)
                let rows = ItemCompare.rows(item: item, listing: listing, filters: built.filters)
                let leftBlank = rows.contains { $0.left == nil && $0.right != nil }
                let rightBlank = rows.contains { $0.left != nil && $0.right == nil }
                record("blank-rows", leftBlank && rightBlank, "leftBlank=\(leftBlank) rightBlank=\(rightBlank)")
                let reduced = rows.first { row in
                    guard let text = row.left?.text else { return false }
                    return DisplayLanguage.current == .english
                        ? text.localizedCaseInsensitiveContains("reduced") && text.contains("30")
                        : text == "減少30%能力值需求"
                }
                record("reduced-arrow", reduced?.direction == .leftBetter, "direction=\(String(describing: reduced?.direction))")
                let crit = rows.first { $0.identity == "crit" }
                record("equal-no-arrow", crit?.direction == nil && crit?.left?.numeric == crit?.right?.numeric, "crit=\(String(describing: crit?.direction))")
                let priceArrow = rows.contains { $0.identity == "price" }
                record("no-price-arrow", !priceArrow, "price row absent")
                let physical = rows.first { $0.identity == "physical" }
                record(
                    "physical-arrow",
                    physical?.direction == .rightBetter,
                    "left=\(physical?.left?.numeric.map { String($0) } ?? "nil") right=\(physical?.right?.numeric.map { String($0) } ?? "nil") direction=\(String(describing: physical?.direction))"
                )
                record("req-level-label", rows.first { $0.identity == "req.level" }?.right?.text == UIStrings.text(.requiredLevel), rows.first { $0.identity == "req.level" }?.right?.text ?? "missing")
                let indexes = hits.values.map(\.lineIndex)
                record("match-unique-lines", Set(indexes).count == indexes.count, "lines=\(indexes)")
                let comparedRightTiers = rows.compactMap(\.right).map(\.tier).filter { !$0.isEmpty }
                record(
                    "compare-right-tiers",
                    comparedRightTiers.contains("P3") && comparedRightTiers.contains("S1") && comparedRightTiers.contains(UIStrings.text(.markRune)),
                    comparedRightTiers.joined(separator: " | ")
                )
                if let reorderedListing {
                    let aligned = ItemCompare.rows(item: item, listing: reorderedListing, filters: built.filters)
                    let physical = aligned.first { row in
                        guard row.identity.hasPrefix("stat:"), let text = row.left?.text else { return false }
                        return (text.localizedCaseInsensitiveContains("Adds") && text.localizedCaseInsensitiveContains("Physical Damage"))
                            || (text.contains("附加") && text.contains("物理"))
                    }
                    let melee = aligned.first { row in
                        guard row.identity.hasPrefix("stat:"), let text = row.left?.text else { return false }
                        return text.localizedCaseInsensitiveContains("Melee") || text.contains("近戰")
                    }
                    record(
                        "compare-reordered-hash-alignment",
                        physical?.right?.tier == "P3" && melee?.right?.tier == "S1" && physical?.left != nil && melee?.left != nil,
                        "physical=\(physical?.right?.tier ?? "nil") melee=\(melee?.right?.tier ?? "nil") leftPhysical=\(physical?.left?.text ?? "nil") leftMelee=\(melee?.left?.text ?? "nil") rightPhysical=\(physical?.right?.text ?? "nil") rightMelee=\(melee?.right?.text ?? "nil")"
                    )
                } else {
                    record("compare-reordered-hash-alignment", false, "missing reordered listing")
                }
            } else {
                record("match-count", false, "no object listing")
            }

            let rangeValue = ListingMatch.comparableValue(in: "Adds 2 to 152 Lightning Damage")
            record("range-average", rangeValue == 77, "value=\(rangeValue.map { String($0) } ?? "nil")")
            let hyphenRange = ListingMatch.comparableValue(in: "132-168")
            record("hyphen-range", hyphenRange == 150, "value=\(hyphenRange.map { String($0) } ?? "nil")")
            let negativeRoll = ListingMatch.numbers(in: "-30")
            record("negative-roll", negativeRoll == [-30], "values=\(negativeRoll)")

            let duplicateListing = TradeListing(
                id: "dup",
                name: "dup",
                itemName: "dup",
                baseType: nil,
                rarity: nil,
                itemLevel: nil,
                price: nil,
                account: nil,
                listed: nil,
                properties: [],
                requirements: [],
                modLines: [TradeListingMod(text: "Adds 16 to 34 Physical Damage", hash: nil, tradeId: nil)]
            )
            var doubled = item
            if let physical = item.modifiers.first(where: { modifier in
                modifier.stats.contains(where: { $0.ref == "Adds # to # Physical Damage" })
            }) {
                doubled.modifiers.append(physical)
                let dupHits = ListingMatch.hits(for: doubled, listing: duplicateListing)
                record("no-double-match", dupHits.count == 1, "hits=\(dupHits.count)")
            } else {
                record("no-double-match", false, "physical stat missing")
            }
        }

        switch ItemParser.parseClipboard(attackDamageSample) {
        case .failure(let error):
            let detail: String
            switch error {
            case .message(let message): detail = message
            }
            record("weighted-parse", false, detail)
        case .success(let item):
            let built = TradeQueryBuilder.build(item: item, overrides: [:], weightedMode: "server", matchMode: .quick)
            let damageRows = built.filters.filter { TradeQueryBuilder.flatDamage[$0.id] != nil }
            let minsKept = !damageRows.isEmpty && damageRows.allSatisfy { ($0.searchMin ?? 0) > 0 }
            record("weighted-row-min", minsKept, damageRows.map { "\($0.id)=\($0.searchMin.map { String($0) } ?? "nil")" }.joined(separator: ","))
            let weightedMin = weightedMinimum(built.body)
            record("weighted-min", (weightedMin ?? 0) > 0, "min=\(weightedMin.map(String.init) ?? "nil")")
        }

        let crlf = sample.replacingOccurrences(of: "\n", with: "\r\n")
        switch ItemParser.parseClipboard(crlf) {
        case .success(let item):
            record("crlf", item.name == "凋落 之星", item.name)
        case .failure:
            record("crlf", false, "CRLF parse failed")
        }

        write(checks, failed: failed)
        return !failed
    }

    private static let attackDamageSample = """
    Item Class: Gloves
    Rarity: Rare
    Doom Grip
    Adherent Cuffs
    --------
    Item Level: 80
    --------
    { Prefix Modifier "Heavy" (Tier: 1) — Damage, Physical, Attack }
    Adds 10 to 20 Physical Damage to Attacks
    { Prefix Modifier "Burning" (Tier: 2) — Damage, Fire, Attack }
    Adds 4 to 8 Fire damage to Attacks
    """

    private static func verifyGearQueries(record: (String, Bool, String) -> Void) {
        verifyAmulet(record: record)
        verifyShield(record: record)
        verifyMappedCategory(sample: "zh-real-rare-shield", category: "Targe", tradeCategory: "armour.targe", record: record)
        verifyMappedCategory(sample: "zh-real-rare-shield", category: "CrestShield", tradeCategory: "armour.crestshield", record: record)
        verifyMappedCategory(sample: "zh-real-rare-mace", category: "TrapTool", tradeCategory: "weapon.trap", record: record)
        verifyClipboardLabels(record: record)
        verifyWaystone(record: record)
    }

    private static func verifyWaystone(record: (String, Bool, String) -> Void) {
        let english = """
        Item Class: Waystones
        Rarity: Rare
        Chaos Remnant
        Waystone (Tier 15)
        --------
        Monster Level: 79
        Revives Available: 1 (augmented)
        Pack Size: +9% (augmented)
        Monster Rarity: +18% (augmented)
        Monster Effectiveness: +41% (augmented)
        Waystone Drop Chance: +70% (augmented)
        --------
        Item Level: 81
        --------
        { Prefix Modifier "Puncturing" (Tier: 1) }
        Monsters have 15(15-20)% chance to inflict Bleeding on Hit
        { Prefix Modifier "Fleeting" (Tier: 1) }
        Monsters have 10(10-15)% increased Attack, Cast and Movement Speed
        { Suffix Modifier "of Flames" (Tier: 1) }
        Area has patches of Ignited Ground
        { Suffix Modifier "of the Unwavering" (Tier: 1) }
        Monsters have 71(70-79)% increased Ailment Threshold
        Monsters have 60(60-69)% increased Stun Threshold
        { Suffix Modifier "of Obstruction" (Tier: 1) }
        Monsters take 26(26-30)% reduced Extra Damage from Critical Hits
        --------
        Can be used in a Map Device, allowing you to enter a Map. Waystones can only be used once.
        """
        let chinese = """
        物品種類: 換界石
        稀有度: 稀有
        混沌殘痕
        換界石（階級 15）
        --------
        怪物等級：79
        可用的復活數: 1 (augmented)
        怪群大小: +9% (augmented)
        怪物稀有度: +18% (augmented)
        怪物效能: +41% (augmented)
        換界石掉落機率: +70% (augmented)
        --------
        物品等級: 81
        --------
        { 前綴 "Puncturing"(階層：1) }
        怪物有15(15-20)%機率在擊中時引起流血
        { 前綴 "Fleeting"(階層：1) }
        怪物增加10(10-15)%攻擊、施放、移動速度
        { 後綴 "of Flames"(階層：1) }
        區域中有多個點燃地面
        { 後綴 "of the Unwavering"(階層：1) }
        增加71(70-79)%怪物異常狀態門檻
        增加60(60-69)%怪物的暈眩門檻
        { 後綴 "of Obstruction"(階層：1) }
        怪物遭暴擊時，減少26(26-30)%承受的額外傷害
        """
        for (label, text) in [("en", english), ("zh", chinese)] {
            switch ItemParser.parseClipboard(text) {
            case .failure(let error):
                let detail: String
                switch error {
                case .message(let message): detail = message
                }
                record("waystone-parse-\(label)", false, detail)
            case .success(let item):
                record(
                    "waystone-parse-\(label)",
                    item.mapTier == 15 && item.mapMonsterLevel == 79 && item.mapRevives == 1 && item.mapPackSize == 9 && item.mapMonsterRarity == 18 && item.mapEffectiveness == 41 && item.mapDropChance == 70 && item.itemLevel == 81,
                    "tier=\(item.mapTier.map(String.init) ?? "nil") ml=\(item.mapMonsterLevel.map(String.init) ?? "nil") pack=\(item.mapPackSize.map(String.init) ?? "nil") drop=\(item.mapDropChance.map(String.init) ?? "nil")"
                )
                let facts = ItemClipboardFacts.rows(from: item.rawText)
                let identities = Set(facts.compactMap { PropertyIdentity.id(for: $0.label) })
                record("waystone-facts-\(label)", ["monsterLevel", "revives", "packSize", "monsterRarity", "effectiveness", "dropChance"].allSatisfy(identities.contains), facts.map { "\($0.label)=\($0.value)" }.joined(separator: ","))
                let revived = facts.first { PropertyIdentity.id(for: $0.label) == "revives" }
                record("waystone-augmented-\(label)", revived?.value == "1", revived?.value ?? "missing")
                let refs = item.modifiers.flatMap { $0.stats.map(\.ref) }
                let expectedRefs = [
                    "Monsters have #% chance to inflict Bleeding on Hit",
                    "Monsters have #% increased Attack, Cast and Movement Speed",
                    "Area has patches of Ignited Ground",
                    "Monsters have #% increased Ailment Threshold",
                    "Monsters have #% increased Stun Threshold",
                    "Monsters take #% reduced Extra Damage from Critical Hits",
                ]
                record("waystone-mods-\(label)", expectedRefs.allSatisfy(refs.contains), refs.joined(separator: " | "))
                let query = queryObject(item, mode: .quick)
                let maps = (((query["filters"] as? [String: Any])?["map_filters"] as? [String: Any])?["filters"] as? [String: Any]) ?? [:]
                let tier = PriceJSON.int((maps["map_tier"] as? [String: Any])?["min"])
                let pack = PriceJSON.int((maps["map_packsize"] as? [String: Any])?["min"])
                record("waystone-query-\(label)", query["type"] == nil && categoryOption(query) == "map.waystone" && tier == 15 && pack == 8 && query["stats"] == nil, jsonText(query))
            }
        }
        let listing = TradeListing(
            id: "waystone-compare",
            name: "Haunted Determination",
            itemName: "Haunted Determination",
            baseType: "Waystone (Tier 15)",
            rarity: "Rare",
            itemLevel: 81,
            price: nil,
            account: nil,
            listed: nil,
            properties: [
                TradeListingFact(label: "Monster Level", value: "79"),
                TradeListingFact(label: "Revives Available", value: "0"),
                TradeListingFact(label: "Pack Size", value: "+17%"),
                TradeListingFact(label: "Monster Rarity", value: "+18%"),
                TradeListingFact(label: "Monster Effectiveness", value: "+41%"),
                TradeListingFact(label: "Waystone Drop Chance", value: "+85%"),
            ],
            requirements: [],
            modLines: []
        )
        if let item = parsedItem(english) {
            let previous = DisplayLanguage.previewOverride
            DisplayLanguage.previewOverride = .zhHant
            let rows = ItemCompare.rows(item: item, listing: listing, filters: [])
            let monster = rows.first { $0.identity == "monsterLevel" }
            let revives = rows.first { $0.identity == "revives" }
            let pack = rows.first { $0.identity == "packSize" }
            record("waystone-compare-labels", monster?.left?.text == "怪物等級" && monster?.right?.text == "怪物等級", "left=\(monster?.left?.text ?? "nil") right=\(monster?.right?.text ?? "nil")")
            record("waystone-compare-revives", revives?.direction == .leftBetter && revives?.left?.numeric == 1 && revives?.right?.numeric == 0, "dir=\(String(describing: revives?.direction))")
            record("waystone-compare-pack", pack?.direction == .rightBetter, "dir=\(String(describing: pack?.direction)) left=\(pack?.left?.value ?? "nil") right=\(pack?.right?.value ?? "nil")")
            DisplayLanguage.previewOverride = previous
        } else {
            record("waystone-compare-labels", false, "english waystone missing")
        }
    }

    private static func verifyAmulet(record: (String, Bool, String) -> Void) {
        guard let item = parsedSample("zh-real-rare-amulet", label: "amulet", record: record) else { return }
        record(
            "amulet-parse",
            item.category == "Amulet" && item.infoRef == "Gold Amulet" && item.itemLevel == 81,
            "category=\(item.category ?? "nil") base=\(item.infoRef) ilvl=\(item.itemLevel.map(String.init) ?? "nil")"
        )
        let quick = queryObject(item, mode: .quick)
        let loose = queryObject(item, mode: .loose)
        let exact = queryObject(item, mode: .exact)
        record("amulet-quick-omits-base", quick["type"] == nil, "type=\(quick["type"] ?? "nil")")
        record("amulet-loose-omits-base", loose["type"] == nil, "type=\(loose["type"] ?? "nil")")
        record("amulet-exact-keeps-base", exact["type"] as? String == "Gold Amulet", "type=\(exact["type"] ?? "nil")")
        record("amulet-category", categoryOption(quick) == "accessory.amulet", "category=\(categoryOption(quick) ?? "nil")")
        record("amulet-quick-omits-ilvl", typeFilter(quick, "ilvl") != nil, "ilvl=\(typeFilter(quick, "ilvl") ?? "nil")")
        record("amulet-exact-keeps-ilvl", typeFilter(exact, "ilvl") != nil, "ilvl=\(typeFilter(exact, "ilvl") ?? "nil")")
        let quickBuilt = TradeQueryBuilder.build(item: item, overrides: [:], weightedMode: "client", matchMode: .quick)
        let total = quickBuilt.filters.first(where: { $0.rowId == "pseudo.pseudo_total_resistance" })
        record("amulet-quick-resistance", total?.searchMin == 54 && total?.enabled == true, "min=\(total?.searchMin.map { String($0) } ?? "nil")")
        let resistanceRows = quickBuilt.filters.filter { TradeQueryBuilder.isResistance($0) }
        record("amulet-resistance-rows-independent", resistanceRows.count >= 2 && Set(resistanceRows.map(\.rowId)).count == resistanceRows.count && resistanceRows.allSatisfy { !$0.enabled }, resistanceRows.map { "\($0.rowId)=\($0.title)" }.joined(separator: ","))
        let high = TradeQueryBuilder.build(item: item, overrides: [:], weightedMode: "client", matchMode: .quick, highTierOnly: true)
        let highTotal = high.filters.first(where: { $0.rowId == "pseudo.pseudo_total_resistance" })
        let lightning = high.filters.first(where: { titleHas($0.title, zh: "閃電", en: "Lightning") })
        let fire = high.filters.first(where: { titleHas($0.title, zh: "火焰", en: "Fire") })
        record("amulet-high-tier-excludes-t3-resistance", lightning?.enabled == false && lightning?.detail == UIStrings.text(.excludedHighTier) && fire?.enabled == false && highTotal?.searchMin == 26, "lightning=\(lightning?.enabled ?? false) fire=\(fire?.enabled ?? false) total=\(highTotal?.searchMin.map { String($0) } ?? "nil")")
        if let lightningQuick = quickBuilt.filters.first(where: { titleHas($0.title, zh: "閃電", en: "Lightning") }) {
            let withLightning = TradeQueryBuilder.build(item: item, overrides: [lightningQuick.rowId: true], weightedMode: "client", matchMode: .quick)
            let keptFire = withLightning.filters.first(where: { titleHas($0.title, zh: "火焰", en: "Fire") })
            let keptLightning = withLightning.filters.first(where: { $0.rowId == lightningQuick.rowId })
            let reduced = withLightning.filters.first(where: { $0.rowId == "pseudo.pseudo_total_resistance" })
            let stats = ItemSearchQuery.statIds(in: withLightning.body)
            record("amulet-lightning-toggle-keeps-fire", keptLightning?.enabled == true && keptFire?.enabled == false && reduced?.searchMin == 54 && stats.contains("pseudo.pseudo_total_resistance") && stats.contains(lightningQuick.id), "fire=\(keptFire?.enabled ?? false) total=\(reduced?.searchMin.map { String($0) } ?? "nil") stats=\(stats.joined(separator: ","))")
        } else {
            record("amulet-lightning-toggle-keeps-fire", false, "lightning row missing")
        }
        let enabled = quickBuilt.filters.filter(\.enabled)
        let submitted = Set(ItemSearchQuery.statIds(in: quickBuilt.body))
        let enabledResistanceIds = resistanceRows.filter(\.enabled).map(\.id)
        let missingResistance = enabledResistanceIds.filter { !submitted.contains($0) }
        record(
            "amulet-visible-resistance-submitted",
            total?.enabled == true && submitted.contains("pseudo.pseudo_total_resistance") && enabledResistanceIds.isEmpty && resistanceRows.allSatisfy { !submitted.contains($0.id) },
            "missing=\(missingResistance.joined(separator: ",")) submitted=\(submitted.sorted().joined(separator: ","))"
        )
        record("amulet-quick-query", total?.searchMin == 54, jsonText(quick) + " enabled=\(enabled.map(\.title).joined(separator: ","))")
        record("amulet-item-resistance-total", ResistanceMath.itemTotal(item) == 64, "total=\(ResistanceMath.itemTotal(item).map { String($0) } ?? "nil")")
        record("amulet-search-resistance-total", ResistanceMath.searchTotal(item: item, filters: quickBuilt.filters) == 64, "total=\(ResistanceMath.searchTotal(item: item, filters: quickBuilt.filters).map { String($0) } ?? "nil")")
        let listing = TradeListing(
            id: "amulet-compare",
            name: "Gold Amulet",
            itemName: "",
            baseType: "Gold Amulet",
            rarity: "Rare",
            itemLevel: 80,
            price: nil,
            account: nil,
            listed: nil,
            properties: [],
            requirements: [],
            modLines: [
                TradeListingMod(text: "+20% to Fire Resistance", hash: "stat.explicit.stat_3372524247", tradeId: "explicit.stat_3372524247"),
                TradeListingMod(text: "+10% to all Elemental Resistances", hash: "stat.explicit.stat_2901986750", tradeId: "explicit.stat_2901986750"),
            ]
        )
        let compareRows = ItemCompare.rows(item: item, listing: listing, filters: quickBuilt.filters)
        let resistanceCompare = compareRows.first { $0.identity == "totalResistance" }
        record(
            "amulet-compare-total-resistance",
            ResistanceMath.listingTotal(listing) == 50
                && resistanceCompare?.left?.numeric == 64
                && resistanceCompare?.right?.numeric == 50
                && resistanceCompare?.direction == .leftBetter
                && resistanceCompare?.left?.bound == "+14",
            "listing=\(ResistanceMath.listingTotal(listing).map { String($0) } ?? "nil") left=\(resistanceCompare?.left?.numeric.map { String($0) } ?? "nil") right=\(resistanceCompare?.right?.numeric.map { String($0) } ?? "nil") dir=\(String(describing: resistanceCompare?.direction)) delta=\(resistanceCompare?.left?.bound ?? "nil")"
        )
        record(
            "chaos-pseudo-title-single-percent",
            UIStrings.text(.pseudoChaosResistanceTitle) == (DisplayLanguage.current == .english ? "+#% to Chaos Resistance" : "+#% 混沌抗性"),
            UIStrings.text(.pseudoChaosResistanceTitle)
        )
        record(
            "amulet-compare-keeps-resistance-lines",
            compareRows.contains { $0.left?.text.contains("閃電") == true || $0.left?.text.localizedCaseInsensitiveContains("Lightning") == true },
            compareRows.compactMap(\.left?.text).joined(separator: " | ")
        )
        let uniqueQuick = TradeQueryBuilder.build(item: item, overrides: [:], weightedMode: "client", matchMode: .quick)
        record("amulet-quick-still-omits-base", (uniqueQuick.body["query"] as? [String: Any])?["type"] == nil, "rare amulet")

        if let armour = parsedSample("en-rare-armour-advanced", label: "armour-advanced", record: record) {
            let high = TradeQueryBuilder.build(item: armour, overrides: [:], weightedMode: "client", matchMode: .quick, highTierOnly: true)
            let highTotal = high.filters.first(where: { $0.rowId == "pseudo.pseudo_total_resistance" })
            record(
                "armour-high-tier-all-resistances-excluded",
                ResistanceMath.itemTotal(armour) == 30
                    && ResistanceMath.searchTotal(item: armour, filters: high.filters) == 0
                    && highTotal?.enabled == false,
                "item=\(ResistanceMath.itemTotal(armour).map { String($0) } ?? "nil") search=\(ResistanceMath.searchTotal(item: armour, filters: high.filters).map { String($0) } ?? "nil") enabled=\(highTotal?.enabled ?? false)"
            )
        }
        if let sample = Phase3Verifier.loadSample("zh-real-rare-amulet") {
            let runeClipboard = sample + "\n--------\n+12(10-12)%冰冷抗性 (rune)\n"
            switch ItemParser.parseClipboard(runeClipboard) {
            case .success(let runeItem):
                let built = TradeQueryBuilder.build(item: runeItem, overrides: [:], weightedMode: "client", matchMode: .quick)
                let total = built.filters.first(where: { $0.rowId == "pseudo.pseudo_total_resistance" })
                let runeRows = built.filters.filter { row in
                    guard TradeQueryBuilder.isResistance(row), let index = row.modifierIndex else { return false }
                    let type = runeItem.modifiers[index].type
                    return type == "rune" || type == "added-rune"
                }
                record(
                    "rune-resistance-excluded-from-total",
                    !runeRows.isEmpty
                        && ResistanceMath.itemTotal(runeItem) == 64
                        && ResistanceMath.searchTotal(item: runeItem, filters: built.filters) == 64
                        && total?.searchMin == 54,
                    "runes=\(runeRows.count) item=\(ResistanceMath.itemTotal(runeItem).map { String($0) } ?? "nil") search=\(ResistanceMath.searchTotal(item: runeItem, filters: built.filters).map { String($0) } ?? "nil") min=\(total?.searchMin.map { String($0) } ?? "nil") mods=\(runeItem.modifiers.map { "\($0.type):\($0.stats.map(\.ref).joined(separator: "/"))" }.joined(separator: ","))"
                )
            case .failure:
                record("rune-resistance-excluded-from-total", false, "rune clipboard parse failed")
            }
        } else {
            record("rune-resistance-excluded-from-total", false, "missing amulet sample")
        }
    }

    private static func verifyShield(record: (String, Bool, String) -> Void) {
        guard let item = parsedSample("zh-real-rare-shield", label: "shield", record: record) else { return }
        record(
            "shield-parse",
            item.category == "Shield" && item.infoRef == "Tawhoan Tower Shield" && item.armourAR == 1647,
            "category=\(item.category ?? "nil") base=\(item.infoRef) ar=\(item.armourAR.map(String.init) ?? "nil")"
        )
        let facts = ItemClipboardFacts.rows(from: item.rawText)
        let labels = Set(facts.map(\.label))
        record("shield-facts-armour", labels.contains("護甲值"), facts.map { "\($0.label)=\($0.value)" }.joined(separator: ","))
        record("shield-facts-block", labels.contains("格擋機率"), facts.map { "\($0.label)=\($0.value)" }.joined(separator: ","))
        let quick = queryObject(item, mode: .quick)
        record("shield-quick-omits-base", quick["type"] == nil, "type=\(quick["type"] ?? "nil")")
        record("shield-category", categoryOption(quick) == "armour.shield", "category=\(categoryOption(quick) ?? "nil")")
        record("shield-quality-20-omitted", typeFilter(quick, "quality") != nil, "quality=\(typeFilter(quick, "quality") ?? "nil")")
        let exact = queryObject(item, mode: .exact)
        record("shield-exact-keeps-quality", typeFilter(exact, "quality") != nil, "quality=\(typeFilter(exact, "quality") ?? "nil")")
        let built = TradeQueryBuilder.build(item: item, overrides: [:], weightedMode: "client", matchMode: .quick)
        let armourRow = built.filters.first(where: { $0.rowId == "equipment.ar" })
        record("shield-armour-visible", armourRow?.enabled == true && armourRow?.effectiveValue == 1647 && armourRow?.searchMin == 1400, "enabled=\(armourRow?.enabled ?? false) value=\(armourRow?.effectiveValue.map { String($0) } ?? "nil") min=\(armourRow?.searchMin.map { String($0) } ?? "nil")")
        let withoutArmour = TradeQueryBuilder.build(item: item, overrides: ["equipment.ar": false], weightedMode: "client", matchMode: .quick)
        let armourFilter = (((withoutArmour.body["query"] as? [String: Any])?["filters"] as? [String: Any])?["equipment_filters"] as? [String: Any])?["filters"] as? [String: Any]
        record("shield-armour-removable", armourFilter?["ar"] == nil, "ar=\(armourFilter?["ar"] ?? "nil")")
        let stunRows = built.filters.filter { titleHas($0.title, zh: "暈眩門檻", en: "Stun Threshold") }
        let stunIds = Set(stunRows.map(\.rowId))
        record("shield-stun-row-ids", stunRows.count >= 2 && stunIds.count == stunRows.count, stunRows.map { "\($0.rowId)=\($0.id)" }.joined(separator: ","))
        if let t3 = stunRows.first(where: { $0.title.contains("201") }), let t2 = stunRows.first(where: { $0.title.contains("85") }) {
            let toggled = TradeQueryBuilder.build(item: item, overrides: [t3.rowId: false], weightedMode: "client", matchMode: .quick)
            let t2After = toggled.filters.first(where: { $0.rowId == t2.rowId })
            let t3After = toggled.filters.first(where: { $0.rowId == t3.rowId })
            record("shield-stun-toggle-independent", t2After?.enabled == true && t3After?.enabled == false, "t2=\(t2After?.enabled ?? false) t3=\(t3After?.enabled ?? false)")
        } else {
            record("shield-stun-toggle-independent", false, "stun rows missing")
        }
    }

    private static func verifyMappedCategory(sample: String, category: String, tradeCategory: String, record: (String, Bool, String) -> Void) {
        guard var item = parsedSample(sample, label: category, record: record) else { return }
        item.category = category
        let quick = queryObject(item, mode: .quick)
        record("\(category)-omits-base", quick["type"] == nil, "type=\(quick["type"] ?? "nil")")
        record("\(category)-category", categoryOption(quick) == tradeCategory, "category=\(categoryOption(quick) ?? "nil")")
    }

    private static func verifyClipboardLabels(record: (String, Bool, String) -> Void) {
        let english = """
        Armour: 1647
        Block chance: 26%
        Evasion Rating: 12
        Energy Shield: 20
        Runic Ward: 8
        Physical Damage: 10-20
        Critical Hit Chance: 5%
        Attacks per Second: 1.20
        """
        let labels = Set(ItemClipboardFacts.rows(from: english).map(\.label))
        let needed = ["Armour", "Block chance", "Evasion Rating", "Energy Shield", "Runic Ward", "Physical Damage", "Critical Hit Chance", "Attacks per Second"]
        record("english-defence-labels", needed.allSatisfy(labels.contains), labels.sorted().joined(separator: ","))
        let chinese = """
        護甲值: 1647
        格擋機率: 26%
        閃避值: 12
        能量護盾: 20
        保護: 8
        物理傷害: 10 到 20
        暴擊率: 5%
        每秒攻擊次數: 1.20
        """
        let zhLabels = Set(ItemClipboardFacts.rows(from: chinese).map(\.label))
        let zhNeeded = ["護甲值", "格擋機率", "閃避值", "能量護盾", "保護", "物理傷害", "暴擊率", "每秒攻擊次數"]
        record("chinese-defence-labels", zhNeeded.allSatisfy(zhLabels.contains), zhLabels.sorted().joined(separator: ","))
    }

    private static func verifyAutocomplete(record: (String, Bool, String) -> Void) {
        let chinese = ItemNameIndex.shared.suggest("帝金")
        record("autocomplete-zh", chinese.contains(where: { $0.enName == "Gold Amulet" && $0.zhName == "帝金護身符" }), chinese.map(\.displayTitle).joined(separator: " | "))
        let english = ItemNameIndex.shared.suggest("Gold Amu")
        record("autocomplete-en", english.contains(where: { $0.enName == "Gold Amulet" }) && english.allSatisfy { TextMatch.contains("Gold Amu", in: $0.enName) || TextMatch.contains("Gold Amu", in: $0.zhName) || $0.matchNames.contains(where: { TextMatch.contains("Gold Amu", in: $0) }) }, english.map(\.displayName).joined(separator: " | "))
        record("autocomplete-en-current-language", english.filter { $0.enName == "Gold Amulet" }.allSatisfy { DisplayLanguage.current == .english ? $0.displayName.localizedCaseInsensitiveContains("Gold Amu") : $0.displayName.contains("帝金") }, english.map(\.displayName).joined(separator: " | "))
        let shield = ItemNameIndex.shared.suggest("塔赫亞塔")
        record("autocomplete-shield", shield.contains(where: { $0.enName == "Tawhoan Tower Shield" }), shield.map(\.displayTitle).joined(separator: " | "))
        record("autocomplete-partial-unresolved", ItemNameIndex.shared.resolvedSelection(text: "Gold Amu", selected: nil) == nil, "partial Gold Amu")
        let short = ItemNameIndex.shared.suggest("項")
        if DisplayLanguage.current == .english {
            record("autocomplete-contains-xiang", !short.isEmpty && short.allSatisfy { !$0.displayName.contains("項") }, short.map(\.displayName).joined(separator: " | "))
        } else {
            record("autocomplete-contains-xiang", short.contains(where: { $0.displayName.contains("項") }) && short.allSatisfy { $0.displayName.contains("項") }, short.map(\.displayName).joined(separator: " | "))
        }
        let variant = ItemNameIndex.shared.suggest("項鏈")
        record("autocomplete-no-variant-lian", !variant.contains(where: { $0.displayName.contains("項鍊") && !$0.displayName.contains("項鏈") }), variant.map(\.displayName).joined(separator: " | "))
        if let gold = ItemNameIndex.shared.exactMatch("帝金護身符") {
            let currentOK = DisplayLanguage.current == .english
                ? gold.displayTitle == gold.enName && !gold.displayTitle.contains(gold.zhName)
                : gold.displayTitle == gold.zhName && !gold.displayTitle.contains(gold.enName)
            record("autocomplete-current-language", currentOK, gold.displayTitle)
            record("autocomplete-locked-selection", ItemNameIndex.shared.resolvedSelection(text: "別的名字", selected: gold)?.enName == "Gold Amulet", "locked")
        } else {
            record("autocomplete-current-language", false, "exact Gold Amulet missing")
        }
        if let selected = ItemNameIndex.shared.exactMatch("帝金護身符") {
            let body = ItemSearchQuery.body(selection: selected, filters: ItemSearchFilters())
            record("search-uses-exact-english", ItemSearchQuery.tradeName(in: body) == "Gold Amulet", ItemSearchQuery.tradeName(in: body) ?? "nil")
            let query = body["query"] as? [String: Any] ?? [:]
            record("search-does-not-send-partial", query["type"] as? String != "帝金" && query["type"] as? String != "Gold Amu", "type=\(query["type"] ?? "nil")")
        } else {
            record("search-uses-exact-english", false, "exact Gold Amulet missing")
        }
        record("search-category-list", TradeCategoryCatalog.options.contains(where: { $0.id == "weapon.bow" }) && TradeCategoryCatalog.options.contains(where: { $0.id == "weapon.crossbow" }) && TradeCategoryCatalog.options.count >= 60, "count=\(TradeCategoryCatalog.options.count)")
        if let life = StatNameIndex.shared.suggest("最大生命").first {
            var filters = ItemSearchFilters()
            filters.category = "weapon.onemace"
            filters.equipment["ar"] = (200, nil)
            filters.stats = [ItemSearchStatFilter(tradeId: life.tradeId, title: life.displayText, min: 80, max: nil)]
            let body = ItemSearchQuery.body(filters: filters)
            let query = body["query"] as? [String: Any] ?? [:]
            let category = (((query["filters"] as? [String: Any])?["type_filters"] as? [String: Any])?["filters"] as? [String: Any])?["category"] as? [String: Any]
            let armour = (((query["filters"] as? [String: Any])?["equipment_filters"] as? [String: Any])?["filters"] as? [String: Any])?["ar"] as? [String: Any]
            record("search-stat-and-category", category?["option"] as? String == "weapon.onemace" && ItemSearchQuery.statIds(in: body).contains(life.tradeId) && PriceJSON.int(armour?["min"]) == 200, "stat=\(life.tradeId) category=\(category?["option"] ?? "nil")")
            record("search-stat-current-language", !life.displayText.contains("maximum Life") || DisplayLanguage.current == .english, life.displayText)
        } else {
            record("search-stat-and-category", false, "life stat missing")
        }
        record("match-mode-widening", PriceMatchMode.quick.lowerPercent == 15 && PriceMatchMode.loose.lowerPercent == 15 && PriceMatchMode.exact.lowerPercent == 0, "quick=\(PriceMatchMode.quick.lowerPercent) loose=\(PriceMatchMode.loose.lowerPercent)")
        let compact = ItemNameIndex.shared.suggest("限制之令毒蛇便帽")
        let spaced = ItemNameIndex.shared.suggest("限制之令 毒蛇便帽")
        let unique = spaced.first(where: { $0.enName == "Constricting Command" || $0.zhName == "限制之令" || $0.displayName.contains("限制之令") || $0.displayName.localizedCaseInsensitiveContains("Constricting Command") })
        record("unique-requires-space", unique != nil && !compact.contains(where: { $0.enName == "Constricting Command" }), "compact=\(compact.map(\.displayName).joined(separator: " | ")) spaced=\(spaced.map(\.displayName).joined(separator: " | "))")
        if let unique {
            let body = ItemSearchQuery.body(selection: unique, filters: ItemSearchFilters())
            let query = body["query"] as? [String: Any] ?? [:]
            record("unique-search-name-and-base", query["name"] as? String == "Constricting Command" && query["type"] as? String == "Viper Cap", "name=\(query["name"] ?? "nil") type=\(query["type"] ?? "nil")")
            let uniqueLanguageOK = DisplayLanguage.current == .english
                ? unique.displayName.localizedCaseInsensitiveContains("Constricting")
                : !unique.displayName.contains("Constricting") && !unique.displayName.contains("Viper")
            record("unique-display-language", uniqueLanguageOK, unique.displayName)
        } else {
            record("unique-search-name-and-base", false, "unique missing")
        }
        let plague = ItemNameIndex.shared.suggest("疫源", limit: 40)
        let unrelated = ["瘟疫", "染疫齊射", "爆裂瘟疫", "病疫之難"]
        let officialHasPlagueSource = ItemNameIndex.shared.officialCount > 0 && !ItemNameIndex.shared.suggest("瘟疫", limit: 40).isEmpty
        let plagueDisplayOK = DisplayLanguage.current == .english
            ? plague.allSatisfy { !$0.displayName.contains("疫源") || $0.zhName.contains("疫源") }
            : plague.allSatisfy { $0.displayName.contains("疫源") }
        record(
            "autocomplete-plague-source",
            officialHasPlagueSource
                && plagueDisplayOK
                && !plague.contains(where: { item in unrelated.contains(where: { item.displayName.contains($0) || item.zhName.contains($0) }) }),
            "matches=\(plague.map(\.displayName).joined(separator: " | ")) plague=\(ItemNameIndex.shared.suggest("瘟疫", limit: 8).map(\.displayName).joined(separator: " | "))"
        )
        let missingNames = ["熔火信條 板甲腰帶", "赦免宣言 拋光護手", "艾許特拉之路 戒指", "符鍛排列輕盾"]
        let missingFound = missingNames.map { name in (name, ItemNameIndex.shared.suggestion(displayName: name)) }
        record("official-missing-items", missingFound.allSatisfy { $0.1 != nil } && ItemNameIndex.shared.officialCount == 4516, "count=\(ItemNameIndex.shared.officialCount) " + missingFound.map { "\($0.0)=\($0.1?.enName ?? "nil")" }.joined(separator: ","))
        let plagueFinger = ItemNameIndex.shared.suggest("瘟疫之指", limit: 20)
        let plagueFingerNames = plagueFinger.map(\.displayName)
        let legacyMarker = DisplayLanguage.current == .english ? "Legacy" : "舊版"
        record(
            "legacy-display-discriminator",
            plagueFinger.contains(where: { $0.legacy && $0.displayName.contains(legacyMarker) })
                && Set(plagueFingerNames).count == plagueFingerNames.count,
            plagueFinger.map { "\($0.displayName) legacy=\($0.legacy)" }.joined(separator: " | ")
        )
        if let legacy = ItemNameIndex.shared.suggestion(displayName: "限制之令 符煉毒蛇便帽 (舊版)") {
            let body = ItemSearchQuery.body(selection: legacy, filters: ItemSearchFilters())
            record("legacy-discriminator", legacy.legacy && ItemSearchQuery.tradeDiscriminator(in: body) == "legacy" && ItemSearchQuery.tradeName(in: body) == legacy.enName, "legacy=\(legacy.legacy) disc=\(ItemSearchQuery.tradeDiscriminator(in: body) ?? "nil") name=\(ItemSearchQuery.tradeName(in: body) ?? "nil")")
        } else {
            record("legacy-discriminator", false, "legacy unique missing")
        }
        let spirit = StatNameIndex.shared.suggest("精魂", group: "explicit", limit: 8).map(\.displayText)
        let armourLabels = StatNameIndex.shared.suggest("護甲值", group: "explicit", limit: 8).map(\.displayText)
        let shieldLabels = StatNameIndex.shared.suggest("最大能量護盾", group: "explicit", limit: 8).map(\.displayText)
        record("stat-labels-distinguished", Set(spirit).count == spirit.count && spirit.count >= 2 && Set(armourLabels).count == armourLabels.count && Set(shieldLabels).count == shieldLabels.count, "spirit=\(spirit.joined(separator: " | ")) armour=\(armourLabels.joined(separator: " | "))")
        let allLabels = StatNameIndex.shared.allDisplayTexts()
        let collided = Dictionary(grouping: allLabels, by: { $0 }).filter { $0.value.count > 1 }.keys.sorted()
        record("stat-labels-unique", collided.isEmpty && !allLabels.contains(where: { $0.contains(" · utes") || $0.contains(" · bolt") }), collided.prefix(8).joined(separator: " | "))
        record("reject-huge-number", SearchNumber.parse("1e20") == nil && SearchNumber.invalidReason(minText: "1e20", maxText: "") != nil, SearchNumber.invalidReason(minText: "1e20", maxText: "") ?? "nil")
        record("reject-inverted-range", SearchNumber.invalidReason(minText: "9", maxText: "3") != nil, SearchNumber.invalidReason(minText: "9", maxText: "3") ?? "nil")
        var official = ItemSearchFilters()
        official.status = "any"
        official.requirements["lvl"] = (60, nil)
        official.map["map_tier"] = (15, nil)
        official.miscFlags["corrupted"] = "true"
        official.seller = "seller"
        official.collapse = "true"
        official.listed = "1day"
        official.saleType = "priced_with_info"
        official.feeMin = 10
        official.priceMin = 1
        official.priceCurrency = "exalted"
        let officialBody = ItemSearchQuery.body(filters: official)
        let officialQuery = officialBody["query"] as? [String: Any] ?? [:]
        let officialFilters = officialQuery["filters"] as? [String: Any] ?? [:]
        let req = ((officialFilters["req_filters"] as? [String: Any])?["filters"] as? [String: Any])?["lvl"] as? [String: Any]
        let tier = ((officialFilters["map_filters"] as? [String: Any])?["filters"] as? [String: Any])?["map_tier"] as? [String: Any]
        let corrupted = ((officialFilters["misc_filters"] as? [String: Any])?["filters"] as? [String: Any])?["corrupted"] as? [String: Any]
        let trade = (officialFilters["trade_filters"] as? [String: Any])?["filters"] as? [String: Any]
        record("official-filter-groups", (officialQuery["status"] as? [String: Any])?["option"] as? String == "any" && PriceJSON.int(req?["min"]) == 60 && PriceJSON.int(tier?["min"]) == 15 && corrupted?["option"] as? String == "true" && (trade?["account"] as? [String: Any])?["input"] as? String == "seller" && (trade?["collapse"] as? [String: Any])?["option"] as? String == "true", jsonText(officialQuery))
        var grouped = ItemSearchFilters()
        grouped.statGroups = [
            ItemSearchStatGroup(kind: .and, stats: [ItemSearchStatFilter(tradeId: "explicit.stat_3299347043", title: "life", min: 80, max: nil)]),
            ItemSearchStatGroup(kind: .not, stats: [ItemSearchStatFilter(tradeId: "explicit.stat_3372524247", title: "fire", min: 10, max: nil)]),
            ItemSearchStatGroup(kind: .count, min: 2, stats: [
                ItemSearchStatFilter(tradeId: "explicit.stat_4220027924", title: "cold", min: nil, max: nil),
                ItemSearchStatFilter(tradeId: "explicit.stat_1671376347", title: "lightning", min: nil, max: nil),
            ]),
            ItemSearchStatGroup(kind: .weight, min: 30, stats: [
                ItemSearchStatFilter(tradeId: "explicit.stat_3299347043", title: "life", min: 1, max: nil, weight: 2),
            ]),
        ]
        let groupedBody = ItemSearchQuery.body(filters: grouped)
        let groupedTypes = ItemSearchQuery.statGroups(in: groupedBody).compactMap { $0["type"] as? String }
        record("stat-groups-query", groupedTypes.contains("and") && groupedTypes.contains("not") && groupedTypes.contains("count") && groupedTypes.contains("weight"), groupedTypes.joined(separator: ","))
        record("safe-huge-number", SafeNumber.display(1e20) != "" && ItemCheckStyle.format(1e20) == SafeNumber.display(1e20) && PriceFormat.amount(-1e20).isEmpty == false, ItemCheckStyle.format(1e20))
        if let sample = Phase3Verifier.loadSample("zh-real-rare-amulet") {
            let huge = sample.replacingOccurrences(of: "+107(100-119)最大生命", with: "+100000000000000000000(100-119)最大生命")
            switch ItemParser.parseClipboard(huge) {
            case .success(let item):
                let rendered = item.modifiers.flatMap(\.stats).map { ItemCheckStyle.statText($0) }.joined(separator: " | ")
                let rows = TradeQueryBuilder.filterRows(for: item, matchMode: .quick)
                record("huge-modifier-display", !rendered.isEmpty && rows.contains(where: { titleHas($0.title, zh: "生命", en: "Life") }), rendered)
            case .failure:
                record("huge-modifier-display", false, "parse failed")
            }
        } else {
            record("huge-modifier-display", false, "missing amulet sample")
        }
        record("category-helmet-no-block", !SearchApplicability.equipmentKeys(for: "armour.helmet").contains("block") && SearchApplicability.equipmentKeys(for: "weapon.sceptre").contains("spirit") && !SearchApplicability.equipmentKeys(for: "weapon.bow").contains("reload_time") && SearchApplicability.equipmentKeys(for: "weapon.crossbow").contains("reload_time") && !SearchApplicability.miscNumberKeys(for: "armour.helmet").contains("gem_level"), "helmet=\(SearchApplicability.equipmentKeys(for: "armour.helmet").sorted())")
        record("resistance-multiplier", ResistanceMath.contribution(tradeId: "explicit.stat_2901986750", minimum: 10) == 30 && ResistanceMath.contribution(tradeId: "explicit.stat_2915988346", minimum: 10) == 20, "all=\(ResistanceMath.contribution(tradeId: "explicit.stat_2901986750", minimum: 10)) dual=\(ResistanceMath.contribution(tradeId: "explicit.stat_2915988346", minimum: 10))")
        let expectedStatus = DisplayLanguage.current == .english ? "Status" : "狀態"
        record("status-label", OfficialTradeData.filterText(group: "status_filters", id: "status") == nil && UIStrings.text(.statusFilter) == expectedStatus, UIStrings.text(.statusFilter))
        if let ringText = Phase3Verifier.loadSample("zh-magic-ring"), case .success(let ring) = ItemParser.parseClipboard(ringText) {
            let chineseBase = ring.baseType.flatMap { $0 == ring.infoRef ? nil : $0 } ?? (try? ParserDataStore.shared.languageData("cmn-Hant"))?.items.first(where: { $0.refName == ring.infoRef })?.name
            record("magic-ring-chinese-base", chineseBase == "金光戒指" || ring.baseType == "金光戒指", "base=\(ring.baseType ?? "nil") info=\(ring.infoRef) resolved=\(chineseBase ?? "nil")")
        } else {
            record("magic-ring-chinese-base", false, "magic ring sample missing")
        }
    }

    private static func verifyBilingual(record: (String, Bool, String) -> Void) {
        let previous = DisplayLanguage.previewOverride
        defer {
            DisplayLanguage.previewOverride = previous
            StatNameIndex.shared.reload()
        }
        for language in [DisplayLanguage.zhHant, DisplayLanguage.english] {
            DisplayLanguage.previewOverride = language
            StatNameIndex.shared.reload()
            let tag = language == .english ? "en" : "zh"
            record("status-label-\(tag)", UIStrings.text(.statusFilter) == (language == .english ? "Status" : "狀態"), UIStrings.text(.statusFilter))
            record("threshold-label-\(tag)", UIStrings.text(.groupThreshold) == (language == .english ? "Threshold" : "門檻"), UIStrings.text(.groupThreshold))
            record("price-idle-\(tag)", UIStrings.text(.priceIdle) == (language == .english ? "No price check yet." : "尚未查價。"), UIStrings.text(.priceIdle))

            if let skill = try? ParserDataStore.shared.languageData("cmn-Hant"),
               let stat = skill.stat(ref: "# to Level of all # Skills"),
               let blink = stat.matchers.first(where: { $0.value == 3 }) {
                let roll = ParsedRoll(
                    unscalable: false,
                    legacy: false,
                    dp: false,
                    value: 2,
                    min: 2,
                    max: 2,
                    option: 3,
                    hasRange: false,
                    parts: [ParsedRollPart(value: 2, min: nil, max: nil)]
                )
                let line = ParsedStatLine(ref: stat.ref, matcher: blink.string, roll: roll, tradeIds: stat.tradeIds)
                let text = ItemTranslator.displayedStat(line, clipboardLanguage: "cmn-Hant")
                let ok = language == .english
                    ? text.localizedCaseInsensitiveContains("Blink") && !text.localizedCaseInsensitiveContains("Arc")
                    : text.contains("閃現") && !text.contains("電弧")
                record("blink-skill-\(tag)", ok, text)
            } else {
                record("blink-skill-\(tag)", false, "skill matcher missing")
            }

            let lostText = displayedParsed(negativeClipboard("你格擋時失去5生命 (enchant)"), refContains: "Life gained when you Block")
            let gainedText = displayedParsed(negativeClipboard("你格擋時獲得5生命 (enchant)"), refContains: "Life gained when you Block")
            let lostOK = !lostText.hasPrefix("missing") && !lostText.hasPrefix("parse-failed") && (language == .english ? lostText.localizedCaseInsensitiveContains("Lose") && lostText.contains("5") && !lostText.contains("-5") : lostText.contains("失去") && lostText.contains("5") && !lostText.contains("-5"))
            let gainedOK = !gainedText.hasPrefix("missing") && !gainedText.hasPrefix("parse-failed") && (language == .english ? gainedText.localizedCaseInsensitiveContains("gained") && !gainedText.localizedCaseInsensitiveContains("Lose") : gainedText.contains("獲得") && !gainedText.contains("失去"))
            record("polarity-lost-\(tag)", lostOK, lostText)
            record("polarity-gained-\(tag)", gainedOK, gainedText)

            let gold = ItemNameIndex.shared.suggest(language == .english ? "Gold Amu" : "帝金")
            let goldOK = gold.contains(where: { $0.enName == "Gold Amulet" }) && gold.allSatisfy { suggestion in
                language == .english ? !suggestion.displayName.contains("帝金") : !suggestion.displayName.localizedCaseInsensitiveContains("Gold Amulet")
            }
            record("suggestions-current-language-\(tag)", goldOK, gold.map(\.displayName).joined(separator: " | "))

            let crossLanguage = ItemNameIndex.shared.suggest(language == .english ? "帝金" : "Gold Amu")
            record(
                "suggestions-cross-language-query-\(tag)",
                crossLanguage.contains(where: { $0.enName == "Gold Amulet" }) && crossLanguage.allSatisfy { suggestion in
                    language == .english ? !suggestion.displayName.contains("帝金") : !suggestion.displayName.localizedCaseInsensitiveContains("Gold Amulet")
                },
                crossLanguage.map(\.displayName).joined(separator: " | ")
            )

            let stats = StatNameIndex.shared.suggest(language == .english ? "maximum Life" : "最大生命", limit: 12)
            let statsOK = !stats.isEmpty && stats.allSatisfy { suggestion in
                suggestion.isDisplayable
                    && !suggestion.displayText.contains(suggestion.tradeId)
                    && (language == .english
                        ? suggestion.displayText.range(of: #"[\u4e00-\u9fff]"#, options: .regularExpression) == nil
                        : suggestion.displayText.range(of: #"[A-Za-z]{4,}"#, options: .regularExpression) == nil || suggestion.displayText.contains("生命"))
            }
            record("stat-suggestions-current-language-\(tag)", statsOK, stats.map(\.displayText).joined(separator: " | "))

            let legacyQuery = language == .english ? "Constricting Command" : "限制之令"
            let legacyHits = ItemNameIndex.shared.suggest(legacyQuery, limit: 20)
            let marker = language == .english ? "(Legacy)" : "(舊版)"
            let legacyOK = legacyHits.contains(where: { $0.legacy && $0.displayName.contains(marker) })
                && legacyHits.filter(\.legacy).allSatisfy { $0.displayName.contains(marker) }
                && Set(legacyHits.map(\.displayName)).count == legacyHits.map(\.displayName).count
            record("legacy-marker-\(tag)", legacyOK, legacyHits.map(\.displayName).joined(separator: " | "))

            let pasted = """
            物品種類: 十字弓
            稀有度: 傳奇
            破門者
            堅固十字弓
            """
            switch ItemParser.parseClipboard(pasted) {
            case .success(let item):
                let displayed = ItemTranslator.displayedItemName(item)
                let ok = item.infoRef == "Gatecrasher" && item.baseType == "堅固十字弓" && item.name == "破門者"
                    && (language == .english ? displayed == "Gatecrasher" : displayed == "破門者")
                record("parse-gatecrasher-\(tag)", ok, "\(item.name) \(item.infoRef) display=\(displayed)")
            case .failure:
                record("parse-gatecrasher-\(tag)", false, "item.unknown")
            }
        }
    }

    private static func titleHas(_ title: String, zh: String, en: String) -> Bool {
        title.contains(zh) || title.localizedCaseInsensitiveContains(en)
    }

    private static func titleLooksAdded(_ title: String) -> Bool {
        title.contains("附加") || title.localizedCaseInsensitiveContains("Adds")
    }

    private static func rareShieldClipboard(_ modifier: String) -> String {
        let base = Phase3Verifier.loadSample("zh-real-rare-shield") ?? ""
        return base + "\n" + modifier + "\n"
    }

    private static func negativeClipboard(_ modifier: String) -> String {
        """
        物品種類: 塔盾
        稀有度: 稀有
        心靈 榮耀之紋
        塔赫亞塔盾
        --------
        物品等級: 80
        --------
        \(modifier)
        """
    }

    private static func displayedParsed(_ text: String, refContains: String) -> String {
        displayedAppended(text, refContains: refContains)
    }

    private static func rareAmuletClipboard(_ modifier: String) -> String {
        let base = Phase3Verifier.loadSample("zh-real-rare-amulet") ?? ""
        return base + "\n" + modifier + "\n"
    }

    private static func displayedAppended(_ text: String, refContains: String) -> String {
        switch ItemParser.parseClipboard(text) {
        case .success(let item):
            guard let stat = item.modifiers.flatMap(\.stats).first(where: { $0.ref.localizedCaseInsensitiveContains(refContains) }) else {
                return "missing \(refContains); unknown=\(item.unknownModifiers.map(\.text).joined(separator: ","))"
            }
            return ItemTranslator.displayedStat(stat, clipboardLanguage: item.language)
        case .failure(let error):
            switch error {
            case .message(let message): return "parse-failed \(message)"
            }
        }
    }

    private static func verifyReviewFindings(item: ParsedItemResult, record: (String, Bool, String) -> Void) {
        let facts = ItemClipboardFacts.rows(from: item.rawText)
        let physical = facts.first(where: { $0.label == "物理傷害" })?.value ?? ""
        let cold = facts.first(where: { $0.label == "冰冷傷害" })?.value ?? ""
        let shownPhysical = ItemClipboardFacts.displayedValue(physical)
        let shownCold = ItemClipboardFacts.displayedValue(cold)
        if DisplayLanguage.current == .english {
            record("range-wording-physical", shownPhysical.contains("69 to 106") && !shownPhysical.contains("到") && !shownPhysical.contains("至"), shownPhysical)
            record("range-wording-cold", shownCold.contains("52 to 63") && !shownCold.contains("到") && !shownCold.contains("至"), shownCold)
        } else {
            record("range-wording-physical", shownPhysical.contains("69 到 106") || shownPhysical.contains("69到106"), shownPhysical)
            record("range-wording-cold", shownCold.contains("52 到 63") || shownCold.contains("52到63"), shownCold)
        }

        let lost = displayedParsed(negativeClipboard("你格擋時失去5生命 (enchant)"), refContains: "Life gained when you Block")
        let mana = displayedParsed(negativeClipboard("你格擋時失去5魔力 (enchant)"), refContains: "Mana gained when you Block")
        let curse = displayedParsed(negativeClipboard("{ 後綴 \"測試\"(階層：1) }\n詛咒啟動速度減緩10%"), refContains: "Curse Activation")
        let lostOK = !lost.hasPrefix("missing") && !lost.hasPrefix("parse-failed") && lost.contains("5") && !lost.contains("-5") && (DisplayLanguage.current == .english ? lost.localizedCaseInsensitiveContains("Lose") : lost.contains("失去"))
        let manaOK = !mana.hasPrefix("missing") && !mana.hasPrefix("parse-failed") && mana.contains("5") && !mana.contains("-5") && (DisplayLanguage.current == .english ? mana.localizedCaseInsensitiveContains("Lose") : mana.contains("失去"))
        let curseOK = !curse.hasPrefix("missing") && !curse.hasPrefix("parse-failed") && curse.contains("10") && !curse.contains("-10") && (DisplayLanguage.current == .english ? curse.localizedCaseInsensitiveContains("slower") : curse.contains("減緩"))
        record("parsed-lose-life", lostOK, lost)
        record("parsed-lose-mana", manaOK, mana)
        record("parsed-curse-slower", curseOK, curse)

        let blink = parsedItem(rareAmuletClipboard("全部閃現技能+2等級"))
        let arc = parsedItem(rareAmuletClipboard("全部電弧技能+2等級"))
        if let blink, let arc {
            let blinkIds = ItemSearchQuery.statIds(in: TradeQueryBuilder.build(item: blink, overrides: [:], weightedMode: "client", matchMode: .exact).body)
            let arcIds = ItemSearchQuery.statIds(in: TradeQueryBuilder.build(item: arc, overrides: [:], weightedMode: "client", matchMode: .exact).body)
            record("blink-arc-query-distinct", blinkIds.contains(where: { $0.contains("stat_448592698|3") }) && arcIds.contains(where: { $0.contains("stat_448592698|98") }) && Set(blinkIds) != Set(arcIds), "blink=\(blinkIds.joined(separator: ",")) arc=\(arcIds.joined(separator: ","))")
            let blinkOption = blink.modifiers.flatMap(\.stats).first(where: { $0.ref.contains("Level of all") })?.roll?.option
            let arcOption = arc.modifiers.flatMap(\.stats).first(where: { $0.ref.contains("Level of all") })?.roll?.option
            record("blink-arc-option", blinkOption == 3 && arcOption == 98, "blink=\(blinkOption.map { String($0) } ?? "nil") arc=\(arcOption.map { String($0) } ?? "nil")")
        } else {
            record("blink-arc-query-distinct", false, "skill parse failed")
            record("blink-arc-option", false, "skill parse failed")
        }

        let countRows = TradeQueryBuilder.filterRows(for: item, matchMode: .quick).filter { $0.id.hasPrefix("count:") }
        if let countRow = countRows.first {
            var filters = ItemSearchFilters()
            let ids = countRow.id.dropFirst(6).split(separator: ",").map(String.init)
            filters.statGroups = [ItemSearchStatGroup(kind: .count, min: 1, stats: [
                ItemSearchStatFilter(tradeId: countRow.id, title: countRow.title, min: nil, max: nil, countIds: ids),
            ])]
            let body = ItemSearchQuery.body(filters: filters)
            let groups = ItemSearchQuery.statGroups(in: body)
            let countMin = groups.compactMap { group -> Int? in
                guard (group["type"] as? String) == "count" else { return nil }
                return PriceJSON.int((group["value"] as? [String: Any])?["min"])
            }.first
            record("pasted-count-min", countMin == 1, "min=\(countMin.map(String.init) ?? "nil") rowMin=\(countRow.searchMin.map { String($0) } ?? "nil")")
        } else {
            record("pasted-count-min", true, "no alternative count row")
        }

        record("int-boundary", SafeNumber.exactInt(Double(Int.max)) == nil && SafeNumber.exactInt(String(Int.max)) == Int.max, "doubleMax=\(String(describing: SafeNumber.exactInt(Double(Int.max))))")
        let hugeLevel = item.rawText.replacingOccurrences(of: "物品等級: 84", with: "物品等級: 9223372036854775808")
        switch ItemParser.parseClipboard(hugeLevel) {
        case .success(let parsed):
            record("malformed-item-level", parsed.itemLevel == nil || parsed.itemLevel == 84, "ilvl=\(parsed.itemLevel.map(String.init) ?? "nil")")
        case .failure:
            record("malformed-item-level", true, "rejected")
        }

        let kinetic = StatNameIndex.shared.suggest(DisplayLanguage.current == .english ? "Kinetic Overload" : "動能過載", limit: 8)
        let kineticCross = StatNameIndex.shared.suggest("動能過載", limit: 8)
        record("kinetic-overload-suggestion", kinetic.contains(where: { $0.tradeId == "skill.kinetic_overload" && $0.isDisplayable }) && kineticCross.contains(where: { $0.tradeId == "skill.kinetic_overload" && $0.isDisplayable }), kinetic.map(\.displayText).joined(separator: " | "))
        let englishMissing = StatNameIndex.shared.allDisplayTexts()
        record("stat-suggestions-complete", !englishMissing.isEmpty && StatNameIndex.shared.suggestion(tradeId: "skill.kinetic_overload")?.isDisplayable == true, "count=\(englishMissing.count)")

        let crit = StatNameIndex.shared.suggest(DisplayLanguage.current == .english ? "Critical Hit Chance" : "暴擊率", limit: 12)
        record("crit-collision-explained", crit.count >= 2 && crit.allSatisfy { !$0.displayText.contains("（1）") && !$0.displayText.contains("(1)") && !$0.displayText.contains($0.tradeId) }, crit.map(\.displayText).joined(separator: " | "))

        if let full = Phase3Verifier.loadSample("zh-unique-gatecrasher-full") {
            switch ItemParser.parseClipboard(full) {
            case .success(let unique):
                let refs = unique.modifiers.flatMap(\.stats).map(\.ref)
                let facts = ItemClipboardFacts.rows(from: unique.rawText)
                record(
                    "gatecrasher-full-parse",
                    unique.infoRef == "Gatecrasher" && unique.baseType == "堅固十字弓" && unique.itemLevel == 82 && unique.unknownModifiers.isEmpty && refs.contains(where: { $0.localizedCaseInsensitiveContains("Kinetic Overload") }) && facts.contains(where: { $0.label == "裝填時間" && $0.value.contains("0.70") }),
                    "unknown=\(unique.unknownModifiers.map(\.text).joined(separator: ",")) refs=\(refs.joined(separator: ",")) facts=\(facts.map { "\($0.label)=\($0.value)" }.joined(separator: ","))"
                )
            case .failure(let error):
                let detail: String
                switch error { case .message(let message): detail = message }
                record("gatecrasher-full-parse", false, detail)
            }
        } else {
            record("gatecrasher-full-parse", false, "missing full fixture")
        }

        let runeforged = """
        Item Class: Crossbows
        Rarity: Unique
        Gatecrasher
        Runeforged Sturdy Crossbow
        """
        switch ItemParser.parseClipboard(runeforged) {
        case .success(let unique):
            let base = TradeQueryBuilder.englishBase(for: unique)
            let query = (TradeQueryBuilder.build(item: unique, overrides: [:], weightedMode: "client", matchMode: .exact).body["query"] as? [String: Any]) ?? [:]
            record("runeforged-gatecrasher", unique.infoRef == "Gatecrasher" && base == "Runeforged Sturdy Crossbow" && query["type"] as? String == "Runeforged Sturdy Crossbow", "base=\(base ?? "nil") type=\(query["type"] ?? "nil") parsed=\(unique.baseType ?? "")")
            let quickUnique = (TradeQueryBuilder.build(item: unique, overrides: [:], weightedMode: "client", matchMode: .quick).body["query"] as? [String: Any]) ?? [:]
            record("unique-quick-no-mods-pins-base", quickUnique["name"] as? String == "Gatecrasher" && quickUnique["type"] as? String == "Runeforged Sturdy Crossbow", "name=\(quickUnique["name"] ?? "nil") type=\(quickUnique["type"] ?? "nil")")
            if let full = Phase3Verifier.loadSample("zh-unique-gatecrasher-full"), case .success(let fullUnique) = ItemParser.parseClipboard(full) {
                let fullQuery = (TradeQueryBuilder.build(item: fullUnique, overrides: [:], weightedMode: "client", matchMode: .quick).body["query"] as? [String: Any]) ?? [:]
                record("unique-quick-name-without-base", fullQuery["name"] as? String == "Gatecrasher" && fullQuery["type"] == nil, "name=\(fullQuery["name"] ?? "nil") type=\(fullQuery["type"] ?? "nil") mods=\(fullUnique.modifiers.count)")
                let addedPhysical = TradeQueryBuilder.filterRows(for: fullUnique, matchMode: .quick).first(where: { $0.id.contains("stat_1940865751") })
                let dpsRows = TradeQueryBuilder.filterRows(for: fullUnique, matchMode: .quick).filter { $0.rowId == "equipment.dps" || $0.rowId == "equipment.pdps" || $0.rowId == "equipment.edps" }
                record("unique-weapon-keeps-variable-damage", addedPhysical?.enabled == true && addedPhysical?.searchMin != nil && dpsRows.isEmpty, "enabled=\(addedPhysical?.enabled ?? false) min=\(addedPhysical?.searchMin.map { String($0) } ?? "nil") dps=\(dpsRows.map(\.rowId).joined(separator: ","))")
            }
        case .failure:
            record("runeforged-gatecrasher", false, "rejected official English variant")
        }

        let unmatched = """
        物品種類: 十字弓
        稀有度: 傳奇
        破門者
        符鍛堅固十字弓
        """
        switch ItemParser.parseClipboard(unmatched) {
        case .success(let unique):
            let base = TradeQueryBuilder.englishBase(for: unique)
            record("unmatched-unique-base-rejected", base != "Sturdy Crossbow", "parsed \(unique.baseType ?? "") base=\(base ?? "nil")")
        case .failure:
            record("unmatched-unique-base-rejected", true, "item.unknown")
        }

        let runeListing = TradeListing(
            id: "rune-phys",
            name: "Rune Gloves",
            itemName: "",
            baseType: "Rune Gloves",
            rarity: "Rare",
            itemLevel: 80,
            price: nil,
            account: nil,
            listed: nil,
            properties: [],
            requirements: [],
            modLines: [TradeListingMod(text: "Adds 10 to 20 Physical Damage to Attacks", hash: "stat.rune.stat_3032590688", tradeId: "rune.stat_3032590688", kind: "rune")]
        )
        record("rune-damage-not-in-listing-profile", ListingMarket.listingProfile(runeListing).isEmpty, ListingMarket.listingProfile(runeListing).map { "\($0.form):\($0.element)" }.joined(separator: ","))

        record("fetch-empty-page-valid", TradeListingParser.parseFetch(["result": []])?.isEmpty == true, "empty")
        record("fetch-malformed-rejected", TradeListingParser.parseFetch(["error": "nope"]) == nil && TradeListingParser.parseFetch(nil) == nil && TradeListingParser.parseFetch(["result": [[:]]]) == nil, "malformed")

        let typeLineTitle = ItemTranslator.listingTitle(name: "Strife Pick", baseType: "Strife Pick")
        record("typeline-listing-title", typeLineTitle != UIStrings.text(.unnamedListing) && !typeLineTitle.isEmpty, typeLineTitle)

        let medianListings = (1...4).map { index in
            TradeListing(
                id: "median-\(index)",
                name: "Median \(index)",
                itemName: "",
                baseType: "Median",
                rarity: "Rare",
                itemLevel: 70,
                price: TradeListingPrice(amount: Double(index == 4 ? 10 : index), currency: "divine"),
                account: nil,
                listed: nil,
                properties: [],
                requirements: [],
                modLines: []
            )
        }
        let median = ListingMarket.suggestion(item: nil, listings: medianListings, filters: [])
        record("fallback-median-sample-count", median?.basisKind == .median && median?.sampleCount == 3, "count=\(median?.sampleCount ?? -1) amount=\(median.map { String($0.amount) } ?? "nil")")

        let weapon = ParsedItemResult(
            language: "en",
            name: "Low DPS Mace",
            baseType: "Driftwood Club",
            itemClass: nil,
            rarity: "Rare",
            category: "One Hand Mace",
            itemLevel: 20,
            quality: 20,
            armourAR: nil,
            armourEV: nil,
            armourES: nil,
            basePercentile: nil,
            stackSize: nil,
            requires: nil,
            infoName: "Low DPS Mace",
            infoRef: "Driftwood Club",
            infoNamespace: "ITEM",
            modifiers: [
                ParsedModifierLine(type: "rune", generation: nil, name: nil, tier: nil, rank: nil, tags: [], rollIncr: nil, stats: [
                    ParsedStatLine(ref: "#% increased Physical Damage", matcher: "#% increased Physical Damage", roll: ParsedRoll(unscalable: false, legacy: false, dp: false, value: 16, min: 16, max: 16, option: nil, hasRange: false, parts: [ParsedRollPart(value: 16, min: 16, max: 16)]), tradeIds: ["rune": ["rune.stat_1509134228"]]),
                ]),
            ],
            unknownModifiers: [],
            rawText: """
            Physical Damage: 50-70
            Fire Damage: 20-40
            Attacks per Second: 1.00
            """
        )
        let weaponRows = TradeQueryBuilder.filterRows(for: weapon)
        record(
            "weapon-dps-below-filter-threshold",
            ListingMarket.weaponDPS(weapon) == 90
                && weaponRows.first(where: { $0.rowId == "equipment.dps" }) == nil
                && weaponRows.first(where: { $0.rowId == "equipment.edps" }) == nil,
            "dps=\(ListingMarket.weaponDPS(weapon).map { String($0) } ?? "nil") rows=\(weaponRows.map(\.rowId).joined(separator: ","))"
        )
        var combined = weapon
        combined.rawText = """
        Physical Damage: 50-70
        Elemental Damage: 10-30, 20-40
        Attacks per Second: 1.00
        """
        record("combined-elemental-ranges-sum", ListingMarket.weaponDPS(combined) == 110, "dps=\(ListingMarket.weaponDPS(combined).map { String($0) } ?? "nil")")
        var annotated = weapon
        annotated.rawText = """
        Physical Damage: 50-70
        Elemental Damage: 10-30 (fire), 20-40 (cold)
        Attacks per Second: 1.00
        """
        record("annotated-elemental-ranges-sum", ListingMarket.weaponDPS(annotated) == 110, "dps=\(ListingMarket.weaponDPS(annotated).map { String($0) } ?? "nil")")
        var uniqueWeapon = weapon
        uniqueWeapon.rarity = "Unique"
        record("unique-weapon-skips-dps-floor", ListingMarket.weaponDPS(uniqueWeapon) == nil, "dps=\(ListingMarket.weaponDPS(uniqueWeapon).map { String($0) } ?? "nil")")
        var emptySocketBow = ParsedItemResult(
            language: "en",
            name: "Empty Socket Bow",
            baseType: "Crude Bow",
            itemClass: nil,
            rarity: "Rare",
            category: "Bow",
            itemLevel: 70,
            quality: 20,
            armourAR: nil,
            armourEV: nil,
            armourES: nil,
            basePercentile: nil,
            stackSize: nil,
            requires: nil,
            infoName: "Empty Socket Bow",
            infoRef: "Crude Bow",
            infoNamespace: "ITEM",
            modifiers: [],
            unknownModifiers: [],
            rawText: """
            Physical Damage: 80-120
            Attacks per Second: 1.00
            """
        )
        emptySocketBow.socketCount = 2
        let emptySocketListing = TradeListing(
            id: "empty-socket-bow",
            name: "Listed Bow",
            itemName: "",
            baseType: "Crude Bow",
            rarity: "Rare",
            itemLevel: 70,
            price: TradeListingPrice(amount: 10, currency: "divine"),
            account: nil,
            listed: nil,
            properties: [],
            requirements: [],
            modLines: [],
            extended: ["dps": 140]
        )
        let emptySocketFloor = ListingMarket.suggestion(item: emptySocketBow, listings: [emptySocketListing], filters: [])
        let emptySocketRows = TradeQueryBuilder.filterRows(for: emptySocketBow)
        let emptySocketFilter = emptySocketRows.first(where: { $0.rowId == "equipment.rune_sockets" })
        let emptySocketPDPS = emptySocketRows.first(where: { $0.rowId == "equipment.pdps" })
        let emptySocketDPS = emptySocketRows.first(where: { $0.rowId == "equipment.dps" })
        record(
            "empty-socket-bow-assumes-greater-iron-runes",
            ListingMarket.weaponDPS(emptySocketBow) == 136
                && emptySocketFloor?.basisKind == .floor
                && emptySocketFloor?.amount == 9.3
                && emptySocketFilter?.enabled == false
                && emptySocketPDPS?.effectiveValue == 136 && emptySocketPDPS?.searchMin == 116
                && emptySocketDPS?.effectiveValue == 136 && emptySocketDPS?.searchMin == 116,
            "dps=\(ListingMarket.weaponDPS(emptySocketBow).map { String($0) } ?? "nil") amount=\(emptySocketFloor.map { String($0.amount) } ?? "nil") sockets=\(emptySocketFilter.map { String($0.enabled) } ?? "nil") pdps=\(emptySocketPDPS?.searchMin.map { String($0) } ?? "nil") total=\(emptySocketDPS?.searchMin.map { String($0) } ?? "nil")"
        )
        var exceptionalBow = emptySocketBow
        exceptionalBow.rarity = "Normal"
        exceptionalBow.isExceptional = true
        let exceptionalBowRows = TradeQueryBuilder.filterRows(for: exceptionalBow)
        let exceptionalBowDPS = exceptionalBowRows.first(where: { $0.rowId == "equipment.dps" })
        let exceptionalBowFloor = ListingMarket.suggestion(item: exceptionalBow, listings: [emptySocketListing], filters: exceptionalBowRows)
        record(
            "exceptional-normal-bow-skips-rune-fill",
            ListingMarket.weaponDPS(exceptionalBow) == 100
                && exceptionalBowDPS?.effectiveValue == 100
                && exceptionalBowDPS?.searchMin == 100
                && exceptionalBowFloor?.amount == 4.3,
            "dps=\(ListingMarket.weaponDPS(exceptionalBow).map { String($0) } ?? "nil") min=\(exceptionalBowDPS?.searchMin.map { String($0) } ?? "nil") amount=\(exceptionalBowFloor.map { String($0.amount) } ?? "nil")"
        )
        var filledSocketBow = emptySocketBow
        filledSocketBow.modifiers = [
            ParsedModifierLine(type: "rune", generation: nil, name: nil, tier: nil, rank: nil, tags: [], rollIncr: nil, stats: [
                ParsedStatLine(ref: "#% increased Physical Damage", matcher: "#% increased Physical Damage", roll: ParsedRoll(unscalable: false, legacy: false, dp: false, value: 18, min: 18, max: 18, option: nil, hasRange: false, parts: [ParsedRollPart(value: 18, min: 18, max: 18)]), tradeIds: ["rune": ["rune.stat_1509134228"]]),
            ]),
        ]
        let filledSocketFloor = ListingMarket.suggestion(item: filledSocketBow, listings: [emptySocketListing], filters: [])
        record(
            "filled-socket-bow-keeps-printed-dps",
            ListingMarket.weaponDPS(filledSocketBow) == 100
                && filledSocketFloor?.amount == 4.3,
            "dps=\(ListingMarket.weaponDPS(filledSocketBow).map { String($0) } ?? "nil") amount=\(filledSocketFloor.map { String($0.amount) } ?? "nil")"
        )
        var emptySocketArmour = ParsedItemResult(
            language: "en",
            name: "Empty Socket Plate",
            baseType: "Adherent's Raiment",
            itemClass: nil,
            rarity: "Rare",
            category: "Body Armour",
            itemLevel: 80,
            quality: 20,
            armourAR: 100,
            armourEV: 80,
            armourES: 60,
            basePercentile: nil,
            stackSize: nil,
            requires: nil,
            infoName: "Empty Socket Plate",
            infoRef: "Adherent's Raiment",
            infoNamespace: "ITEM",
            modifiers: [
                ParsedModifierLine(type: "explicit", generation: "prefix", name: nil, tier: 1, rank: nil, tags: [], rollIncr: nil, stats: [
                    ParsedStatLine(ref: "#% increased Armour", matcher: "#% increased Armour", roll: ParsedRoll(unscalable: false, legacy: false, dp: false, value: 50, min: 50, max: 50, option: nil, hasRange: false, parts: [ParsedRollPart(value: 50, min: 50, max: 50)]), tradeIds: ["explicit": ["explicit.stat_1062208444"]]),
                ]),
            ],
            unknownModifiers: [],
            rawText: ""
        )
        emptySocketArmour.socketCount = 2
        let emptySocketArmourRows = TradeQueryBuilder.filterRows(for: emptySocketArmour)
        let emptySocketARRow = emptySocketArmourRows.first(where: { $0.rowId == "equipment.ar" })
        let emptySocketEVRow = emptySocketArmourRows.first(where: { $0.rowId == "equipment.ev" })
        let emptySocketESRow = emptySocketArmourRows.first(where: { $0.rowId == "equipment.es" })
        let emptySocketAR = emptySocketARRow?.effectiveValue
        let emptySocketEV = emptySocketEVRow?.effectiveValue
        let emptySocketES = emptySocketESRow?.effectiveValue
        let emptySocketArmourFilter = emptySocketArmourRows.first(where: { $0.rowId == "equipment.rune_sockets" })
        let emptySocketArmourListing = TradeListing(
            id: "empty-socket-armour",
            name: "Listed Plate",
            itemName: "",
            baseType: "Adherent's Raiment",
            rarity: "Rare",
            itemLevel: 80,
            price: TradeListingPrice(amount: 10, currency: "divine"),
            account: nil,
            listed: nil,
            properties: [],
            requirements: [],
            modLines: [],
            extended: ["ar": 130]
        )
        let emptySocketArmourFloor = ListingMarket.suggestion(item: emptySocketArmour, listings: [emptySocketArmourListing], filters: emptySocketArmourRows)
        record(
            "empty-socket-armour-assumes-greater-iron-runes",
            emptySocketAR == 124 && emptySocketEV == 109 && emptySocketES == 82
                && emptySocketARRow?.searchMin == 105 && emptySocketEVRow?.searchMin == 93 && emptySocketESRow?.searchMin == 70
                && emptySocketArmourFilter?.enabled == false
                && emptySocketArmourFloor?.basisKind == .floor
                && emptySocketArmourFloor?.amount == 9.5,
            "ar=\(emptySocketAR.map { String($0) } ?? "nil")/\(emptySocketARRow?.searchMin.map { String($0) } ?? "nil") ev=\(emptySocketEV.map { String($0) } ?? "nil")/\(emptySocketEVRow?.searchMin.map { String($0) } ?? "nil") es=\(emptySocketES.map { String($0) } ?? "nil")/\(emptySocketESRow?.searchMin.map { String($0) } ?? "nil") sockets=\(emptySocketArmourFilter.map { String($0.enabled) } ?? "nil") amount=\(emptySocketArmourFloor.map { String($0.amount) } ?? "nil")"
        )
        let comparisonListings = [
            TradeListing(id: "armour-115", name: "Lower Plate", itemName: "", baseType: "Adherent's Raiment", rarity: "Rare", itemLevel: 80, price: TradeListingPrice(amount: 5, currency: "divine"), account: nil, listed: nil, properties: [], requirements: [], modLines: [], extended: ["ar": 115]),
            TradeListing(id: "armour-130", name: "Higher Plate", itemName: "", baseType: "Adherent's Raiment", rarity: "Rare", itemLevel: 80, price: TradeListingPrice(amount: 10, currency: "divine"), account: nil, listed: nil, properties: [], requirements: [], modLines: [], extended: ["ar": 130]),
        ]
        let comparisonFloor = ListingMarket.suggestion(item: emptySocketArmour, listings: comparisonListings, filters: emptySocketArmourRows)
        let comparisonQuery = TradeQueryBuilder.build(item: emptySocketArmour, overrides: [:], weightedMode: "client", matchMode: .quick)
        let comparisonMin = ((((comparisonQuery.body["query"] as? [String: Any])?["filters"] as? [String: Any])?["equipment_filters"] as? [String: Any])?["filters"] as? [String: Any])?["ar"] as? [String: Any]
        record(
            "equipment-tolerance-keeps-comparison-pool",
            PriceJSON.int(comparisonMin?["min"]) == 105
                && comparisonFloor?.basisKind == .floor
                && comparisonFloor?.amount == 8
                && comparisonFloor?.sampleCount == 2,
            "min=\(comparisonMin?["min"] ?? "nil") amount=\(comparisonFloor.map { String($0.amount) } ?? "nil") count=\(comparisonFloor?.sampleCount ?? -1)"
        )
        var exceptionalChest = ParsedItemResult(
            language: "en",
            name: "Exceptional Chest",
            baseType: "Adherent's Raiment",
            itemClass: nil,
            rarity: "Normal",
            category: "Body Armour",
            itemLevel: 80,
            quality: 0,
            armourAR: nil,
            armourEV: nil,
            armourES: 127,
            basePercentile: nil,
            stackSize: nil,
            requires: nil,
            infoName: "Exceptional Chest",
            infoRef: "Adherent's Raiment",
            infoNamespace: "ITEM",
            modifiers: [],
            unknownModifiers: [],
            rawText: ""
        )
        exceptionalChest.isExceptional = true
        exceptionalChest.socketCount = 2
        let exceptionalChestRow = TradeQueryBuilder.filterRows(for: exceptionalChest).first(where: { $0.rowId == "equipment.es" })
        record(
            "exceptional-normal-chest-skips-rune-fill",
            exceptionalChestRow?.effectiveValue == 152 && exceptionalChestRow?.searchMin == 152,
            "es=\(exceptionalChestRow?.effectiveValue.map { String($0) } ?? "nil") min=\(exceptionalChestRow?.searchMin.map { String($0) } ?? "nil")"
        )
        var partialSocketArmour = emptySocketArmour
        partialSocketArmour.modifiers.append(
            ParsedModifierLine(type: "rune", generation: nil, name: nil, tier: nil, rank: nil, tags: [], rollIncr: nil, stats: [
                ParsedStatLine(ref: "#% increased Armour, Evasion and Energy Shield", matcher: "#% increased Armour, Evasion and Energy Shield", roll: ParsedRoll(unscalable: false, legacy: false, dp: false, value: 18, min: 18, max: 18, option: nil, hasRange: false, parts: [ParsedRollPart(value: 18, min: 18, max: 18)]), tradeIds: ["rune": ["rune.stat_3523867985"]]),
            ])
        )
        let partialSocketARRow = TradeQueryBuilder.filterRows(for: partialSocketArmour).first(where: { $0.rowId == "equipment.ar" })
        record(
            "partial-socket-armour-does-not-refill-empty",
            partialSocketARRow?.effectiveValue == 100 && partialSocketARRow?.searchMin == 85,
            "ar=\(partialSocketARRow?.effectiveValue.map { String($0) } ?? "nil") min=\(partialSocketARRow?.searchMin.map { String($0) } ?? "nil")"
        )
        let fracturedAttack = TradeListing(
            id: "fractured-fire",
            name: "Vaal Gloves",
            itemName: "",
            baseType: "Vaal Gloves",
            rarity: "Rare",
            itemLevel: 80,
            price: nil,
            account: nil,
            listed: nil,
            properties: [],
            requirements: [],
            modLines: [TradeListingMod(text: "Adds 16 to 24 Fire Damage to Attacks", hash: "stat.fractured.stat_1573130764", tradeId: "fractured.stat_1573130764", kind: "fractured")]
        )
        record("fractured-attack-damage-profile", ListingMarket.listingProfile(fracturedAttack).isEmpty, ListingMarket.listingProfile(fracturedAttack).map { "\($0.form):\($0.element)" }.joined(separator: ","))
        let twiceListing = TradeListingParser.parse([
            "result": [[
                "id": "twice",
                "listing": ["price": ["amount": 1, "currency": "divine"]],
                "item": ["name": "Twice", "typeLine": "Gold Amulet", "corrupted": true, "doubleCorrupted": true],
            ]],
        ]).first
        record("fetched-twice-corrupted-flag", twiceListing?.flags.contains("twice-corrupted") == true && twiceListing?.flags.contains("corrupted") != true, twiceListing?.flags.joined(separator: ",") ?? "nil")
        record("fetch-id-only-rejected", TradeListingParser.parseFetch(["result": [["id": "broken"]]]) == nil, "id-only")
        record("fetch-mixed-malformed-rejected", TradeListingParser.parseFetch(["result": [["id": "ok", "item": ["typeLine": "Gold Ring"], "listing": [:]], ["id": "broken"]]]) == nil, "mixed")
        if let mace = parsedSample("zh-real-rare-mace", label: "mace-status", record: record) {
            var mirroredMace = mace
            mirroredMace.isMirrored = true
            var sanctifiedMace = mace
            sanctifiedMace.isSanctified = true
            let rareDPS = ListingMarket.weaponDPS(mace)
            record("mirrored-weapon-keeps-printed-dps", ListingMarket.weaponDPS(mirroredMace) != nil && ListingMarket.weaponDPS(mirroredMace) != rareDPS, "rare=\(rareDPS.map { String($0) } ?? "nil") mirrored=\(ListingMarket.weaponDPS(mirroredMace).map { String($0) } ?? "nil")")
            record("sanctified-weapon-keeps-printed-dps", ListingMarket.weaponDPS(sanctifiedMace) == ListingMarket.weaponDPS(mirroredMace), "sanctified=\(ListingMarket.weaponDPS(sanctifiedMace).map { String($0) } ?? "nil")")
        }
        let rareArmour = ParsedItemResult(
            language: "en",
            name: "Status Plate",
            baseType: "Adherent's Raiment",
            itemClass: nil,
            rarity: "Rare",
            category: "Body Armour",
            itemLevel: 80,
            quality: 0,
            armourAR: 100,
            armourEV: nil,
            armourES: nil,
            basePercentile: nil,
            stackSize: nil,
            requires: nil,
            infoName: "Status Plate",
            infoRef: "Adherent's Raiment",
            infoNamespace: "ITEM",
            modifiers: [],
            unknownModifiers: [],
            rawText: ""
        )
        let rareAR = TradeQueryBuilder.filterRows(for: rareArmour).first(where: { $0.rowId == "equipment.ar" })?.effectiveValue
        var mirroredArmour = rareArmour
        mirroredArmour.isMirrored = true
        var sanctifiedArmour = rareArmour
        sanctifiedArmour.isSanctified = true
        let mirroredAR = TradeQueryBuilder.filterRows(for: mirroredArmour).first(where: { $0.rowId == "equipment.ar" })?.effectiveValue
        let sanctifiedAR = TradeQueryBuilder.filterRows(for: sanctifiedArmour).first(where: { $0.rowId == "equipment.ar" })?.effectiveValue
        record("mirrored-armour-keeps-printed-defence", rareAR == 163 && mirroredAR == 100, "rare=\(rareAR.map { String($0) } ?? "nil") mirrored=\(mirroredAR.map { String($0) } ?? "nil")")
        record("sanctified-armour-keeps-printed-defence", sanctifiedAR == 100, "sanctified=\(sanctifiedAR.map { String($0) } ?? "nil")")

        let catalysed = ParsedItemResult(
            language: "en",
            name: "Catalysed Amulet",
            baseType: "Gold Amulet",
            itemClass: nil,
            rarity: "Rare",
            category: "Amulet",
            itemLevel: 80,
            quality: nil,
            armourAR: nil,
            armourEV: nil,
            armourES: nil,
            basePercentile: nil,
            stackSize: nil,
            requires: nil,
            infoName: "Catalysed Amulet",
            infoRef: "Gold Amulet",
            infoNamespace: "ITEM",
            modifiers: [
                ParsedModifierLine(type: "explicit", generation: "suffix", name: nil, tier: 1, rank: nil, tags: [], rollIncr: 40, stats: [
                    ParsedStatLine(
                        ref: "#% to Fire Resistance",
                        matcher: "#% to Fire Resistance",
                        roll: ParsedRoll(unscalable: false, legacy: false, dp: false, value: 45, min: 41, max: 45, option: nil, hasRange: true, parts: [ParsedRollPart(value: 45, min: 41, max: 45)]),
                        tradeIds: ["explicit": ["stat_3372524247"]]
                    ),
                ]),
            ],
            unknownModifiers: [],
            rawText: ""
        )
        let catalysedBuilt = TradeQueryBuilder.build(item: catalysed, overrides: [:], weightedMode: "client", matchMode: .quick)
        let catalysedTotal = catalysedBuilt.filters.first(where: { $0.rowId == "pseudo.pseudo_total_resistance" })
        record(
            "catalyst-resistance-uses-effective-roll",
            ResistanceMath.itemTotal(catalysed) == 63 && ResistanceMath.searchTotal(item: catalysed, filters: catalysedBuilt.filters) == 63 && catalysedTotal?.searchMin == 54,
            "item=\(ResistanceMath.itemTotal(catalysed).map { String($0) } ?? "nil") search=\(ResistanceMath.searchTotal(item: catalysed, filters: catalysedBuilt.filters).map { String($0) } ?? "nil") min=\(catalysedTotal?.searchMin.map { String($0) } ?? "nil")"
        )
        if let amulet = parsedSample("zh-real-rare-amulet", label: "amulet-display", record: record) {
            let high = TradeQueryBuilder.build(item: amulet, overrides: [:], weightedMode: "client", matchMode: .quick, highTierOnly: true)
            record(
                "high-tier-keeps-item-resistance-total",
                ResistanceMath.itemTotal(amulet) == 64 && ResistanceMath.searchTotal(item: amulet, filters: high.filters) == 30,
                "item=\(ResistanceMath.itemTotal(amulet).map { String($0) } ?? "nil") search=\(ResistanceMath.searchTotal(item: amulet, filters: high.filters).map { String($0) } ?? "nil")"
            )
        }
        let uniqueChaos = ParsedItemResult(
            language: "en",
            name: "Fixed Chaos Unique",
            baseType: "Gold Amulet",
            itemClass: nil,
            rarity: "Unique",
            category: "Amulet",
            itemLevel: 80,
            quality: nil,
            armourAR: nil,
            armourEV: nil,
            armourES: nil,
            basePercentile: nil,
            stackSize: nil,
            requires: nil,
            infoName: "Fixed Chaos Unique",
            infoRef: "Gold Amulet",
            infoNamespace: "ITEM",
            modifiers: [
                ParsedModifierLine(type: "explicit", generation: "suffix", name: nil, tier: 1, rank: nil, tags: [], rollIncr: nil, stats: [
                    ParsedStatLine(
                        ref: "#% to Chaos Resistance",
                        matcher: "#% to Chaos Resistance",
                        roll: ParsedRoll(unscalable: false, legacy: false, dp: false, value: 17, min: 17, max: 17, option: nil, hasRange: true, parts: [ParsedRollPart(value: 17, min: 17, max: 17)]),
                        tradeIds: ["explicit": ["stat_2923486259"]]
                    ),
                ]),
                ParsedModifierLine(type: "explicit", generation: "suffix", name: nil, tier: 1, rank: nil, tags: [], rollIncr: nil, stats: [
                    ParsedStatLine(
                        ref: "#% to Fire Resistance",
                        matcher: "#% to Fire Resistance",
                        roll: ParsedRoll(unscalable: false, legacy: false, dp: false, value: 30, min: 20, max: 30, option: nil, hasRange: true, parts: [ParsedRollPart(value: 30, min: 20, max: 30)]),
                        tradeIds: ["explicit": ["stat_3372524247"]]
                    ),
                ]),
            ],
            unknownModifiers: [],
            rawText: ""
        )
        let uniqueBuilt = TradeQueryBuilder.build(item: uniqueChaos, overrides: [:], weightedMode: "client", matchMode: .quick)
        record(
            "unique-fixed-chaos-keeps-pseudo-row",
            uniqueBuilt.filters.contains(where: { $0.rowId == "pseudo.pseudo_total_chaos_resistance" }),
            uniqueBuilt.filters.map(\.rowId).joined(separator: ",")
        )
    }

    private static func parsedItem(_ text: String) -> ParsedItemResult? {
        if case .success(let item) = ItemParser.parseClipboard(text) { return item }
        return nil
    }

    private static func verifyDreadfistQuery(record: (String, Bool, String) -> Void) {
        let advanced = """
        物品種類: Gloves
        稀有度: 傳奇
        驚懼之拳
        Bolstered Mitts
        --------
        護甲值: 149 (augmented)
        --------
        需求: 等級 27, 34 (augmented) 力量
        --------
        物品等級: 79
        --------
        { 傳奇詞綴 — 護甲 }
        增加98(60-100)%護甲值
        { 傳奇詞綴 — 傷害,暴擊 }
        增加25(20-30)%暴擊傷害加成
        { 傳奇詞綴 — 物理,攻擊 }
        暴擊時穿刺 — 無法變動的值
        { 傳奇詞綴 — 傷害,物理 }
        30(20-31)至37(32-49)點物理荊棘傷害
        --------
        究竟是過往的瘡疤、當下的苦痛，還是對未來的恐懼，會讓人們更加驚怖？
        """
        guard case .success(let item) = ItemParser.parseClipboard(advanced) else {
            record("dreadfist-query-shape", false, "parse failed")
            return
        }
        let impale = item.modifiers.flatMap(\.stats).first(where: { $0.ref == "Critical Hits Impale" })
        let built = TradeQueryBuilder.build(item: item, overrides: [:], weightedMode: "client", matchMode: .quick)
        let query = built.body["query"] as? [String: Any] ?? [:]
        let filters = query["filters"] as? [String: Any] ?? [:]
        let typeFilters = (filters["type_filters"] as? [String: Any])?["filters"] as? [String: Any] ?? [:]
        let equipment = (filters["equipment_filters"] as? [String: Any])?["filters"] as? [String: Any] ?? [:]
        let ids = andStatIds(query)
        let armourRow = built.filters.first(where: { $0.id.contains("stat_1062208444") })
        let impaleRow = built.filters.first(where: { $0.id.contains("stat_3571024603") })
        let parsedUnique = item.rarity == "Unique" && item.category == "Gloves" && item.itemLevel == 79
        let uniqueArmourCleared = item.armourAR == nil && equipment["ar"] == nil
        let namedUnique = query["name"] as? String == "Dreadfist" && query["type"] == nil
        let typeShape = (typeFilters["category"] as? [String: Any])?["option"] as? String == "armour.gloves"
            && (typeFilters["rarity"] as? [String: Any])?["option"] as? String == "unique"
            && PriceJSON.int((typeFilters["ilvl"] as? [String: Any])?["min"]) == 79
        let armourRecipeKept = armourRow?.enabled == true && statMin(query, id: "explicit.stat_1062208444") == 92
        let impaleParsedFixed = impale?.roll?.hasRange == false && impale?.roll?.min == 1 && impale?.roll?.max == 1
        let impaleOff = impaleRow?.enabled == false && !ids.contains(where: { $0.contains("stat_3571024603") })
        let variableMins = statMin(query, id: "explicit.stat_3556824919") == 23 && statMin(query, id: "explicit.stat_2881298780") == 31
        record(
            "dreadfist-query-shape",
            parsedUnique && uniqueArmourCleared && namedUnique && typeShape && armourRecipeKept && impaleParsedFixed && impaleOff && variableMins,
            "name=\(query["name"] ?? "nil") cat=\(item.category ?? "nil") ar=\(item.armourAR.map(String.init) ?? "nil") ids=\(ids.joined(separator: ",")) armour=\(armourRow?.enabled ?? false) impale=\(impaleRow?.enabled ?? false) hasRange=\(impale?.roll?.hasRange ?? false)"
        )

        let plain = advanced
            .replacingOccurrences(of: "(60-100)", with: "")
            .replacingOccurrences(of: "(20-30)", with: "")
            .replacingOccurrences(of: "(20-31)", with: "")
            .replacingOccurrences(of: "(32-49)", with: "")
        if case .success(let plainItem) = ItemParser.parseClipboard(plain) {
            let plainBuilt = TradeQueryBuilder.build(item: plainItem, overrides: [:], weightedMode: "client", matchMode: .quick)
            let plainImpale = plainBuilt.filters.first(where: { $0.id.contains("stat_3571024603") })
            let plainIds = andStatIds(plainBuilt.body["query"] as? [String: Any] ?? [:])
            record(
                "plain-unique-copy-keeps-fixed-flag",
                plainImpale?.enabled == true && plainIds.contains(where: { $0.contains("stat_3571024603") }),
                "enabled=\(plainImpale?.enabled ?? false) ids=\(plainIds.joined(separator: ","))"
            )
        } else {
            record("plain-unique-copy-keeps-fixed-flag", false, "parse failed")
        }

        let fixedNumeric = advanced.replacingOccurrences(of: "增加98(60-100)%護甲值", with: "增加100(100-100)%護甲值")
        if case .success(let fixedItem) = ItemParser.parseClipboard(fixedNumeric) {
            let fixedBuilt = TradeQueryBuilder.build(item: fixedItem, overrides: [:], weightedMode: "client", matchMode: .quick)
            let fixedArmour = fixedBuilt.filters.first(where: { $0.id.contains("stat_1062208444") })
            let fixedIds = andStatIds(fixedBuilt.body["query"] as? [String: Any] ?? [:])
            record(
                "advanced-fixed-numeric-roll-defaults-off",
                fixedArmour?.enabled == false && !fixedIds.contains(where: { $0.contains("stat_1062208444") }),
                "enabled=\(fixedArmour?.enabled ?? false) ids=\(fixedIds.joined(separator: ","))"
            )
        } else {
            record("advanced-fixed-numeric-roll-defaults-off", false, "parse failed")
        }

        let variableRoll = built.filters.first(where: { $0.id.contains("stat_3556824919") })
        record(
            "advanced-variable-unique-roll-stays-on",
            variableRoll?.enabled == true && ids.contains("explicit.stat_3556824919"),
            "enabled=\(variableRoll?.enabled ?? false)"
        )

        verifyOptionUnique(
            name: "mageblood-legacy-stays-on",
            clipboard: """
            Item Class: Belts
            Rarity: Unique
            Mageblood
            Utility Belt
            --------
            Item Level: 84
            --------
            { Unique Modifier }
            Legacy of Sulphur
            { Unique Modifier }
            25(20-30)% increased Critical Damage Bonus
            """,
            statId: "explicit.stat_264262054|13",
            record: record
        )
        verifyOptionUnique(
            name: "allocates-option-stays-on",
            clipboard: """
            Item Class: Jewels
            Rarity: Unique
            From Nothing
            Diamond
            --------
            Item Level: 80
            --------
            { Enhancement }
            Allocates Void
            { Unique Modifier }
            +10(8-12) to Dexterity
            """,
            statId: "enchant.stat_2954116742|3492",
            record: record
        )
        verifyOptionUnique(
            name: "equal-bound-option-stays-on",
            clipboard: """
            Item Class: Belts
            Rarity: Unique
            Mageblood
            Utility Belt
            --------
            Item Level: 84
            --------
            { Unique Modifier }
            +2(2-2) to Level of all Blink Skills
            """,
            statId: "explicit.stat_448592698|3",
            record: record
        )
    }

    private static func verifyOptionUnique(name: String, clipboard: String, statId: String, record: (String, Bool, String) -> Void) {
        guard case .success(let item) = ItemParser.parseClipboard(clipboard) else {
            record(name, false, "parse failed")
            return
        }
        let built = TradeQueryBuilder.build(item: item, overrides: [:], weightedMode: "client", matchMode: .quick)
        let row = built.filters.first(where: { $0.id.contains(statId) || $0.id == statId })
        let ids = submittedStatIds(built.body["query"] as? [String: Any] ?? [:])
        record(
            name,
            item.rarity == "Unique" && row?.enabled == true && ids.contains(statId),
            "rarity=\(item.rarity ?? "nil") enabled=\(row?.enabled ?? false) ids=\(ids.joined(separator: ",")) mods=\(item.modifiers.flatMap(\.stats).map(\.ref).joined(separator: ","))"
        )
    }

    private static func andStatIds(_ query: [String: Any]) -> [String] {
        let stats = query["stats"] as? [[String: Any]] ?? []
        let andFilters = stats.first(where: { ($0["type"] as? String) == "and" })?["filters"] as? [[String: Any]] ?? []
        return andFilters.compactMap { $0["id"] as? String }
    }

    private static func submittedStatIds(_ query: [String: Any]) -> [String] {
        let stats = query["stats"] as? [[String: Any]] ?? []
        var ids: [String] = []
        for group in stats {
            let type = group["type"] as? String
            guard type == "and" || type == "count" else { continue }
            let filters = group["filters"] as? [[String: Any]] ?? []
            ids.append(contentsOf: filters.compactMap { $0["id"] as? String })
        }
        return ids
    }

    private static func statMin(_ query: [String: Any], id: String) -> Int? {
        let stats = query["stats"] as? [[String: Any]] ?? []
        let andFilters = stats.first(where: { ($0["type"] as? String) == "and" })?["filters"] as? [[String: Any]] ?? []
        let filter = andFilters.first(where: { ($0["id"] as? String) == id })
        return PriceJSON.int((filter?["value"] as? [String: Any])?["min"])
    }

    private static func parsedSample(_ sample: String, label: String, record: (String, Bool, String) -> Void) -> ParsedItemResult? {
        guard let text = Phase3Verifier.loadSample(sample) else {
            record("\(label)-sample", false, "missing \(sample)")
            return nil
        }
        switch ItemParser.parseClipboard(text) {
        case .failure(let error):
            let detail: String
            switch error {
            case .message(let message): detail = message
            }
            record("\(label)-parse", false, detail)
            return nil
        case .success(let item):
            return item
        }
    }

    private static func queryObject(_ item: ParsedItemResult, mode: PriceMatchMode) -> [String: Any] {
        (TradeQueryBuilder.build(item: item, overrides: [:], weightedMode: "client", matchMode: mode).body["query"] as? [String: Any]) ?? [:]
    }

    private static func categoryOption(_ query: [String: Any]) -> String? {
        (((query["filters"] as? [String: Any])?["type_filters"] as? [String: Any])?["filters"] as? [String: Any])?["category"].flatMap { ($0 as? [String: Any])?["option"] as? String }
    }

    private static func typeFilter(_ query: [String: Any], _ key: String) -> String? {
        guard let value = (((query["filters"] as? [String: Any])?["type_filters"] as? [String: Any])?["filters"] as? [String: Any])?[key] else { return nil }
        return String(describing: value)
    }

    private static func tier(for text: String, in listing: TradeListing?) -> String? {
        guard let listing, let mod = listing.modLines.first(where: { $0.text == text }) else { return nil }
        return ItemCheckStyle.listingTierLabel(mod, rarity: listing.rarity)
    }

    private static func tierSummary(_ listing: TradeListing?) -> String {
        guard let listing else { return "missing listing" }
        return listing.modLines.map { "\($0.text)=\(ItemCheckStyle.listingTierLabel($0, rarity: listing.rarity))" }.joined(separator: " | ")
    }

    private static func jsonText(_ object: [String: Any]) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
        return String(data: data, encoding: .utf8) ?? ""
    }

    private static func weightedMinimum(_ body: [String: Any]) -> Int? {
        guard let query = body["query"] as? [String: Any],
              let stats = query["stats"] as? [[String: Any]] else { return nil }
        for group in stats where (group["type"] as? String) == "weight2" {
            if let value = group["value"] as? [String: Any] {
                return PriceJSON.int(value["min"])
            }
        }
        return nil
    }

    private static func write(_ checks: [[String: Any]], failed: Bool) {
        let report: [String: Any] = [
            "ok": !failed,
            "checks": checks,
        ]
        if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: reportURL)
        }
    }
}
